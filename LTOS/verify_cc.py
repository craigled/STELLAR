# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""CC.PRG (Tiny Stellar C -> 1802 code, on LTOS) on the simulated Elf2K, against SC/tsn.py on the Mac: each program's
.ASM must be tsn's line for line (MEMVERSE.C, the /SRC examples as .C files, tsc_verify's tests); each mistake said with its
line, nothing saved; no CC.LIB said.

    python3 LTOS/verify_cc.py [-v] [-s] [-g] [name ...]   (names: only those programs, no mistakes; -g: CC -g)

It runs in the web Elf2K under Node (webrun.cjs: fast); -s runs CC in the Python simulator instead (slow, and it
checks $? and the time at 3 MHz too).
"""
import os, re, sys, glob
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE); sys.path.insert(0, os.path.join(HERE, '..', 'SC'))
import verify_phase0 as V, verify_phase1 as P1, verify_phase2 as P2, verify_phase3 as P3, build
import tsc, tsn, tsc_verify as TV
KEEP = os.environ.get('CC_KEEP')
G = '-g' in sys.argv                               # -g: CC -g against tsn -g (DBG's markers and names)                   # (a folder: both .ASMs kept there)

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
       ('E15', 'u16 a[4];\nvoid main() { fgets(a); }\n', '2: the name of a u8 array expected'),
       ('E16', 'void main() { u16 n; n = args(n); }\n', '1: the name of a u8 array expected'),
       ('E17', 'void main() { int x; x = fopen(x); }\n', '1: fopen("name") expected'),
       ('E18', 'void f(u8 x) { }\nvoid main() { }\n', '1: u16 or int expected'),
       ('E19', 'int int;\nvoid main() { }\n', '1: a name expected'),
       ('E20', 'void main() { int a[3]; }\n', '1: arrays are declared outside functions'),
       ('E21', 'extern "XTEST.LIB";\nextern "XTEST.LIB";\nvoid main() { }\n', '2: one extern file only'),
       ('E22', 'extern foo x();\nvoid main() { }\n', '1: void, u16 or int expected'),
       ('E23', 'extern u16 f(u16, u16, int c, u16);\nvoid main() { }\n', '1: an extern takes 3 values at most'),
       ('E24', 'extern "NOPE.LIB";\nvoid main() { }\n', '3: the extern file is not in /LIB or here'),
       ('E25', 'extern u16 f(u16);\nvoid main() { f(1, 2); }\n', '2: ) expected'),
       ('E26', 'void main() { u16 x; x = run("DIR"); }\n', '1: run() gives no value'),
       ('E27', 'void main() {\n  run(5);\n}\n', '2: run("cmd") expected'),
       ('E28', 'u16 a[3];\nvoid main() { run(a); }\n', '2: run("cmd") expected')]
BAD += [('O1', 'overlay 0 void f() { }\nvoid main() { }\n', '1: overlay: a part 1-9 expected'),
        ('O2', 'overlay 10 void f() { }\nvoid main() { }\n', '1: overlay: a part 1-9 expected'),
        ('O3', 'overlay 257 void f() { }\nvoid main() { }\n', '1: overlay: a part 1-9 expected'),
        ('O4', 'overlay 1 u16 n;\nvoid main() { }\n', '1: overlay n: a function expected'),
        ('O5', 'overlay 1 u8 b[4];\nvoid main() { }\n', '1: overlay n: a function expected'),
        ('O6', 'overlay void f() { }\nvoid main() { }\n', '1: void is not a constant'),
        ('O7', 'u16 overlay;\nvoid main() { }\n', '1: a name expected')]
BAD += [('T%d' % i, src, '%d: %s' % (ln, msg)) for i, (src, ln, msg) in enumerate(TV.BAD)]   # (msg: a part of it)


# OVT: overlay n - functions in parts, void u16 int, some of one part apart, a const as its number, texts of a part's own
# (print, fopen, run), a text as a value (the main part's), first values, FILE and FILE.LIB's file beside OVL.LIB
OVT = '''extern "XTEST.LIB";
extern u16 xadd(u16 a, u16 b);
const LAST = 9; u16 n; int t[3]; u8 b[20];
u16 plain(u16 x) { print("plain"); return x + 1; }
overlay 1 u16 one(u16 x) { u16 k = 5; print("one"); return plain(x) * k; }
overlay LAST int nine(int x, u16 y) { t[1] = one("a value"); print(b); if (x < 0) return -x; return xadd(x, y) / 3; }
overlay 1 void again() { if (!fopen("NONE.TXT")) print("\\t\\"none\\"\\r\\n"); while (n) { n--; if (n == 3) break; } }
u16 mid() { return 7; }
overlay 2 void go() { n = fgets(b); run("ECHO gone"); }
void main() { u16 k = 2; again(); printu(one(k)); printi(nine(-3, 4)); print("main"); if (k == 9) go(); mid(); }
'''


INTT = '''int a, t[4];
u16 u;
u8 b[40];
int sq(int x) { return x * x; }
int half(u16 n, int m) { return m / 2 + n; }
void main() {
  int i; u16 n;
  a = -7; u = 65535;
  printi(a); putc(' '); printi(a / 2); putc(' '); printi(a % 3); putc(' '); printi(a >> 1); putc(' ');
  if (a < 0) print("neg "); if (u < 0) print("BAD "); if (u > 0) print("big ");
  if (a < -6) print("lt "); if (a > -8) print("gt "); if (a <= a) print("le "); if (-1 >= a) print("ge ");
  for (i = -3; i <= 3; i++) { printi(i); putc(','); }
  t[1] = -300; printi(t[1] / 7); putc(' '); t[2] = 5; t[2] -= 9; printi(t[2] % 3); putc(' ');
  printi(sq(-12)); putc(' '); printi(-32768); putc(' '); printi(32767 + 1); putc(' '); printu(-1);
  i = 100; i /= -3; putc(' '); printi(i); i = -20; putc(32); printi(half(10, i)); putc(' ');
  if (sq(3) > -1 && i < 0) print("ok ");
  n = args(b); print("\\r\\nargs["); print(b); print("] "); printu(n);
  if (n) { if (fopen(b)) print(" opened"); else print(" none"); }
  print("\\r\\n");
}
'''
XTEST = """; XTEST.LIB - routines for verify_cc's EXTT (extern): values in RF, RD, RC; the answer in RD
xadd:   GLO     RD              ; RD = RF + RD
        STR     R2
        GLO     RF
        ADD
        PLO     RD
        GHI     RD
        STR     R2
        GHI     RF
        ADC
        PHI     RD
        SEP     R5
