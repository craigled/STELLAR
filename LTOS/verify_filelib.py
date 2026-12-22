# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""FILE.LIB (file.lib.in): fcreate fappend fputc fputs fputu fclose in CC programs, on LTOS in the web Elf2K under Node
(websteps.cjs). The files are read back on the Mac and compared byte for byte; fsck_msdos checks each card after.
/SRC/NOTE.C is made by the card's own CC and ASM; the rest by tsn.

    python3 LTOS/verify_filelib.py [-v]
"""
import glob, json, os, re, shutil, subprocess, sys, tempfile
from concurrent.futures import ThreadPoolExecutor
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.join(HERE, '..', 'SC')]
import verify_phase0 as V
import verify_phase1 as P1
import verify_phase2 as P2
import build, tsn

N = 32768
DECL = '''extern "FILE.LIB";
extern u16 fcreate(u16 n); extern u16 fappend(u16 n); extern u16 fputc(u16 c); extern u16 fputs(u16 t);
extern u16 fputu(u16 n); extern u16 fclose(); extern u16 len(u16 t); extern u16 random(u16 n);
void nl() { print("\\r\\n"); }
'''
PROGS = {
    # new, printing in between; nothing open any more afterwards
    'T1': 'void main() { printu(fcreate("ONE.TXT")); print("saving"); nl(); printu(fputs("first\\n")); print("half"); nl();'
          ' fputs("second\\n"); fputs(""); printu(fclose()); printu(fclose()); printu(fputc(65)); printu(fputs("A")); printu(fputu(1)); nl(); }',
    # the same file read and replaced
    'T2': 'void main() { u16 c; printu(fopen("SONG.TXT")); printu(fcreate("SONG.TXT")); while (1) { c = fgetc();'
          ' if (c == 65535) break; if (c >= 97 && c <= 122) c = c - 32; fputc(c); } printu(fclose()); nl(); }',
    'T3': 'void main() { fcreate("NOCLOSE.TXT"); fputs("kept"); print("left open"); nl(); }',
    'T3H': 'void main() { fcreate("HALT.TXT"); fputs("kept"); halt(); }',
    'T3R': 'void main() { fcreate("RUN.TXT"); fputs("kept\\n"); run("TYPE RUN.TXT"); }',
    # added to: nothing there, an empty one, part of a sector, whole sectors, across clusters
    'T4': 'u8 f[40]; void main() { u16 i; args(f); printu(fappend(f)); for (i = 0; i < 30; i++) fputs("a line added to it\\n"); printu(fclose()); nl(); }',
    'T5': 'void main() { printu(fcreate("A*.TXT")); printu(fcreate("A?.TXT")); printu(fcreate("")); printu(fcreate("/NOPE/X.TXT")); printu(fcreate("/BIN"));'
          ' printu(fcreate("LOCKED.TXT")); printu(fappend("LOCKED.TXT")); nl(); printu(fcreate("/W/OK.TXT")); printu(fcreate("TWO.TXT")); fputs("ok"); printu(fclose()); nl(); }',
    'T6': 'void main() { u16 i; fcreate("ALL.BIN"); for (i = 0; i < 256; i++) fputc(i); printu(fclose());'
          ' fcreate("NUM.TXT"); fputu(0); fputc(32); fputu(7); fputc(32); fputu(1802); fputc(32); fputu(65535); printu(fclose()); printu(42); nl(); }',
    'T7': 'void main() { u16 i, s; fcreate("BIG.BIN"); s = rtc(0) + 60 * rtc(1); for (i = 0; i < 20000; i++) fputc(i); printu(fclose());'
          ' print(" seconds "); printu(rtc(0) + 60 * rtc(1) - s); nl(); }',
    'T8': 'u8 f[20]; void main() { u16 i, n; args(f); printu(fcreate(f)); n = 0; for (i = 0; i < 60000; i++) if (fputc(88)) n++; else break;'
          ' if (n < 60000) print("early "); printu(fputs("x")); printu(fputu(5)); printu(fclose()); nl(); printu(fcreate("SMALL.TXT")); fputs("s"); printu(fclose()); nl(); }',
    # one file after another, until the root folder is full
    'T9': 'u8 f[12]; void main() { u16 n; for (n = 0; n < 600; n++) { f[0] = \'/\'; f[1] = \'F\'; f[2] = 48 + n / 100; f[3] = 48 + n / 10 % 10;'
          ' f[4] = 48 + n % 10; f[5] = 0; if (!fcreate(f)) break; fputu(n); if (!fclose()) break; } nl(); printu(n); print(" made"); nl(); }',
}
SONG = b''.join(b'line %d of the song, la la la\r\n' % i for i in range(200))
LINE = b'a line added to it\n'
APP = {'NEW': 0, 'EMPTY': None, 'PART': 100, 'SEC': 512, 'SEC2': 1024, 'CLUS': 8192, 'ODD': 8191, 'LONG': 33000}


def drive(img, cmds, put, start='/W> ', cd='CD /W'):
    """The commands typed on a copy of the card with put's files -> (the text, the files in /W and the root, fsck's answer)."""
    img, _ = P2.mac(img, put)
    tmp = tempfile.mkdtemp(); a, b = os.path.join(tmp, 'a.img'), os.path.join(tmp, 'b.img'); open(a, 'wb').write(img)
    st = [['LTOS> ', cd + '\r']] + [[start, c + '\r', 3000] for c in cmds] + [[start, '', 3000]]
    node = (sorted(glob.glob(os.path.expanduser('~/.nvm/versions/node/*/bin/node'))) or ['node'])[-1]
    r = subprocess.run(['nice', node, os.path.join(HERE, 'websteps.cjs'), a, b], input=json.dumps(st), capture_output=True, text=True,
                       check=True, env=dict(os.environ, WEBSTEPS_CLOCK='10:00:00'))
    j = json.loads(r.stdout); out = open(b, 'rb').read(); got = {}
    def rd(m):
        for d in ('', 'DOCS/', 'W/'):
            for f in os.listdir(os.path.join(m, d)):
                p = os.path.join(m, d, f)
                if os.path.isfile(p): got['/' + d + f] = open(p, 'rb').read()
    P2.mac(out, rd)
    rc, _ = P2.fsck_free(out); shutil.rmtree(tmp)
    t = j['text'].replace('\r', '')
    return t + ('\n(it stopped, waiting for %r)' % j['stuck'] if j['stuck'] else ''), got, rc


def main():
    v, ok = '-v' in sys.argv, True
    def report(label, e):
        nonlocal ok
        print('%s: %s' % (label, 'OK' if not e else 'FAIL')); [print('    ' + x) for x in e[:12]]; ok &= not e
    kimg, _ = build.kernel(); mem, _, _ = build.build(kimg); cf, _, _ = P1.installed(mem, N); base = V.image(cf, N)
    sysf = dict(build.samples()); nm = lambda n: n[:8].decode().strip() + '.' + n[8:].decode().strip()
    work = tempfile.mkdtemp(); lib = sysf[b'FILE    LIB'].decode('latin-1')
    open(os.path.join(work, 'FILE.LIB'), 'w').write(lib); tsn.EXTDIRS.insert(0, work); prgs = {}
    for n, s in PROGS.items():
        prgs[n], sy = tsn.assemble(tsn.compile_text(DECL + s), os.path.join(work, n))
        if n == 'T1': print('FILE.LIB: %d bytes of 1802 code, and STD.LIB\'s %d' % (sy['peek'] - sy['fappend'], sy['rndx'] + 2 - sy['peek']))
    stamp = re.search(r'(wkSTP\s+EQU\s+)(\w+)', lib)
    open(os.path.join(work, 'FILE.LIB'), 'w').write(lib.replace(stamp.group(), stamp.group(1) + '01234H'))
    prgs['OLD'] = tsn.assemble(tsn.compile_text(DECL + PROGS['T1'].replace('ONE.TXT', 'OLD.TXT')), os.path.join(work, 'OLD'))[0]
    note = open(os.path.join(HERE, 'src', 'NOTE.C')).read()

    def put(m, fill=False):
        for d in ('BIN', 'LIB', 'DOCS', 'W'): os.makedirs(os.path.join(m, d), exist_ok=True)
        for n, d in sysf.items():
            f = nm(n)
            if f in ('CD.PRG', 'CC.PRG', 'CC1.OVL', 'ASM.PRG', 'SH.PRG', 'ECHO.PRG', 'TYPE.PRG', 'PROTECT.PRG', 'CC.LIB', 'STD.LIB', 'FILE.LIB'):
                if os.path.exists(os.path.join(m, f)): os.remove(os.path.join(m, f))
                open(os.path.join(m, 'LIB' if f.endswith(('LIB', 'OVL')) else 'BIN', f), 'wb').write(d)
        w = os.path.join(m, 'W')
        for n, d in prgs.items(): open(os.path.join(w, n + '.PRG'), 'wb').write(d)
        open(os.path.join(w, 'NOTE.C'), 'w').write(note)
        open(os.path.join(w, 'S.SH'), 'w').write('T1\nECHO next\n')
        for n in ('SONG.TXT', 'SONG2.TXT', 'LOCKED.TXT'): open(os.path.join(w, n), 'wb').write(SONG)
        for n, k in APP.items():
            if k != 0: open(os.path.join(w, 'A' + n + '.TXT'), 'wb').write(b'z' * (k or 0))
        if fill: open(os.path.join(m, 'FILL.BIN'), 'wb').write(bytes(shutil.disk_usage(m).free - 12000))

    cmds = ['PROTECT LOCKED.TXT', 'T1', 'TYPE ONE.TXT', 'T1 > OUT.TXT', 'T2', 'T3', 'T3H', 'T3R'] + ['T4 A%s.TXT' % n for n in APP] + \
           ['T5', 'T6', 'T7', 'S', 'OLD', 'CC NOTE', 'ASM NOTE', 'NOTE', 'NOTE buy milk', 'NOTE "a > b" x', 'NOTE']
    with ThreadPoolExecutor(3) as ex:
        jobs = [ex.submit(drive, base, cmds, put), ex.submit(drive, base, ['T8 SONG2.TXT', 'T8 NEWONE.TXT'], lambda m: put(m, True)),
                ex.submit(drive, base, ['T9', 'T9'], put)]
        (t, got, rc), (tf, gf, rf), (tr, gr, rr) = [j.result() for j in jobs]
    if v: print(re.sub(r'\.{20,}', '...', t + tf + tr))
    said = {}
    for c in cmds: said.setdefault(c, []).append(t.split('/W> ' + c + '\n', 1)[-1].split('LTOS /W> ')[0])
    def says(c, want, k=0, x=None):
        s = (x if x is not None else t).split('/W> ' + c + '\n')
        s = s[k + 1].split('LTOS /W> ')[0] if len(s) > k + 1 else '(not run)'
        return [] if s == want else ['%s: %r, not %r' % (c, s, want)]
    def has(files, g=got): return ['%s: %s' % (p, 'not there' if p not in g else '%d bytes, %r ...' % (len(g[p]), g[p][:40])) for p, d in files.items() if g.get(p) != d]
    one = '1saving\n1half\n10000\n'
    report('a new file, print() still on the screen; nothing is written once it is closed', says('T1', one) + has({'/W/ONE.TXT': b'first\nsecond\n'}))
    report('started with > OUT.TXT: refused, OUT.TXT right', has({'/W/OUT.TXT': b'0saving\n0half\n00000\n'}))
    report('SONG.TXT read and replaced at the same time (6,290 bytes)', says('T2', '111\n') + has({'/W/SONG.TXT': SONG.upper()}))
    report('no fclose: at the end, halt() and run(), the file is closed', says('T3', 'left open\n') + says('T3R', 'kept\n') +
           has({'/W/NOCLOSE.TXT': b'kept', '/W/HALT.TXT': b'kept', '/W/RUN.TXT': b'kept\n'}))
    report('added to a file: new, empty, part of a sector, whole sectors, 33,000 bytes',
           sum([says('T4 A%s.TXT' % n, '11\n') for n in APP], []) + has({'/W/A%s.TXT' % n: b'z' * (k or 0) + LINE * 30 for n, k in APP.items()}))
    e = has({'/W/LOCKED.TXT': SONG, '/W/OK.TXT': b'ok'}) + ['TWO.TXT was made'] * ('/W/TWO.TXT' in got)
    s = said['T5'][0]
    if re.sub(r'A folder, or protected\.\n', '', s) != '0000000\n101\n' or s.count('protected') != 3: e.append(repr(s))
    report('* ? "" a missing folder, a folder, a protected file, a second file: 0', e)
    report('every byte 0-255; fputu 0 7 1802 65535', says('T6', '1142\n'.replace('1142', '1142')) + has({'/W/ALL.BIN': bytes(range(256)), '/W/NUM.TXT': b'0 7 1802 65535'}))
    sec = re.search(r'T7\n1 seconds (\d+)\n', t)
    report('20,000 bytes with fputc, %s s at 3 MHz' % (sec.group(1) if sec else '?'), ([] if sec else ['T7 did not finish']) + has({'/W/BIG.BIN': bytes(i & 255 for i in range(20000))}))
    report('from a script, which goes on', says('S', one + 'next\n'))
    report('made for another kernel: it says so, nothing made', says('OLD', 'Not for this kernel - compile it again.\n') + ['OLD.TXT made'] * ('/W/OLD.TXT' in got))
    e = [] if 'Saved NOTE.PRG' in t else ['NOTE.C: %r' % (said['CC NOTE'] + said['ASM NOTE'])]
    e += says('NOTE', 'No notes yet. To add one: NOTE buy milk\n') + says('NOTE buy milk', 'Saved.\n')
    if not re.fullmatch(rb'20\d\d-\d\d-\d\d  buy milk\r\n20\d\d-\d\d-\d\d  "a > b" x\r\n', got.get('/DOCS/NOTES.TXT', b'')): e.append('NOTES.TXT: %r' % got.get('/DOCS/NOTES.TXT'))
    if got.get('/W/NOTE.PRG') != sysf[b'NOTE    PRG']: e.append('NOTE.PRG made on the card is not the one in the bundle')
    if not re.search(r'NOTE\n1\. \S+  buy milk\n2\. \S+  "a > b" x\n', t): e.append('NOTE shows %r' % t[-300:])
    report('/SRC/NOTE.C made by the card\'s CC and ASM, and run', e)
    full = 'The card is full - %s is as it was.\n'
    e = []
    for f in ('SONG2.TXT', 'NEWONE.TXT'):
        s = tf.split('/W> T8 ' + f + '\n', 1)[-1].split('LTOS /W> ')[0]
        if s != '1early 00' + full % f + '0\n11\n': e.append('%s: %r' % (f, s))
    report('the card full: fputc 0, fclose 0, the old file whole, a new one empty; a small file still goes in', e + has({'/W/SONG2.TXT': SONG, '/W/NEWONE.TXT': b'', '/W/SMALL.TXT': b's'}, gf))
    made = [int(x) for x in re.findall(r'\n(\d+) made\n', tr)]
    k = len([f for f in gr if re.fullmatch(r'/F\d\d\d', f)])
    e = [] if len(made) == 2 and 300 < made[0] < 512 and made == [k, k] and tr.count('The directory is full.') == 2 else ['made %s, %d there: %r' % (made, k, tr[-300:])]
    report('%s files one after another, until the root folder is full; then each replaced' % (made[:1] or '?'), e + has({'/F%03d' % i: b'%d' % i for i in range(k)}, gr))
    report('fsck_msdos: the three cards clean', ['%s' % [rc, rf, rr]] if rc or rf or rr else [])
    print('\nFILELIB: %s' % ('ALL PASS' if ok else 'FAIL'))
    return ok


if __name__ == '__main__':
    sys.exit(0 if main() else 1)
