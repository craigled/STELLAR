# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""DBG.PRG (the debugger, LTOS IDE phase 3) on the web Elf2K under Node (websteps.cjs), with a small test program
T.PRG in /P (made here: its argument's first character, then 3-2-1- through a routine of its own, " done" by K_PIN):

 1. DBG T x: it stops on the first instruction, RF -> "x"; s, Enter (s again), a long branch taken, a kernel call
    (K_OUT) as one step ('x' shown); b SUB, b (the list), g: at SUB; d, b AFTER, g: "-2-1- done" then at AFTER;
    r 7 1234 sets R7; s, s off the program's last SEP R5: "DBG: it ended."; T alone afterwards: as it should be.
 2. DBG T: b on the call of SUB, g, s: into SUB; s s s: back after the call; b on the K_PIN call, g, s: past
    its text (" done" shown); m: its bytes; w then m: changed; q: back at the prompt; T: the card's T.PRG still
    runs as it should (DBG's breakpoint bytes never reach the card).
 3. The mistakes: no name (usage), no such file, a file that is not a program; FSCK clean.
 4. g from a breakpoint (a step off it, then it goes back in): b LOOP, g g g: at LOOP with R7 = 3, 2, 1; g: done.
 5. A CC program (CC + ASM on the card first): DBG H, s s s, g: its output, then the prompt (a CC program ends
    with K_MAIN, straight to the prompt: DBG does not see it end).

    python3 LTOS/verify_dbg.py [-v] [scenario numbers]
"""
import os, re, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import verify_phase0 as V
import verify_phase1 as P1
import verify_phase2 as P2
import verify_ide as I
import build

T_ASM = """        INCL    "ltos.inc"
        INCL    "kapi.inc"
        ORG     PRGORG - 6
        DW      PRGORG, PEND - PRGORG, START
        ORG     PRGORG
START:  LDN     RF
        LBZ     NOARG
        SEP     R4
        DW      K_OUT
NOARG:  LDI     3
        PLO     R7
LOOP:   GLO     R7
        ADI     '0'
        SEP     R4
        DW      K_OUT
CALLS:  SEP     R4
        DW      SUB
        DEC     R7
        GLO     R7
        BNZ     LOOP
PINC:   SEP     R4
        DW      K_PIN
        DB      ' done',0DH,0AH,0
AFTER:  LDI     5
        SEP     R5
SUB:    LDI     '-'
        SEP     R4
        DW      K_OUT
SUBR:   SEP     R5
PEND    EQU     $
        END
"""


G_C = '''u16 total;
int neg = 5;
u16 stk[4];
u8 buf[10];
u16 sq(u16 x) {
    u16 r;
    r = x * x;
    return r;
}
void main() {
    u16 i;
    buf[0] = 'o'; buf[1] = 'k'; neg = neg - 10;
    for (i = 0; i < 3; i = i + 1) {
        stk[i] = sq(i);
        total = total + stk[i];
    }
    while (i) { i = i - 1; }
    printu(total);
}
'''


# G in parts: sum() is in the main part, called from both; long() makes part 2 long enough ($5C00 + 1,840 = $6330) to
# go over DBG's own C level, which DBGP has below the parts
GP_C = '''u16 total;
u16 sum(u16 a, u16 b) {
    total = total + 1;
    return a + b;
}
overlay 1 u16 sq(u16 x) {
    return sum(x * x, 0);
}
overlay 2 u16 long(u16 x) {
''' + '    x = sum(x, 1); x = x * 3 / 3;\n' * 25 + '''    return x;
}
void main() {
    u16 i;
    i = sq(5);
    i = long(i);
    printu(i);
}
'''


def tprog():
    src = os.path.join(build.OUT, 'dbgt.asm')
    os.makedirs(build.OUT, exist_ok=True)
    open(src, 'w').write(T_ASM)
    mem, syms = build.assemble('dbgt', src)
    return bytes(mem[a] for a in range(0x2FFA, syms['PEND'])), syms


def main():
    v = '-v' in sys.argv
    pick = [int(x) for x in sys.argv[1:] if x.isdigit()]
    chosen = lambda k: not pick or k in pick
    ok = True
    def report(label, e):
        nonlocal ok
        print('%s: %s' % (label, 'OK' if not e else 'FAIL')); [print('    ' + x) for x in e[:12]]; ok &= not e

    tp, ts = tprog()
    h = lambda n: '%04X' % ts[n]
    kimg, _ = build.kernel()
    mem, _, _ = build.build(kimg)
    n = 16384
    cf, e2k, st = P1.installed(mem, n)
    def put(m):
        for f in ('BIN', 'P'): os.makedirs(os.path.join(m, f), exist_ok=True)
        os.makedirs(os.path.join(m, 'LIB'), exist_ok=True)
        open(os.path.join(m, 'LIB', 'CC.LIB'), 'wb').write(open(os.path.join(HERE, 'cc.lib'), 'rb').read())
        open(os.path.join(m, 'P', 'H.C'), 'wb').write(b'u16 i;\nvoid main() {\n    for (i = 0; i < 3; i = i + 1) {\n        print("hi ");\n    }\n}\n')
        for p in ('dbg', 'dbgp', 'cd', 'fsck', 'cc', 'asm'): open(os.path.join(m, 'BIN', p.upper() + '.PRG'), 'wb').write(build.prg(p))
        open(os.path.join(m, 'LIB', 'CC1.OVL'), 'wb').write(build.cc_ovl())      # (CC's end part)
        open(os.path.join(m, 'P', 'T.PRG'), 'wb').write(tp)
        open(os.path.join(m, 'P', 'G.C'), 'w').write(G_C)
        open(os.path.join(m, 'P', 'GP.C'), 'w').write(GP_C)
        open(os.path.join(m, 'LIB', 'OVL.LIB'), 'wb').write(build.ovl_lib())
        open(os.path.join(m, 'P', 'T.ASM'), 'w').write(T_ASM)
    img, _ = P2.mac(V.image(cf, n), put)

    def run(st):
        t, stuck, out = I.steps(img, st, keep=False)
        p = I.plain(t)
        if v: print(p[-5000:])
        return p, (['stuck at %r: %r' % (stuck, p[-600:])] if stuck else [])

    def inorder(p, wants, e):
        i = 0
        for w in wants:
            j = p.find(w, i)
            if j < 0: e.append('%r not shown (after %r)' % (w, p[max(0, i - 60):i])); return
            i = j + len(w)

    if chosen(1):
        p, e = run([('LTOS> ', 'CD P\r'), ('/P> ', 'DBG T x\r'),
                    ('dbg> ', 'r\r'), ('dbg> ', 's\r'), ('dbg> ', '\r'), ('dbg> ', 's\r'),
                    ('dbg> ', 'b %s\r' % h('SUB')), ('dbg> ', 'b\r'), ('dbg> ', 'g\r'),
                    ('dbg> ', 'd\r'), ('dbg> ', 'b %s\r' % h('AFTER')), ('dbg> ', 'g\r'),
                    ('dbg> ', 'r 7 1234\r'), ('dbg> ', 's\r'), ('dbg> ', 's\r'),
                    ('/P> ', 'T\r'), ('/P> ', '')])
        inorder(p, ['At 3000: 0F', 'RF=70', 'At 3001: C2 30 07', 'At 3004: D4 03 32', 'x', 'At 3007: F8 03',
                    h('SUB') + ' ', 'At %s: F8 2D' % h('SUB'), '-2-1- done', 'At %s: F8 05' % h('AFTER'),
                    'R7=1234', 'At %04X: D5' % (ts['AFTER'] + 2), 'DBG: ended.', '/P> ', '3-2-1- done'], e)
        report('DBG T x: stops at the start (RF -> x), s and Enter, a long branch, K_OUT as one step; b, g, d, '
               'r n val; s off the last SEP R5: it ended; T as before', e)
    if chosen(2):
        p, e = run([('LTOS> ', 'CD P\r'), ('/P> ', 'DBG T\r'),
                    ('dbg> ', 'b %s\r' % h('CALLS')), ('dbg> ', 'g\r'), ('dbg> ', 's\r'), ('dbg> ', 's\r'),
                    ('dbg> ', 's\r'), ('dbg> ', 's\r'),
                    ('dbg> ', 'd %s\r' % h('CALLS')), ('dbg> ', 'b %s\r' % h('PINC')), ('dbg> ', 'g\r'),
                    ('dbg> ', 's\r'), ('dbg> ', 'm 3000\r'), ('dbg> ', 'w %04X 07\r' % (ts['AFTER'] + 1)),
                    ('dbg> ', 'm %s\r' % h('AFTER')), ('dbg> ', 'b 2000\r'), ('dbg> ', 'x\r'), ('dbg> ', 'q\r'),
                    ('/P> ', 'T\r'), ('/P> ', '')])
        inorder(p, ['At %s: D4' % h('CALLS'), 'At %s: F8 2D' % h('SUB'), 'At %04X: D4 03 32' % (ts['SUB'] + 2),
                    'At %s: D5' % h('SUBR'), 'At %04X: 27' % (ts['CALLS'] + 3), 'At %s: D4 03 12' % h('PINC'),
                    ' done', 'At %s: F8 05' % h('AFTER'), '3000: 0F C2 30 07 D4 03 32 F8 03 A7',
                    '%s: F8 07 D5' % h('AFTER'), 'Not in it.', 'g s b d r m w q', '/P> ', '3-2-1- done'], e)
        report('DBG T: into SUB and back, K_PIN stepped past its text; m, w; b outside: no; ?; q: the prompt; '
               'T as before', e)
    if chosen(3):
        p, e = run([('LTOS> ', 'CD P\r'), ('/P> ', 'DBG\r'), ('/P> ', 'DBG NOPE\r'), ('/P> ', 'DBG T.ASM\r'),
                    ('/P> ', 'FSCK\r'), ('/P> ', '')])
        inorder(p, ['Usage: DBG [-b line] name [args]', 'There is no file NOPE.PRG', 'DBG: not a program for $3000-$6BFF.',
                    'No problems found.'], e)
        report('DBG with no name, no such file, not a program; FSCK clean', e)
    if chosen(4):
        p, e = run([('LTOS> ', 'CD P\r'), ('/P> ', 'DBG T\r'), ('dbg> ', 'b %s\r' % h('LOOP')), ('dbg> ', 'g\r'),
                    ('dbg> ', 'g\r'), ('dbg> ', 'g\r'), ('dbg> ', 'g\r'), ('/P> ', '')])
        inorder(p, ['At %s: 87' % h('LOOP'), 'R7=0003', '3-At %s: 87' % h('LOOP'), 'R7=0002', '2-At %s' % h('LOOP'),
                    'R7=0001', '1- done', 'DBG: ended.'], e)
        report('g from a breakpoint: b LOOP, g g g (R7 3 2 1), g: it ended', e)
    if chosen(5):
        p, e = run([('LTOS> ', 'CD P\r'), ('/P> ', 'CC H\r'), ('/P> ', 'ASM H\r'), ('/P> ', 'DBG H\r'),
                    ('dbg> ', 's\r'), ('dbg> ', 's\r'), ('dbg> ', 's\r'), ('dbg> ', 'g\r'), ('/P> ', '')], )
        inorder(p, ['At 3000:', 'dbg> s', 'dbg> s', 'dbg> s', 'hi hi hi ', '/P> '], e)
        if 'DBG: ended.' in p: e.append('a CC program ends by K_MAIN: DBG cannot see it')
        report('a CC program: DBG H, s s s, g: hi hi hi, then the prompt (it ends by K_MAIN)', e)
    if chosen(6):
        p, e = run([('LTOS> ', 'CD P\r'), ('/P> ', 'CC -g G\r'), ('/P> ', 'ASM G\r'), ('/P> ', 'DBG G\r'),
                    ('dbg> ', 's\r'), ('dbg> ', 'p\r'), ('dbg> ', 's\r'), ('dbg> ', 's\r'), ('dbg> ', '\r'),
                    ('dbg> ', 'p x\r'), ('dbg> ', 'n\r'), ('dbg> ', 'n\r'), ('dbg> ', 'p r\r'), ('dbg> ', 'n\r'),
                    ('dbg> ', 'b 15\r'), ('dbg> ', 'b 16\r'), ('dbg> ', 'b\r'), ('dbg> ', 'g\r'),
                    ('dbg> ', 'p stk\r'), ('dbg> ', 'p stk[1]\r'), ('dbg> ', 'p total\r'), ('dbg> ', 'p neg\r'),
                    ('dbg> ', 'p buf\r'), ('dbg> ', 'p sq.x\r'), ('dbg> ', 'p main.i\r'), ('dbg> ', 'p nope\r'),
                    ('dbg> ', 'p stk[4]\r'), ('dbg> ', 'b 40\r'), ('dbg> ', 'd 15\r'), ('dbg> ', 'b\r'),
                    ('dbg> ', 'x\r'), ('dbg> ', 'r\r'), ('dbg> ', 'g\r'), ('dbg> ', 'd\r'), ('dbg> ', 'g\r'),
                    ('/P> ', 'G\r'), ('/P> ', '')])
        inorder(p, ['Line 10 (main)', 'dbg> s', 'Line 12 (main)', 'i = 0', 'Line 13 (main)', 'Line 14 (main)',
                    'Line 7 (sq)', 'x = 0', 'Line 8 (sq)', 'Line 15 (main)', 'Not known.', 'Line 13 (main)', 'Line 15',
                    'Line 17', 'Line 15 (main)', 'Line 17 (main)', 'Line 15 (main)', 'stk = 0 1 0 0',
                    'stk[1] = 1', 'total = 0', 'neg = 65531 (-5)', 'buf = "ok"', 'x = 1', 'i = 1', 'Not known.',
                    ' - out of range.', 'No code there.', 'Line 17 (main)', 'g s n b d p r m w q', 'At ', 'R0=',
                    'Line 17 (main)', '5', '/P> ', '5'], e)
        report('the C level (CC -g): Line n (f) at main, s into sq, n over, Enter, p, p name, p f.name, p a[i], '
               'p a u8 array, an int below 0, b n, b, d n, the end; G as before', e)
    if chosen(7):
        L = GP_C.split('\n').index('    i = sq(5);') + 1
        p, e = run([('LTOS> ', 'CD P\r'), ('/P> ', 'CC -g GP\r'), ('/P> ', 'ASM GP\r'), ('/P> ', 'DBG GP\r'),
                    ('dbg> ', 's\r'), ('dbg> ', 's\r'), ('dbg> ', 'p i\r'), ('dbg> ', 'b 3\r'), ('dbg> ', 'g\r'),
                    ('dbg> ', 'p\r'), ('dbg> ', 'p total\r'), ('dbg> ', 'p sq\r'), ('dbg> ', 'g\r'), ('dbg> ', 'p a\r'), ('dbg> ', 'd\r'),
                    ('dbg> ', 'b 5C10\r'), ('dbg> ', 'b $5C10\r'), ('dbg> ', 'b %d\r' % (L + 2)), ('dbg> ', 'g\r'), ('dbg> ', 'p\r'), ('dbg> ', 'g\r'),
                    ('/P> ', 'GP\r'), ('/P> ', 'DIR *.OVL\r'), ('/P> ', '')])
        at = lambda n, f='main': 'Line %d (%s)' % (n, f)
        inorder(p, [at(L - 2), at(L), at(L + 1), 'i = 25', 'Line 3', at(3, 'sum'), 'a = 25', 'b = 1', 'total = 1', 'Not known.',
                    at(3, 'sum'), 'a = 26', 'Not in it.', at(L + 2), 'i = 50', '50', '/P> ', '50', '/P> '], e)
        report('a CC -g program in parts: DBG starts DBGP; a call into a part is one step; b in a function the parts call, '
               'part 2 loaded over $6330; b in a part: no; G as before', e)
    print('\nDBG: %s' % ('ALL PASS' if ok else 'FAIL'))
    return ok


if __name__ == '__main__':
    sys.exit(0 if main() else 1)