xsum3:  SEP     R4              ; RD = RF + RD + RC
        DW      xadd
        GHI     RC
        PHI     RF
        GLO     RC
        PLO     RF
        SEP     R4
        DW      xadd
        SEP     R5
xlen:   LDI     0               ; RD = the length of the text at RF
        PHI     RD
        PLO     RD
xl1:    LDA     RF
        BZ      xl9
        INC     RD
        BR      xl1
xl9:    SEP     R5
xneg:   GLO     RF              ; RD = -RF
        SDI     0
        PLO     RD
        GHI     RF
        SDBI    0
        PHI     RD
        SEP     R5
;@+XTEST2.LIB
bad:    this is not 1802 code
"""
XTEST2 = """; XTEST2.LIB - XTEST.LIB goes on here (;@+)
xput:   LDA     RF              ; the text at RF out
        BZ      xp9
        SEP     R4
        DW      F_TYPE
        BR      xput
xp9:    SEP     R5
;@ (not copied from here on)
bad2:   this is not 1802 code either
"""
EXTT = '''extern "XTEST.LIB";
extern u16 xadd(u16, u16);
extern u16 xsum3(u16 a, u16 b, u16 c);
extern u16 xlen(u16 p);
extern int xneg(int);
extern void xput(u16);
u8 b[20];
u16 t[3];
void main() { u16 i; i = 5;
  printu(xadd(i, 7)); putc(' '); printu(xsum3(1, xadd(2, 3), i * 2)); putc(' ');
  b[0] = 'h'; b[1] = 'i'; printu(xlen(b)); putc(' '); xput(b); putc(' '); printi(xneg(9)); putc(' ');
  if (xneg(3) < 0) print("neg"); t[0] = 1; printu(xadd(t, 0) - t); putc(' ');
  printu(1 + xadd(2, xsum3(3, 4, 5))); xput(" ok"); printu(xlen("abc")); print("\\r\\n"); }
'''
EXTWANT = '12 16 2 hi -9 neg0 15 ok3'
INTWANT = '-7 -3 -1 -4 neg big lt gt le ge -3,-2,-1,0,1,2,3,-42 -1 144 -32768 -32768 65535 -33 0 ok '
FGTEST = '''u8 b[8];
void main() { u16 n;
  if (!fopen("/T.TXT")) { print("none"); return; }
  while (1) { n = fgets(b); printu(n); putc(':'); if (n == 65535) break; print(b); putc('|'); }
  n = fgets(b); printu(n); print("\\r\\n"); }
'''
FGFILE = b'ab\r\n\r\nlonger line here\n' + b'y' * 700 + b'\nz\nlast'          # (a line over a sector's end; no LF last)
FGWANT = '2:ab|0:|7:longer |7:yyyyyyy|1:z|4:last|65535:65535'
# MEMVERSE's file: blank lines (not verses), spaces in front, a UTF-8 dash, words up against the 76th column, CR LF, no LF
# last. The clock (MV_MI minutes, MV_S seconds) picks verse (MV_S + 60 x MV_MI) % 5 = 0 - the hard one.
MVFILE = ('\r\n\r\n   Blessed are the pure in heart: for they shall see God \u2013 a dash, spaces in front, '
          'and a line long enough to wrap twice at the words, with x' + 'y' * 20 + ' at the edge. (Matthew 5:8)\r\n'
          'Second verse.\r\n\r\nThird verse.\r\nFourth verse.\r\nFifth verse, last, no line end.').encode('utf-8')
MV_MI, MV_S = 41, 20


def mv_want():
    """What MEMVERSE must print for MVFILE at that time: the verse, a word at a time, a new line past 76 columns."""
    v = [l for l in MVFILE.decode('utf-8').split('\r\n') if l]
    out, col = '', 0
    for w in [w for w in v[(MV_S + 60 * MV_MI) % len(v)].split(' ') if w]:
        if col:
            if col + 1 + len(w) > 76: out += '\n'; col = 0
            else: out += ' '; col += 1
        out += ''.join(c if ord(c) < 128 else '-' for c in w); col += len(w)
    return out


RUNT = '''// RUNT: run() - the line run as if typed; the program is not come back to
u8 a[300];
void main() {
  u16 n, i;
  print("before\\r\\n");
  n = args(a);
  if (n == 0) run("ECHO after");
  if (a[0] == 'R') {
    fopen("/BIN/F.TXT");                // (the kernel's folder is /BIN now: the line must still start here)
    run("ECHO hi > X.TXT");
  }
  if (a[0] == 'L') {
    a[0] = 'E'; a[1] = 'C'; a[2] = 'H'; a[3] = 'O'; a[4] = ' ';
    for (i = 5; i < 299; i++) a[i] = 'X';
    a[299] = 0;
  }
  run(a);
  print("never\\r\\n");
}
'''


# NAMES: 30 variables, 60 functions and 25 consts, 115 names known at once (CC.PRG had room for 58 before its end part
# went to CC1.OVL; now 123). (The variables' own limit, 512 bytes of their names, is not touched.)
NAMES = ''.join('u16 v%d;\n' % i for i in range(30)) + ''.join('const K%d = %d;\n' % (i, i) for i in range(25)) + \
    ''.join('u16 f%d() { return v%d + K%d; }\n' % (i, i % 30, i % 25) for i in range(60)) + \
    'void main() {\n' + ''.join('    v%d = %d;\n' % (i, i) for i in range(30)) + \
    '    printu(f0() + f59() + v29); print("\\r\\n");\n}\n'

def programs(only):
    srcs = {n: open(os.path.join(HERE, d, n + '.C'), encoding='latin-1').read() for d, n in ((os.path.join('..', 'SC', 'native'), 'MEMVERSE'), ('src', 'TIMER'))}
    for f in sorted(glob.glob(os.path.join(HERE, 'src', '*.SC'))):
        srcs[os.path.basename(f)[:-3].upper()] = open(f, encoding='latin-1').read()
    srcs['FGTEST'] = FGTEST
    srcs['INTT'] = INTT
    srcs['EXTT'] = EXTT
    srcs['OVT'] = OVT
    srcs['OVEIGHT8'] = OVT
    srcs['RUNT'] = RUNT
    srcs['MENU'] = open(os.path.join(HERE, 'src', 'MENU.C'), encoding='latin-1').read()
    srcs['NAMES'] = NAMES
    srcs['SPLASH'] = open(os.path.join(HERE, 'src', 'SPLASH.C'), encoding='latin-1').read()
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
    import tempfile
    xd = tempfile.mkdtemp(); open(os.path.join(xd, 'XTEST.LIB'), 'w').write(XTEST); open(os.path.join(xd, 'XTEST2.LIB'), 'w').write(XTEST2); tsn.EXTDIRS.insert(0, xd)
    _, syms = build.assemble('cc')
    e = []
    if syms['CORE_END'] > syms['SYMT'] or syms['PEND'] > syms['SYMTOP']: e.append('the main part ends at $%04X, the start-up part at $%04X' % (syms['CORE_END'], syms['PEND']))
    report('CC.PRG fits: main part $3000-$%04X, start-up part to $%04X (under the names); %d names from $%04X; CC1.OVL %d bytes at $%04X' % (syms['CORE_END'], syms['PEND'], (syms['SYMTOP'] - syms['SYMT']) // 24, syms['SYMT'], len(build.cc_ovl()), syms['ENDWIN']), e)
    srcs = programs(only)
    want = {}
    for k, src in srcs.items():
        try: want[k] = tsn.compile_text(src, G, k)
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
        os.makedirs(os.path.join(m, 'LIB'), exist_ok=True); open(os.path.join(m, 'LIB', 'CC1.OVL'), 'wb').write(build.cc_ovl())   # (CC's end part)
        open(os.path.join(b, 'CC.LIB'), 'wb').write(open(os.path.join(HERE, 'cc.lib'), 'rb').read())
        os.makedirs(os.path.join(m, 'LIB'), exist_ok=True)
        open(os.path.join(m, 'LIB', 'XTEST.LIB'), 'w').write(XTEST)
        open(os.path.join(m, 'LIB', 'XTEST2.LIB'), 'w').write(XTEST2)
        open(os.path.join(m, 'LIB', 'OVL.LIB'), 'wb').write(build.ovl_lib())
        open(os.path.join(m, 'LIB', 'STD.LIB'), 'wb').write(open(os.path.join(HERE, 'std.lib'), 'rb').read())
        d = os.path.join(m, 'SRC'); os.mkdir(d)
        for k in want: open(os.path.join(d, k + '.C'), 'w', encoding='latin-1').write(srcs[k])
        for x, text, _ in bad: open(os.path.join(d, x + '.C'), 'w').write(text)
    img, _ = P2.mac(V.image(cf, n), put)
    if '-s' not in sys.argv:
        web(img, want, bad, report)
        if not only or 'INTT' in only or 'EXTT' in only:
            report('on the Elf2K (CC.LIB in the root): CC, ASM and run INTT (int, printi, args, fopen(b)), FGTEST and EXTT (extern)', webchain(cf, n))
        if not only or 'RUNT' in only:
            report('on the Elf2K: RUNT (run): the line run, cut at 255, > on the program and on the line, from a script, '
                   'in the current folder, FSCK clean', runchain(cf, n))
        print('\nCC: %s' % ('ALL PASS' if ok else 'FAIL'))
        return ok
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
    if not only or 'MEMVERSE' in only:
        e = chain()
        report('on the Elf2K (CC.LIB in the root): CC MEMVERSE, ASM MEMVERSE, MEMVERSE - the verse the clock picks, wrapped at the words (blank lines, spaces in front, a UTF-8 dash); fgets: CR LF, a blank line, too long, over a sector, no LF last, the end', e)
    print('\nCC: %s' % ('ALL PASS' if ok else 'FAIL'))
    return ok


def web(img, want, bad, report):
    """The CC runs in the web Elf2K under Node (verify_search.webrun) -> ok."""
    import verify_search as VS
    names = list(want) + [x for x, _, _ in bad]
    cmds = [('CC -g /SRC/' if G else 'CC /SRC/') + k for k in names]
    res, out = VS.webrun(img, cmds, keep=True)
    got = {}
    def rd(m):
        for k in names:
            p = os.path.join(m, 'SRC', k + '.ASM'); got[k] = open(p, 'rb').read().decode('latin-1') if os.path.exists(p) else None
            if KEEP and got[k] is not None:
                open(os.path.join(KEEP, k + '.CC.ASM'), 'w', encoding='latin-1').write(got[k])
                if k in want: open(os.path.join(KEEP, k + '.TSN.ASM'), 'w', encoding='latin-1').write(want[k])
    P2.mac(out, rd)
    e = ['stuck at %s' % res['_stuck']] if res.get('_stuck') else []
    for k in want:
        g, w = got[k], want[k]
        r = '\n'.join(res.get(('CC -g /SRC/' if G else 'CC /SRC/') + k, []))
        if g == w and '%s.ASM: %d lines.' % (k, w.count('\n')) in r:
            print('    %-9s same, %5d lines' % (k, w.count('\n'))); continue
        if g is None: e.append('%s: no .ASM: %r' % (k, r[:300])); continue
        gl, wl = g.split('\n'), w.split('\n')
        j = next((x for x in range(min(len(gl), len(wl))) if gl[x] != wl[x]), min(len(gl), len(wl)))
        e.append('%s: line %d: CC %r, tsn %r (%d / %d lines) %r' % (k, j + 1, gl[j] if j < len(gl) else None, wl[j] if j < len(wl) else None,
                                                                 len(gl), len(wl), r[-120:]))
    report("CC's .ASM is tsn's, line for line", e)
    e = []
    for x, text, msg in bad:
        r = '\n'.join(res.get(('CC -g /SRC/' if G else 'CC /SRC/') + x, []))
        ln, _, part = msg.partition(': ')
        if not re.search(r'%s\.C line %s: .*%s' % (x, ln, re.escape(part)), r) or got.get(x) is not None:
            e.append('%s: %r (want "%s.C line %s", nothing saved)' % (x, r[:150], x, msg))
    if bad: report('each mistake said with its line, nothing saved', e)


def webchain(cf, n):
    """INTT.C and FGTEST.C made into .PRGs on the Elf2K itself (CC, then ASM) in the web Elf2K, and run."""
    import verify_search as VS
    def put(m):
        b = os.path.join(m, 'BIN'); os.makedirs(b, exist_ok=True)
        for p in ('CC', 'ASM'): open(os.path.join(b, p + '.PRG'), 'wb').write(build.prg(p.lower()))
        os.makedirs(os.path.join(m, 'LIB'), exist_ok=True); open(os.path.join(m, 'LIB', 'CC1.OVL'), 'wb').write(build.cc_ovl())   # (CC's end part)
        open(os.path.join(m, 'CC.LIB'), 'wb').write(open(os.path.join(HERE, 'cc.lib'), 'rb').read())   # (the root: where CC looks after /BIN)
        open(os.path.join(m, 'INTT.C'), 'w').write(INTT)
        open(os.path.join(m, 'EXTT.C'), 'w').write(EXTT)
        open(os.path.join(m, 'XTEST.LIB'), 'w').write(XTEST)        # (not in /LIB: the name as given)
        open(os.path.join(m, 'XTEST2.LIB'), 'w').write(XTEST2)
        open(os.path.join(m, 'FGTEST.C'), 'w').write(FGTEST)
        open(os.path.join(m, 'T.TXT'), 'wb').write(FGFILE)
    img, _ = P2.mac(V.image(cf, n), put)
    cmds = ['CC INTT', 'ASM INTT', 'INTT T.TXT', 'INTT   NOFILE.TXT', 'CC FGTEST', 'ASM FGTEST', 'FGTEST', 'CC EXTT', 'ASM EXTT', 'EXTT']
    res, _ = VS.webrun(img, cmds)
    e = ['stuck at %s' % res['_stuck']] if res.get('_stuck') else []
    for c, w in (('INTT T.TXT', [INTWANT, 'args[T.TXT] 5 opened']), ('INTT   NOFILE.TXT', [INTWANT, 'args[NOFILE.TXT] 10 none'])):
        if res.get(c) != w: e.append('%s: %r, wanted %r' % (c, res.get(c), w))
    if FGWANT not in '\n'.join(res.get('FGTEST', [])): e.append('FGTEST: %r, wanted %r' % (res.get('FGTEST'), FGWANT))
    if res.get('EXTT') != [EXTWANT]: e.append('EXTT: %r, wanted %r' % (res.get('EXTT'), EXTWANT))
    return e


def runchain(cf, n):
    """RUNT.C made on the Elf2K (CC, ASM) in the web Elf2K and run: run() must work as a line typed after it."""
    import verify_search as VS
    def put(m):
        b = os.path.join(m, 'BIN'); os.makedirs(b, exist_ok=True)
        for p in ('CC', 'ASM', 'ECHO', 'CAT', 'FSCK', 'SH'): open(os.path.join(b, p + '.PRG'), 'wb').write(build.prg(p.lower()))
        os.makedirs(os.path.join(m, 'LIB'), exist_ok=True); open(os.path.join(m, 'LIB', 'CC1.OVL'), 'wb').write(build.cc_ovl())   # (CC's end part)
        open(os.path.join(b, 'F.TXT'), 'w').write('wrong\n')
        open(os.path.join(m, 'CC.LIB'), 'wb').write(open(os.path.join(HERE, 'cc.lib'), 'rb').read())
        open(os.path.join(m, 'RUNT.C'), 'w').write(RUNT)
        open(os.path.join(m, 'S.SH'), 'w').write('RUNT\nECHO next\n')
    img, _ = P2.mac(V.image(cf, n), put)
    cmds = ['CC RUNT', 'ASM RUNT', 'RUNT', 'RUNT L', 'RUNT > LOG2.TXT', 'RUNT R > LOG.TXT', 'S', 'FSCK']
    res, out = VS.webrun(img, cmds, keep=True)
    e = ['stuck at %s' % res['_stuck']] if res.get('_stuck') else []
    for c, w in (('RUNT', ['before', 'after']), ('RUNT L', ['before', 'X' * 250]), ('RUNT > LOG2.TXT', ['after']),
                 ('RUNT R > LOG.TXT', []), ('S', ['before', 'after', 'next'])):
        if res.get(c) != w: e.append('%s: %r, wanted %r' % (c, res.get(c), w))
    if 'No problems found.' not in '\n'.join(res.get('FSCK', [])): e.append('FSCK: %r' % res.get('FSCK'))
    files = {}
    def rd(m):
        for f in ('LOG.TXT', 'LOG2.TXT', 'X.TXT', 'BIN/X.TXT'):
            p = os.path.join(m, f); files[f] = open(p, 'rb').read() if os.path.exists(p) else None
    P2.mac(out, rd)
    for f, w in (('LOG.TXT', b'before\n'), ('LOG2.TXT', b'before\n'), ('X.TXT', b'hi\n'), ('BIN/X.TXT', None)):
        if files[f] != w: e.append('%s: %r, wanted %r' % (f, files[f], w))
    return e


def chain():
    """MEMVERSE.C made into MEMVERSE.PRG on the Elf2K itself (CC, then ASM) and run on MVFILE: its verse must be mv_want's."""
    kimg, _ = build.kernel()
    mem, _, _ = build.build(kimg)
    n = 32768
    cf, e2k, st = P1.installed(mem, n)
    def put(m):
        b = os.path.join(m, 'BIN'); os.makedirs(b, exist_ok=True)
        for p in ('CC', 'ASM', 'CD'): open(os.path.join(b, p + '.PRG'), 'wb').write(build.prg(p.lower()))
        os.makedirs(os.path.join(m, 'LIB'), exist_ok=True); open(os.path.join(m, 'LIB', 'CC1.OVL'), 'wb').write(build.cc_ovl())   # (CC's end part)
        open(os.path.join(m, 'CC.LIB'), 'wb').write(open(os.path.join(HERE, 'cc.lib'), 'rb').read())   # (the root: where CC looks after /BIN)
        os.makedirs(os.path.join(m, 'BIBLE'), exist_ok=True)
        open(os.path.join(m, 'BIBLE', 'MEMVERSE.TXT'), 'wb').write(MVFILE)
        d = os.path.join(m, 'SRC'); os.mkdir(d)
        open(os.path.join(d, 'MEMVERSE.C'), 'w').write(programs(['MEMVERSE'])['MEMVERSE'])
        open(os.path.join(d, 'FGTEST.C'), 'w').write(FGTEST)
        open(os.path.join(m, 'T.TXT'), 'wb').write(FGFILE)
    img, _ = P2.mac(V.image(cf, n), put)
    P1.load_image(cf, img)
    cmds = ['CC MEMVERSE', 'ASM MEMVERSE', 'MEMVERSE', 'CC FGTEST', 'ASM FGTEST', 'FGTEST']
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
    if 'Saved MEMVERSE.ASM' not in res.get('CC MEMVERSE', ''): e.append('CC: %r' % res.get('CC MEMVERSE'))
    if 'Saved MEMVERSE.PRG' not in res.get('ASM MEMVERSE', ''): e.append('ASM: %r' % res.get('ASM MEMVERSE'))
    a, want = res.get('MEMVERSE', '').strip('\n'), mv_want()
    if a != want: e.append('MEMVERSE printed %r, wanted %r' % (a, want))
    if FGWANT not in res.get('FGTEST', ''): e.append('FGTEST: %r, wanted %r' % (res.get('FGTEST', '')[:200], FGWANT))
    if len(at) >= 4:
        print('    CC %.0f s, ASM %.0f s at 3 MHz; the verse: %s' % ((at[2] - at[1]) / 187500, (at[3] - at[2]) / 187500, a.strip().split('\n')[0][:60]))
    return e


if __name__ == '__main__':
    sys.exit(0 if main() else 1)
