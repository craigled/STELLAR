# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""SNAP.PRG and NOTE.PRG on LTOS in the web Elf2K under Node (websteps.cjs), five cards at once: SNAP saving, listing
and putting back; what it refuses; a full card; a card with no /DOCS, and one with files in the folders' way; NOTE and
its dates. The Mac reads every file back and compares it byte for byte; fsck_msdos checks each card after.

    python3 LTOS/verify_snap.py [-v]
"""
import datetime, glob, json, os, re, shutil, subprocess, sys, tempfile, time
from concurrent.futures import ThreadPoolExecutor
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import verify_phase0 as V
import verify_phase1 as P1
import verify_phase2 as P2
import build

N = 32768
ONE = b''.join(b'line %d of the document\r\n' % i for i in range(60))         # 1,500 bytes or so
TWO = b'the second version\n'
BIG = bytes((i * 7 + (i >> 8)) & 255 for i in range(40000))
W = 'LTOS /W> '
NOTES = (b'2026-11-30  the last of November\r\n2026-12-01  the first\r\n2026-12-05  buy milk\r\ntea with Sam, no date\r\n'
         b'12-05 a note that starts like one\r\n2026-12-20  twenty\r\n2027-01-02  next year\r\n')


def drive(img, cmds, put):
    """cmds: a command, or (command, keys at its (Y/N)) -> ({command: [what it printed, each time]}, the card's files, fsck's answer, all)"""
    img, _ = P2.mac(img, put)
    tmp = tempfile.mkdtemp(); a, b = os.path.join(tmp, 'a.img'), os.path.join(tmp, 'b.img'); open(a, 'wb').write(img)
    st = [['LTOS> ', 'CD /W\r', 60]]; names = []
    for c in cmds:
        c, k = c if isinstance(c, tuple) else (c, None)
        names.append(c); st.append([W, c + '\r', 200])
        if k: st.append(['(Y/N) ', k, 200])
    st.append([W, '', 200])
    node = (sorted(glob.glob(os.path.expanduser('~/.nvm/versions/node/*/bin/node'))) or ['node'])[-1]
    r = subprocess.run(['nice', node, os.path.join(HERE, 'websteps.cjs'), a, b], input=json.dumps(st), capture_output=True, text=True,
                       check=True, env=dict(os.environ, WEBSTEPS_CLOCK='10:00:00'))
    j = json.loads(r.stdout); out = open(b, 'rb').read(); got = {}
    def rd(m):
        for d, ds, fs in os.walk(m):
            ds[:] = [x for x in ds if x[0] != '.']; fs = [x for x in fs if x[0] != '.']     # (what macOS puts there)
            for f in fs: got[os.path.join(d, f)[len(m):]] = open(os.path.join(d, f), 'rb').read()
            for f in ds: got[os.path.join(d, f)[len(m):] + '/'] = b''
    P2.mac(out, rd)
    rc, _ = P2.fsck_free(out); shutil.rmtree(tmp)
    t = j['text'].replace('\r', ''); said = {}
    for p in t.split(W)[1:]:
        c, _, body = p.partition('\n'); said.setdefault(c, []).append(body)
    if j['stuck']: said['stuck'] = ['waiting for %r: %r' % (j['stuck'], t[-300:])]
    return said, got, rc, t


def main():
    v, ok = '-v' in sys.argv, True
    def report(label, e):
        nonlocal ok
        print('%s: %s' % (label, 'OK' if not e else 'FAIL')); [print('    ' + x) for x in e[:14]]; ok &= not e
    kimg, _ = build.kernel(); mem, _, _ = build.build(kimg); cf, _, _ = P1.installed(mem, N); base = V.image(cf, N)
    sysf = dict(build.samples()); nm = lambda n: n[:8].decode().strip() + '.' + n[8:].decode().strip()

    def put(files, docs=True, fill=0):
        def go(m):
            for d in ['BIN', 'W'] + ['DOCS'] * docs: os.makedirs(os.path.join(m, d), exist_ok=True)
            for n, d in sysf.items():
                if nm(n) in ('CD.PRG', 'SNAP.PRG', 'NOTE.PRG', 'SH.PRG', 'ECHO.PRG', 'RM.PRG', 'PROTECT.PRG', 'DIR.PRG', 'TYPE.PRG'):
                    if os.path.exists(os.path.join(m, nm(n))): os.remove(os.path.join(m, nm(n)))
                    open(os.path.join(m, 'BIN', nm(n)), 'wb').write(d)
            for p, d in files.items():
                p = m + p; os.makedirs(os.path.dirname(p), exist_ok=True); open(p, 'wb').write(d)
            if fill: open(os.path.join(m, 'FILL.BIN'), 'wb').write(bytes(shutil.disk_usage(m).free - fill))
        return go

    D = {'/DOCS/MYDOC.TXT': ONE, '/DOCS/MYDOC.RF': b'.ce\nother\n', '/DOCS/BIG.TXT': BIG, '/DOCS/EMPTY.TXT': b'', '/DOCS/README': b'no ext',
         '/DOCS/EXACT.TXT': BIG[:1024], '/DOCS/LOCKED.TXT': b'locked\n', '/DOCS/OLD/X.TXT': b'x', '/W/OUT.TXT': b'out', '/W/MYDOC.TXT': b'not me',
         '/DOCS/FULL.TXT': b'f', '/DOCS/SNAPS/FULL.TXT/999.TXT': b'last', '/DOCS/SNAPS/FULL.TXT/READ.ME': b'',
         '/W/S.SH': b'SNAP NOPE.TXT\nECHO st $?\nSNAP EMPTY.TXT\nECHO st $?\n'}
    A = ['SNAP MYDOC.TXT', 'ECHO the second version > /DOCS/MYDOC.TXT', 'SNAP /DOCS/mydoc.txt', 'SNAP MYDOC.RF', 'SNAP BIG.TXT', 'SNAP EMPTY.TXT',
         'SNAP README', 'SNAP EXACT.TXT', 'SNAP -l MYDOC.TXT', 'SNAP -l', ('SNAP -r MYDOC.TXT 1', 'n'), 'TYPE /DOCS/MYDOC.TXT', ('SNAP -r MYDOC.TXT 1', 'y'),
         'RM /DOCS/SNAPS/MYDOC.TXT/002.TXT', 'SNAP -L ../DOCS/MYDOC.TXT', ('SNAP -r MYDOC.TXT', 'Y'), 'SNAP -l MYDOC.TXT > L.TXT',
         'RM /DOCS/BIG.TXT', 'SNAP -r BIG.TXT 1', 'DIR /DOCS/SNAPS/BIG.TXT', 'SNAP -l']
    B = ['SNAP', 'SNAP -x', 'SNAP -r', 'SNAP MYDOC.TXT EMPTY.TXT', 'SNAP -r MYDOC.TXT x', 'SNAP -r MYDOC.TXT 0', 'SNAP OUT.TXT', 'SNAP /W/OUT.TXT',
         'SNAP /DOCS/OLD/X.TXT', 'SNAP OLD', 'SNAP *.TXT', 'SNAP ..', 'SNAP /NODIR/A.TXT', 'SNAP -l EMPTY.TXT', 'SNAP -r NOPE.TXT', 'SNAP MYDOC.TXT > O.TXT',
         'SNAP FULL.TXT', 'SNAP -r FULL.TXT 7', 'SNAP -r FULL.TXT 1000', 'PROTECT /DOCS/LOCKED.TXT', 'SNAP LOCKED.TXT', 'SNAP -r LOCKED.TXT', 'S']
    BIGV = {'/DOCS/BIG.TXT': BIG, '/DOCS/TINY.TXT': b'tiny', '/DOCS/SNAPS/TINY.TXT/001.TXT': BIG, '/DOCS/SNAPS/GONE.TXT/001.TXT': BIG}
    F = ['SNAP BIG.TXT', ('SNAP -r TINY.TXT 1', 'y'), 'SNAP -r GONE.TXT', 'SNAP TINY.TXT']
    T = datetime.date.today(); y = T.year
    noted = NOTES.replace(b'2026', b'%d' % y).replace(b'2027', b'%d' % (y + 1))
    O = ['NOTE', 'NOTE -l %d-12-05' % y, 'NOTE -l 12-01 12-20', 'NOTE -L 12-20 12-1', 'NOTE -l %d-12-20 %d-01-02' % (y, y + 1), 'NOTE -l 11-29', 'NOTE -l',
         'NOTE -l 13-01', 'NOTE -l 12-01 12-05 12-06', 'NOTE -l soon', 'NOTE -list the parts', 'NOTE Ring the bank', 'NOTE -l t', 'NOTE -l 12-01 TODAY', 'NOTE']
    t0 = time.time()
    with ThreadPoolExecutor(6) as ex:
        ja = ex.submit(drive, base, A, put(D)); jb = ex.submit(drive, base, B, put(D)); jf = ex.submit(drive, base, F, put(BIGV, fill=12000))
        jn = ex.submit(drive, base, ['SNAP A.TXT', 'SNAP -l', 'NOTE buy milk', 'NOTE'], put({}, docs=False))
        jw = ex.submit(drive, base, ['SNAP A.TXT', 'SNAP -l', 'SNAP B.TXT'], put({'/DOCS/A.TXT': b'a', '/DOCS/B.TXT': b'b', '/DOCS/SNAPS': b'a file'}))
        jo = ex.submit(drive, base, O, put({'/DOCS/NOTES.TXT': noted}))
        (sa, ga, ra, ta), (sb, gb, rb, tb), (sf, gf, rf, tf), (sn, gn, rn, tn), (sw, gw, rw, tw), (so, go, ro, to) = [j.result() for j in (ja, jb, jf, jn, jw, jo)]
    if v: print(ta, tb, tf, tn, tw, to)
    print('(%.0f s on the Mac)' % (time.time() - t0))
    def says(s, c, want, k=0):
        g = s.get(c, []); g = g[k] if len(g) > k else '(not run) %s' % s.get('stuck')
        return [] if (re.fullmatch(want, g) if isinstance(want, re.Pattern) else g == want) else ['%s: %r, not %r' % (c, g, want)]
    def has(g, files): return ['%s: %s' % (p, 'not there' if p not in g else '%d bytes, %r ...' % (len(g[p]), g[p][:40])) for p, d in files.items() if g.get(p) != d]
    S = '/DOCS/SNAPS/'; DT = r'\d{4}-\d\d-\d\d \d\d:\d\d'

    e = says(sa, 'SNAP MYDOC.TXT', 'MYDOC.TXT saved as version 1.\n') + says(sa, 'SNAP /DOCS/mydoc.txt', 'MYDOC.TXT saved as version 2.\n')
    for n in ('MYDOC.RF', 'BIG.TXT', 'EMPTY.TXT', 'README', 'EXACT.TXT'): e += says(sa, 'SNAP ' + n, n + ' saved as version 1.\n')
    e += has(ga, {S + 'MYDOC.TXT/001.TXT': ONE, S + 'MYDOC.RF/001.RF': D['/DOCS/MYDOC.RF'], S + 'BIG.TXT/001.TXT': BIG, S + 'EMPTY.TXT/001.TXT': b'',
                  S + 'README/001': b'no ext', S + 'EXACT.TXT/001.TXT': BIG[:1024], '/W/MYDOC.TXT': b'not me'})
    report('SNAP name: its next version, from any folder: 0, 6, 1,024, 1,500 and 40,000 bytes; .TXT and .RF apart', e)
    L = lambda *r: re.compile(r'MYDOC\.TXT - its versions:\n' + ''.join(r'%4d  %s%11d\n' % (n, DT, b) for n, b in r))
    e = says(sa, 'SNAP -l MYDOC.TXT', L((1, len(ONE)), (2, len(TWO)))) + says(sa, 'SNAP -L ../DOCS/MYDOC.TXT', L((1, len(ONE)), (3, len(TWO))))
    if not L((1, len(ONE)), (3, len(TWO)), (4, len(ONE))).fullmatch(ga.get('/W/L.TXT', b'').decode()): e.append('L.TXT %r' % ga.get('/W/L.TXT'))
    al = lambda *r: re.compile(r'Document      Versions  The latest            Bytes\n' + ''.join(r'%s%4d  %s%11d\n' % (n.ljust(18), k, DT, b) for n, k, b in r))
    full = [('FULL.TXT', 1, 4)]
    e += says(sa, 'SNAP -l', al(*full, ('MYDOC.TXT', 2, len(TWO)), ('MYDOC.RF', 1, 10), ('BIG.TXT', 1, 40000), ('EMPTY.TXT', 1, 0), ('README', 1, 6), ('EXACT.TXT', 1, 1024)))
    if T.isoformat() + ' 10:0' not in sa['SNAP -l MYDOC.TXT'][0]: e.append('the time: %r' % sa['SNAP -l MYDOC.TXT'])
    report('SNAP -l name, SNAP -l: number, date and time, bytes; one removed: a gap; into a file with >', e)
    q = lambda n: r'Put version %d \(%s\) back as /DOCS/MYDOC\.TXT\?\nThe one there now is saved first\. \(Y/N\) .?\n' % (n, DT)
    e = says(sa, 'SNAP -r MYDOC.TXT 1', re.compile(q(1) + r'Nothing changed\.\n')) + says(sa, 'TYPE /DOCS/MYDOC.TXT', TWO.decode())
    e += says(sa, 'SNAP -r MYDOC.TXT 1', re.compile(q(1) + r'MYDOC\.TXT saved as version 3\.\nVersion 1 is back as /DOCS/MYDOC\.TXT\.\n'), 1)
    e += says(sa, 'SNAP -r MYDOC.TXT', re.compile(q(3) + r'MYDOC\.TXT saved as version 4\.\nVersion 3 is back as /DOCS/MYDOC\.TXT\.\n'))
    e += says(sa, 'SNAP -r BIG.TXT 1', 'Version 1 is back as /DOCS/BIG.TXT.\n')
    e += has(ga, {'/DOCS/MYDOC.TXT': TWO, S + 'MYDOC.TXT/003.TXT': TWO, S + 'MYDOC.TXT/004.TXT': ONE, '/DOCS/BIG.TXT': BIG})
    report('SNAP -r: N nothing; Y: the one there saved first, then the version back; no number: the latest; one deleted: back, no question', e)

    use = sb['SNAP'][0]; e = [] if use.startswith('SNAP name ') and use.count('\n') == 3 else ['SNAP: %r' % use]
    for c in ('SNAP -x', 'SNAP -r', 'SNAP MYDOC.TXT EMPTY.TXT', 'SNAP -r MYDOC.TXT x', 'SNAP -r MYDOC.TXT 0'): e += says(sb, c, use)
    nd = ': SNAP keeps versions only of documents in /DOCS itself.\n'
    for c, w in (('OUT.TXT', 'There is no /DOCS/OUT.TXT.\n'), ('/W/OUT.TXT', 'OUT.TXT' + nd), ('/DOCS/OLD/X.TXT', 'X.TXT' + nd), ('OLD', 'OLD is a folder.\n'),
                 ('*.TXT', 'That is not a file name.\n'), ('..', 'That is not a file name.\n'), ('-l EMPTY.TXT', 'No versions of EMPTY.TXT.\n'),
                 ('-r NOPE.TXT', 'No versions of NOPE.TXT.\n'), ('MYDOC.TXT > O.TXT', 'SNAP writes files itself: only SNAP -l can be used with >.\n'),
                 ('FULL.TXT', 'It has a version 999, the last there can be: remove some with RM.\n'), ('-r FULL.TXT 7', 'FULL.TXT has no version 7.\n'),
                 ('-r FULL.TXT 1000', 'FULL.TXT has no version 1000.\n'), ('LOCKED.TXT', 'LOCKED.TXT saved as version 1.\n'),
                 ('-r LOCKED.TXT', 'LOCKED.TXT is protected (PROTECT -U to change it).\n')): e += says(sb, 'SNAP ' + c, w)
    if 'older' not in sb['SNAP /NODIR/A.TXT'][0]: e.append('/NODIR: %r' % sb['SNAP /NODIR/A.TXT'])
    e += says(sb, 'S', 'There is no /DOCS/NOPE.TXT.\nst 1\nEMPTY.TXT saved as version 1.\nst 0\n')
    e += has(gb, D) + ['made: ' + p for p in gb if p.startswith(S) and p != S and not re.match(S + '(FULL|LOCKED|EMPTY)', p)]
    report('refused, nothing made: not in /DOCS, a folder, * and .., no such version, 999, a protected one, > ; $? 1 and 0', e)

    e = says(sf, 'SNAP BIG.TXT', re.compile(r'The card is full - 001\.TXT is as it was\.\nNo version was saved\.\n'))
    e += says(sf, 'SNAP -r TINY.TXT 1', re.compile(r'Put version 1 (.|\n)*saved as version 2\.\nThe card is full - TINY\.TXT is as it was\.\n'))
    e += says(sf, 'SNAP -r GONE.TXT', 'The card is full - GONE.TXT is as it was.\n') + says(sf, 'SNAP TINY.TXT', 'TINY.TXT saved as version 3.\n')
    e += has(gf, dict(BIGV, **{S + 'TINY.TXT/002.TXT': b'tiny', S + 'TINY.TXT/003.TXT': b'tiny'})) + [p + ' left' for p in ('/DOCS/GONE.TXT', S + 'BIG.TXT/001.TXT') if p in gf]
    report('a full card: no part of a version left, the document as it was, a small one still goes in', e)
    e = says(sn, 'SNAP A.TXT', 'There is no /DOCS folder. To make it: MKDIR /DOCS\n') + says(sn, 'SNAP -l', 'There is no /DOCS folder. To make it: MKDIR /DOCS\n')
    e += says(sn, 'NOTE buy milk', re.compile(r"(?s).*/DOCS/NOTES\.TXT can't be opened.*")) + says(sw, 'SNAP -l', 'No versions yet. To save one: SNAP MYDOC.TXT\n')
    e += says(sw, 'SNAP A.TXT', re.compile(r'SNAPS in the way.*\n')) + has(gw, {'/DOCS/A.TXT': b'a', '/DOCS/SNAPS': b'a file'})
    report('no /DOCS; a file called SNAPS there', e)

    ls = noted.decode().replace('\r', '').split('\n')[:-1]; pick = lambda *k: ''.join('%d. %s\n' % (i, ls[i - 1]) for i in k)
    un = 'NOTE -l date [date]: 2026-12-20, 12-20 or T (today)\n'
    e = says(so, 'NOTE', pick(1, 2, 3, 4, 5, 6, 7)) + says(so, O[1], pick(3)) + says(so, O[2], pick(2, 3, 6)) + says(so, O[3], pick(2, 3, 6)) + says(so, O[4], pick(6, 7))
    e += says(so, O[5], 'No notes then.\n') + sum([says(so, c, un) for c in O[6:10]], [])
    me = '8. %s  -list the parts\n9. %s  Ring the bank\n' % (T, T)
    e += says(so, 'NOTE -list the parts', 'Saved.\n') + says(so, 'NOTE Ring the bank', 'Saved.\n')
    same = [i + 1 for i, l in enumerate(ls) if l.startswith(T.isoformat())]
    e += says(so, 'NOTE -l t', pick(*same) + me)
    a, b = sorted((datetime.date(y, 12, 1), T)); inr = [i + 1 for i, l in enumerate(ls) if re.match(r'\d{4}-', l) and a.isoformat() <= l[:10] <= b.isoformat()]
    e += says(so, 'NOTE -l 12-01 TODAY', pick(*inr) + me) + says(so, 'NOTE', pick(1, 2, 3, 4, 5, 6, 7) + me, 1)
    e += has(go, {'/DOCS/NOTES.TXT': noted + ('%s  -list the parts\r\n%s  Ring the bank\r\n' % (T, T)).encode()}) + ['/NOTES.TXT made'] * ('/NOTES.TXT' in go)
    report('NOTE: /DOCS/NOTES.TXT; -l one day, two (either way round), over a new year, T; notes with no date left out; what is no date', e)
    report('fsck_msdos: the six cards clean', ['%s' % [ra, rb, rf, rn, rw, ro]] if any((ra, rb, rf, rn, rw, ro)) else [])
    print('\nSNAP, NOTE: %s' % ('ALL PASS' if ok else 'FAIL'))
    return ok


if __name__ == '__main__':
    sys.exit(0 if main() else 1)
