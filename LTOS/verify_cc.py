# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""CC.PRG (Tiny Stellar C -> 1802 code, on LTOS) on the simulated Elf2K, against SC/tsn.py on the Mac: each program's
.ASM must be tsn's line for line (MEMV.C, the /SRC examples as .C files, tsc_verify's tests); each mistake said with its
line, nothing saved; no CC.LIB said.

    python3 LTOS/verify_cc.py [-v] [name ...]        (names: only those programs, no mistakes)
"""
import os, re, sys, glob
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE); sys.path.insert(0, os.path.join(HERE, '..', 'SC'))
import verify_phase0 as V, verify_phase1 as P1, verify_phase2 as P2, verify_phase3 as P3, build
import tsc, tsn, tsc_verify as TV
KEEP = os.environ.get('CC_KEEP')                   # (a folder: both .ASMs kept there)

BAD = [('E1', 'void main() { u16 x; x = y; }\n', '1: y not defined'),
       ('E2', 'void main() {\n  print("hi")\n}\n', '3: ; expected'),
       ('E3', 'u16 f() { return 1; }\nvoid main() { u16 a; a = f(1); }\n', '2: ) expected'),
       ('E4', 'void main() { u16 a; a = 1 + ; }\n', '1: a value expected'),
       ('E5', 'void f() { }\nvoid main() { u16 a; a = f(); }\n', '2: f() gives no value'),
       ('E6', 'u16 a;\nu16 a;\nvoid main() { }\n', '2: a defined twice'),
       ('E7', 'void main() { break; }\n', '1: break outside a loop'),
       ('E8', 'u8 b[10];\nvoid main() { print(b); print(x); }\n', '2: print(name): name must be a u8 array'),
       ('E9', 'void main() { q(5); }\n', '1: n out of range: q 0-3, ef 1-4, rtc 0-7'),
       ('E10', 'void f() { }\n', '2: no main()'),
       ('E11', 'u8 b[4];\nvoid main() { u8 c[2]; }\n', '2: u8 arrays are declared outside functions'),
       ('E12', 'void main() { u16 x; x = fopen(1); }\n', '1: fopen("name") expected'),
       ('E13', 'void main() { fgetc(); }\n', '1: fgetc() gives a value: use it'),
       ('E14', 'u16 u8;\nvoid main() { }\n', '1: a name expected'),
       ('E15', 'u16 a[4];\nvoid main() { fgets(a); }\n', '2: fgets(name): name must be a u8 array')]
BAD += [('T%d' % i, src, '%d: %s' % (ln, msg)) for i, (src, ln, msg) in enumerate(TV.BAD)]   # (msg: a part of it)


FGTEST = '''u8 b[8];
void main() { u16 n;
  if (!fopen("/T.TXT")) { print("none"); return; }
  while (1) { n = fgets(b); printu(n); putc(':'); if (n == 65535) break; print(b); putc('|'); }
  n = fgets(b); printu(n); print("\\r\\n"); }
'''
FGFILE = b'ab\r\n\r\nlonger line here\n' + b'y' * 700 + b'\nz\nlast'          # (a line over a sector's end; no LF last)
FGWANT = '2:ab|0:|7:longer |7:yyyyyyy|1:z|4:last|65535:65535'
# MEMV's file: blank lines (not verses), spaces in front, a UTF-8 dash, words up against the 76th column, CR LF, no LF
# last. The clock (MV_MI minutes, MV_S seconds) picks verse (MV_S + 60 x MV_MI) % 5 = 0 - the hard one.
MVFILE = ('\r\n\r\n   Blessed are the pure in heart: for they shall see God \u2013 a dash, spaces in front, '
          'and a line long enough to wrap twice at the words, with x' + 'y' * 20 + ' at the edge. (Matthew 5:8)\r\n'
          'Second verse.\r\n\r\nThird verse.\r\nFourth verse.\r\nFifth verse, last, no line end.').encode('utf-8')
MV_MI, MV_S = 41, 20


def mv_want():
    """What MEMV must print for MVFILE at that time: the verse, a word at a time, a new line past 76 columns."""
    v = [l for l in MVFILE.decode('utf-8').split('\r\n') if l]
    out, col = '', 0
    for w in [w for w in v[(MV_S + 60 * MV_MI) % len(v)].split(' ') if w]:
        if col:
            if col + 1 + len(w) > 76: out += '\n'; col = 0
            else: out += ' '; col += 1
        out += ''.join(c if ord(c) < 128 else '-' for c in w); col += len(w)
    return out


def programs(only):
    srcs = {n: open(os.path.join(HERE, '..', 'SC', 'native', n + '.C'), encoding='latin-1').read() for n in ('MEMV', 'TIMER')}
    for f in sorted(glob.glob(os.path.join(HERE, 'src', '*.SC'))):
        srcs[os.path.basename(f)[:-3].upper()] = open(f, encoding='latin-1').read()
    srcs['FGTEST'] = FGTEST
    import tsn_verify as NV
    for k, (src, _, _) in NV.TESTS.items():
        srcs['T' + k.upper()[:7]] = src
    return {k: v for k, v in srcs.items() if not only or k in only}


def main():
    v = '-v' in sys.argv
    only = [a for a in sys.argv[1:] if not a.startswith('-')]
    ok = True
    def report(label, e):
        nonlocal ok
        print('%s: %s' % (label, 'OK' if not e else 'FAIL')); [print('    ' + x) for x in e[:12]]; ok &= not e
    _, syms = build.assemble('cc')
    e = []
    if syms['VEND'] > syms['SYMT']: e.append('the code and its variables end at $%04X, past the names at $%04X' % (syms['VEND'], syms['SYMT']))
    report('CC.PRG fits: $3000-$%04X, %d names from $%04X' % (syms['VEND'], (syms['SYMTOP'] - syms['SYMT']) // 24, syms['SYMT']), e)
    srcs = programs(only)
    want = {}
    for k, src in srcs.items():
        try: want[k] = tsn.compile_text(src)
        except tsc.Error as x: print('%-9s skip (%s)' % (k, x.msg))
    bad = [] if only else BAD
    for name, text, msg in bad:                         # tsn must say each mistake too
        try: tsn.compile_text(text); print('tsn takes %s' % name); ok = False
        except tsc.Error as x:
            if not ('%d: %s' % (x.line, x.msg)).startswith(msg.partition(': ')[0] + ': ') or msg.partition(': ')[2] not in x.msg:
                print('tsn %s: %s (want %s)' % (name, x, msg)); ok = False
    kimg, _ = build.kernel()
    mem, _, _ = build.build(kimg)
    n = 32768
    cf, e2k, st = P1.installed(mem, n)
    def put(m):
        b = os.path.join(m, 'BIN'); os.makedirs(b, exist_ok=True)
        for p in ('CC', 'CD'): open(os.path.join(b, p + '.PRG'), 'wb').write(build.prg(p.lower()))
        open(os.path.join(b, 'CC.LIB'), 'wb').write(open(os.path.join(HERE, 'cc.lib'), 'rb').read())
        d = os.path.join(m, 'SRC'); os.mkdir(d)
        for k in want: open(os.path.join(d, k + '.C'), 'w', encoding='latin-1').write(srcs[k])
        for x, text, _ in bad: open(os.path.join(d, x + '.C'), 'w').write(text)
    img, _ = P2.mac(V.image(cf, n), put)
    P1.load_image(cf, img)
    cmds = ['CC ' + k for k in want] + ['CC ' + x for x, _, _ in bad]
    later = [('LTOS> ', b'CD SRC\r')] + [('/SRC> ', c.encode() + b'\r') for c in cmds + ['MON']]
    b = V.Elf2K(cf, keys=b'', later=later)
    b.rtc = P3.clock()
    at, stat = [], []
    f0 = b.u.feed
    def feed():
        k = len(b.u.later); f0()
        if len(b.u.later) < k: at.append(b.steps); stat.append(b.c.M[0x033F])
    b.u.feed = feed
    s = b.boot_rom(3_000_000_000_000)
    t = re.sub(r'\x1b\[[0-9;?]*[A-Za-z]', '', b.text().replace('\r', ''))
    if v: print(t[-3000:])
    parts = re.split(r'(?m)^LTOS /SRC> ', t)[1:]
    res = dict(zip(cmds, [p.partition('\n')[2] for p in parts]))
    got = {}
    def rd(m):
        for k in list(want) + [x for x, _, _ in bad]:
            p = os.path.join(m, 'SRC', k + '.ASM'); got[k] = open(p, 'rb').read().decode('latin-1') if os.path.exists(p) else None
            if KEEP and got[k] is not None:
                open(os.path.join(KEEP, k + '.CC.ASM'), 'w', encoding='latin-1').write(got[k])
                if k in want: open(os.path.join(KEEP, k + '.TSN.ASM'), 'w', encoding='latin-1').write(want[k])
    P2.mac(V.image(cf, n), rd)
    e = []
    if s != 'stop': e.append('the end: %s' % s)
    for i, k in enumerate(want):
        g, w = got[k], want[k]
        dt = (at[i + 2] - at[i + 1]) / 187500 if i + 2 < len(at) else -1
        if g == w and stat[i + 2] == 0 and 'Saved %s.ASM: %d lines.' % (k, w.count('\n')) in res.get('CC ' + k, ''):
            print('    %-9s same, %5d lines, %4.0f s at 3 MHz' % (k, w.count('\n'), dt)); continue
        if g is None: e.append('%s: no .ASM: %r' % (k, res.get('CC ' + k, '')[:300])); continue
        gl, wl = g.split('\n'), w.split('\n')
        j = next((x for x in range(min(len(gl), len(wl))) if gl[x] != wl[x]), min(len(gl), len(wl)))
        e.append('%s: line %d: CC %r, tsn %r (%d / %d lines) %r' % (k, j + 1, gl[j] if j < len(gl) else None, wl[j] if j < len(wl) else None,
                                                                 len(gl), len(wl), res.get('CC ' + k, '')[-120:]))
    report("CC's .ASM is tsn's, line for line", e)
    e = []
    for x, text, msg in bad:
        r = res.get('CC ' + x, '')
        ln, _, part = msg.partition(': ')
        if not re.search(r'%s\.C line %s: .*%s' % (x, ln, re.escape(part)), r) or got.get(x) is not None or stat[len(want) + bad.index((x, text, msg)) + 2] != 1:
            e.append('%s: %r (want "%s.C line %s", nothing saved, $? 1)' % (x, r[:150], x, msg))
    if bad: report('each mistake said with its line, nothing saved, $? 1', e)
    if not only or 'MEMV' in only:
        e = chain()
        report('on the Elf2K (CC.LIB in the root): CC MEMV, ASM MEMV, MEMV - the verse the clock picks, wrapped at the words (blank lines, spaces in front, a UTF-8 dash); fgets: CR LF, a blank line, too long, over a sector, no LF last, the end', e)
    print('\nCC: %s' % ('ALL PASS' if ok else 'FAIL'))
    return ok


def chain():
    """MEMV.C made into MEMV.PRG on the Elf2K itself (CC, then ASM) and run on MVFILE: its verse must be mv_want's."""
    kimg, _ = build.kernel()
    mem, _, _ = build.build(kimg)
    n = 32768
    cf, e2k, st = P1.installed(mem, n)
    def put(m):
        b = os.path.join(m, 'BIN'); os.makedirs(b, exist_ok=True)
        for p in ('CC', 'ASM', 'CD'): open(os.path.join(b, p + '.PRG'), 'wb').write(build.prg(p.lower()))
        open(os.path.join(m, 'CC.LIB'), 'wb').write(open(os.path.join(HERE, 'cc.lib'), 'rb').read())   # (the root: where CC looks after /BIN)
        os.makedirs(os.path.join(m, 'BIBLE'), exist_ok=True)
        open(os.path.join(m, 'BIBLE', 'MEMVERSE.TXT'), 'wb').write(MVFILE)
        d = os.path.join(m, 'SRC'); os.mkdir(d)
        open(os.path.join(d, 'MEMV.C'), 'w').write(programs(['MEMV'])['MEMV'])
        open(os.path.join(d, 'FGTEST.C'), 'w').write(FGTEST)
        open(os.path.join(m, 'T.TXT'), 'wb').write(FGFILE)
    img, _ = P2.mac(V.image(cf, n), put)
    P1.load_image(cf, img)
    cmds = ['CC MEMV', 'ASM MEMV', 'MEMV', 'CC FGTEST', 'ASM FGTEST', 'FGTEST']
    later = [('LTOS> ', b'CD SRC\r')] + [('/SRC> ', c.encode() + b'\r') for c in cmds + ['MON']]
    b = V.Elf2K(cf, keys=b'', later=later)
    b.rtc = P3.clock(h=7, mi=MV_MI, s=MV_S)
    at = []
    f0 = b.u.feed
    def feed():
        k = len(b.u.later); f0()
        if len(b.u.later) < k: at.append(b.steps)
    b.u.feed = feed
    s = b.boot_rom(3_000_000_000_000)
    t = re.sub(r'\x1b\[[0-9;?]*[A-Za-z]', '', b.text().replace('\r', ''))
    parts = re.split(r'(?m)^LTOS /SRC> ', t)[1:]
    res = dict(zip(cmds, [p.partition('\n')[2] for p in parts]))
    e = []
    if s != 'stop': e.append('the end: %s' % s)
    if 'Saved MEMV.ASM' not in res.get('CC MEMV', ''): e.append('CC: %r' % res.get('CC MEMV'))
    if 'Saved MEMV.PRG' not in res.get('ASM MEMV', ''): e.append('ASM: %r' % res.get('ASM MEMV'))
    a, want = res.get('MEMV', '').strip('\n'), mv_want()
    if a != want: e.append('MEMV printed %r, wanted %r' % (a, want))
    if FGWANT not in res.get('FGTEST', ''): e.append('FGTEST: %r, wanted %r' % (res.get('FGTEST', '')[:200], FGWANT))
    if len(at) >= 4:
        print('    CC %.0f s, ASM %.0f s at 3 MHz; the verse: %s' % ((at[2] - at[1]) / 187500, (at[3] - at[2]) / 187500, a.strip().split('\n')[0][:60]))
    return e


if __name__ == '__main__':
    sys.exit(0 if main() else 1)
