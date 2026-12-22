# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""OVL.LIB (ovl.lib.in: a program's parts - _OVCALL and the loader; PLANS/LTOS-OVERLAYS.md) on the simulated Elf2K.
C programs split into parts here, as CC's "overlay n" will (ovsplit), assembled by asmparts.py; some by the card's own CC and ASM.
Each answer is worked out here in Python. Parts calling parts and coming back; text in a part; a file read, and one
written, a byte at a time by functions in different parts; a part of 4,096 bytes over several clusters; parts beside
the program, in /LIB, /BIN, a folder in /BIN and the root, and by a path; missing, of another build, too big, empty.

    python3 LTOS/verify_ovl.py [-v]
"""
import os, re, sys, time, zlib
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.join(HERE, '..', 'SC')]
import verify_phase0 as V
import verify_phase1 as P1
import verify_phase2 as P2
import verify_phase3 as P3
import build, asmparts, tsn
CLK = 375000                                                # (instructions' machine cycles a second, 3 MHz)


def ovsplit(c, name, parts, fill={}):
    """c compiled by tsn, its functions in parts ({function: part}) moved there with the texts only they use -> .ASM.
    fill: {part: bytes} the part made that long."""
    blocks, core, cur, text = {}, [], None, {}
    for ln in tsn.compile_text(c).split('\n'):
        m = re.match(r'(F_\w+|_\w+|S\d+|V\w*|B\w*):', ln)              # (not a label inside a function: L12)
        if m:
            lab = m.group(1)
            cur = lab[2:] if lab.startswith('F_') and lab[2:] in parts else None
            if cur: ln = 'P_' + ln[2:]
            if re.fullmatch(r'S\d+', lab): cur = ('text', lab)
        if isinstance(cur, tuple): text.setdefault(cur[1], []).append(ln)
        elif cur: blocks.setdefault(cur, []).append(ln)
        else: core.append(ln)
    use = lambda lab, ls: any(re.search(r'\b%s\b' % lab, l) for l in ls)
    home = {}
    for s in text:
        ps = set(parts[f] for f in blocks if use(s, blocks[f])) | ({0} if use(s, core) else set())
        home[s] = ps.pop() if len(ps) == 1 else 0
    lib = build.ovl_lib().decode().expandtabs(8).split('\n')
    out = []
    for ln in core:
        if ln == '_BSS:':
            for s in text:
                if home[s] == 0: out += text[s]
            out += lib
            for f, p in parts.items(): out += ['F_%s:' % f, '        SEP     R4', '        DW      _OVCALL', '        DB      %d' % p, '        DW      P_%s' % f, '        SEP     R5']
            out += ["_OVN:   DB      '%s'" % ((name + '1').ljust(8) + 'OVL'), ln, '_OVV:   DS      36']; continue
        if ln.strip() == 'END':
            for p in sorted(set(parts.values())):
                out += ['        PART    %d' % p, '_OWB%d:  DB      %d' % (p, p), '        DW      _OVID']
                for f in parts:
                    if parts[f] == p: out += blocks[f]
                for s in text:
                    if home[s] == p: out += text[s]
                if p in fill: out.append('_OWE%d:  DS      %d - (_OWE%d - _OWB%d)' % (p, fill[p], p, p))
                out.append('        ENDP')
        out.append(ln)
    out[0:0] = ['_OVNL   EQU     %d' % len(name), '_OVID   EQU     0%04XH' % (zlib.crc32(c.encode()) & 0xFFFF)]
    return '\n'.join(out)


T1 = '''u16 n; u16 i;
u16 twice(u16 x) { return x + x; }
u16 sq(u16 x) { print("<one>"); return x * x; }
u16 b(u16 x) { return twice(x) + 1; }
u16 c3(u16 x) { print("<three>"); return sq(x) + 1; }
u16 a(u16 x) { print("<two>"); n = b(x) + sq(x) + c3(x); print("<two again>"); return n; }
void nl() { print("\\r\\n"); }
void main() { printu(a(3)); nl(); for (i = 0; i < 4; i++) { printu(sq(i)); putc(32); } nl(); printu(a(10)); nl(); print("over"); nl(); }
'''
P1_ = {'sq': 1, 'a': 2, 'b': 2, 'c3': 3}
A = lambda x: '<two><one><three><one><two again>%d' % (2 * x + 1 + x * x + x * x + 1)
W1 = A(3) + '\n' + ''.join('<one>%d ' % (k * k) for k in range(4)) + '\n' + A(10) + '\nover\n'
T2 = '''extern "FILE.LIB"; extern u16 fcreate(u16 n); extern u16 fputc(u16 c); extern u16 fclose();
u16 c; u16 k;
u16 up(u16 x) { if (x >= 97 && x <= 122) return x - 32; return x; }
u16 count(u16 x) { if (x == 10) { k = k + 1; putc(46); } return k; }
void main() { printu(fopen("IN.TXT")); printu(fcreate("OUT.TXT")); k = 0; while (1) { c = fgetc(); if (c == 65535) break; fputc(up(c)); count(c); }
 printu(fclose()); print(" lines "); printu(k); print("\\r\\n"); }
'''
# the same T1 with the C's own "overlay n" (T3), and main() itself in a part, more than one deep, all in Craig's way (T4):
# made on the card by CC and ASM
T3 = re.sub(r'(?m)^(?=u16 sq)', 'overlay 1 ', re.sub(r'(?m)^(?=u16 (a|b)\()', 'overlay 2 ', re.sub(r'(?m)^(?=u16 c3)', 'overlay 3 ', T1)))
T4 = '''int t[2]; u8 b[12];
overlay 4 int down(int x) { print("down "); return x - 100; }
overlay 5 void show(int x) { printi(x); print(" shown"); }
overlay 9 void main() {
  u16 i;
  for (i = 0; i < 3; i++) { t[1] = down(i * 50); show(t[1]); print(", "); }
  b[0] = 'o'; b[1] = 'k'; print(b); print("\\r\\n");
}
'''
W4 = 'down -100 shown, down -50 shown, down 0 shown, ok\n'
# /SRC/TOOLBOX.C, its keys ([when this shows, type]) and what it must show
TKEYS = [('Q quit: ', 'b'), ('Number: ', '-2\r'), ('Q quit: ', 'F'), ('Number: ', '360\r'), ('Q quit: ', 'c'), ('Number: ', '-40\r'), ('Q quit: ', 'M'),
         ('Number: ', '26\r'), ('Q quit: ', 'f'), ('Number: ', '65521\r'), ('Q quit: ', 'x'), ('Q quit: ', 'Q')]
TWANT = ['hex FFFE  binary 1111111111111110', '360 = 2 x 2 x 2 x 3 x 3 x 5', '-40 C = -40 F', '26 miles = 41 km', '65521 = 65521']
IN = b''.join(b'line %d of it, to read while parts come and go\n' % i for i in range(14))      # (2 sectors)
PROGS = {'T1': (T1, P1_, {1: 4096, 3: 1700}), 'T2': (T2, {'up': 1, 'count': 2}, {})}


def made(cf, n):
    """MINE.ASM made by the card's ASM; T3.C and T4.C by its CC and ASM (the web Elf2K: fast): the same bytes as on the
    Mac, and they run."""
    import verify_search as VS
    asm = {'MINE': ovsplit(T1, 'MINE', P1_), 'T3': tsn.compile_text(T3, False, 'T3'), 'T4': tsn.compile_text(T4, False, 'T4')}
    def put(m):
        def w(path, x):
            f = os.path.join(m, path); os.makedirs(os.path.dirname(f), exist_ok=True); open(f, 'wb').write(x)
        for p in ('ASM', 'CC'): w('BIN/%s.PRG' % p, build.prg(p.lower()))
        w('LIB/CC1.OVL', build.cc_ovl()); w('LIB/CC.LIB', open(os.path.join(HERE, 'cc.lib'), 'rb').read()); w('LIB/OVL.LIB', build.ovl_lib())
        w('MINE.ASM', asm['MINE'].encode()); w('T3.C', T3.encode()); w('T4.C', T4.encode())
    img, _ = P2.mac(V.image(cf, n), put)
    res, img = VS.webrun(img, ['ASM MINE', 'MINE', 'CC T3', 'ASM T3', 'T3', 'CC T4', 'ASM T4', 'T4'], True)
    got = {}
    def rd(m):
        for f in os.listdir(m):
            if f[:2] in ('MI', 'T3', 'T4'): got[f] = open(os.path.join(m, f), 'rb').read()
    P2.mac(img, rd)
    e = ['stuck at %s' % res['_stuck']] if res.get('_stuck') else []
    for p, w in (('MINE', W1), ('T3', W1), ('T4', W4)):
        w = [x.rstrip() for x in w.split('\n') if x]
        if [x.rstrip() for x in res.get(p) or [] if x] != w: e.append('%s: %r\n        want %r' % (p, res.get(p), w))
        if p != 'MINE' and got.get(p + '.ASM', b'').decode('latin-1') != asm[p]: e.append("%s.ASM is not tsn's" % p)
        e += ['%s part %d differs' % (p, k) for k, x in asmparts.assemble(asm[p])[0].items() if got.get(p + ('%d.OVL' % k if k else '.PRG')) != x]
    return e


def toolbox(cf, n):
    """/SRC/TOOLBOX.C made by the card's CC and ASM, and used (the web Elf2K)."""
    import verify_ide as I
    def put(m):
        for d in ('BIN', 'LIB', 'T'): os.makedirs(os.path.join(m, d), exist_ok=True)
        for p in ('ASM', 'CC', 'CD'): open(os.path.join(m, 'BIN', p + '.PRG'), 'wb').write(build.prg(p.lower()))
        for f, x in (('CC1.OVL', build.cc_ovl()), ('CC.LIB', open(os.path.join(HERE, 'cc.lib'), 'rb').read()), ('OVL.LIB', build.ovl_lib())): open(os.path.join(m, 'LIB', f), 'wb').write(x)
        open(os.path.join(m, 'T', 'TOOLBOX.C'), 'wb').write(open(os.path.join(HERE, 'src', 'TOOLBOX.C'), 'rb').read())
    img, _ = P2.mac(V.image(cf, n), put)
    t, stuck, _ = I.steps(img, [('LTOS> ', 'CD T\r'), ('/T> ', 'CC TOOLBOX\r'), ('/T> ', 'ASM TOOLBOX\r'), ('/T> ', 'TOOLBOX\r')] + TKEYS + [('/T> ', '')], keep=False)
    e = ['stuck at %r' % stuck] if stuck else []
    print('    ' + ' / '.join(re.findall(r'Saved TOOLBOX\d?\.\w+: [^,\r]*|The main part: [^,\r]*', t)))
    i = 0
    for w in TWANT:
        j = t.find(w, i)
        if j < 0: e.append('%r not shown: %r' % (w, t[-900:])); break
        i = j
    return e


def main():
    v = '-v' in sys.argv
    ok = True
    def report(label, e):
        nonlocal ok
        print('%s: %s' % (label, 'OK' if not e else 'FAIL')); [print('    ' + x) for x in e[:15]]; ok &= not e
    files, syms, asm = {}, {}, {}
    for p, (c, parts, fill) in PROGS.items():
        asm[p] = ovsplit(c, p, parts, fill)
        d, syms[p] = asmparts.assemble(asm[p])
        for k, x in d.items(): files[p + ('%d.OVL' % k if k else '.PRG')] = x
    e = []
    if len(files['T11.OVL']) != 4096 or b'<two>' in files['T1.PRG'] or b'<two>' not in files['T12.OVL']: e.append('the parts: %r' % dict((f, len(x)) for f, x in files.items()))
    lib = syms['T1']['_OVLIB'] + 6 - syms['T1']['_OVCALL']
    report('OVL.LIB: %d bytes of code, %d of text, %d names' % (lib, len(build.ovl_lib()), len(re.findall(r'(?m)^_\w+:', build.ovl_lib().decode()))), e)
    prev = asmparts.assemble(ovsplit(T1 + '// one more line\n', 'T1', P1_))[0]

    kimg, _ = build.kernel()
    mem, _, _ = build.build(kimg)
    n = 32768
    cf, e2k, st = P1.installed(mem, n)
    report('made on the card: MINE (ASM), T3 and T4 ("overlay n" in the C, main() in a part too: CC, ASM): the bytes made on the Mac, and they run', made(cf, n))
    report('/SRC/TOOLBOX.C: made on the card, and each of its tools used', toolbox(cf, n))
    t1 = dict((f, x) for f, x in files.items() if f.startswith('T1'))
    def put(m):
        def w(path, x):
            f = os.path.join(m, path); os.makedirs(os.path.dirname(f), exist_ok=True); open(f, 'wb').write(x)
        for p in ('CD',): w('BIN/%s.PRG' % p, build.prg(p.lower()))
        for k in range(12): w('SRC/JUNK%02d.TXT' % k, b'x' * 700)                                    # (the parts' clusters apart)
        for f, x in files.items(): w('SRC/' + f, x)
        w('SRC/IN.TXT', IN)
        for f, x in t1.items(): w(('LIB/' if f.endswith('OVL') else 'IN1/') + f.replace('T1', 'L1', 1), x)   # (/LIB)
        for f, x in t1.items(): w('BIN/' + f.replace('T1', 'B1', 1), x)                              # (/BIN, a folder in it, the root)
        for f, x in t1.items(): w('BIN/GAMES/' + f.replace('T1', 'G1', 1), x)
        for f, x in t1.items(): w(f.replace('T1', 'R1', 1), x)
        for d in ('M1', 'M2', 'M3', 'M4'): w(d + '/T1.PRG', files['T1.PRG']); w(d + '/T12.OVL', files['T12.OVL'])
        w('M2/T11.OVL', prev[1]); w('M3/T11.OVL', files['T11.OVL'] + b'x'); w('M4/T11.OVL', b'')
        for q in ('L1', 'B1', 'G1', 'R1'):                                                          # (their own names in the .PRG)
            for r, _, fs in os.walk(m):
                for f in fs:
                    if f == q + '.PRG':
                        x = open(os.path.join(r, f), 'rb').read(); assert x.count(b'T11     OVL') == 1
                        open(os.path.join(r, f), 'wb').write(x.replace(b'T11     OVL', q.encode() + b'1     OVL'))
    img, _ = P2.mac(V.image(cf, n), put)
    P1.load_image(cf, img)
    runs = [('T1', W1), ('T2', '11' + '.' * 14 + '1 lines 14\n'), ('/IN1/L1', W1), ('B1', W1), ('G1', W1), ('R1', W1), ('/IN1/../R1', W1)]
    bad = lambda f: '\n%s is missing, or not from this build of the program.\n' % f
    errs = [('/M%d/T1' % k, '<two>' + bad('T11.OVL')) for k in (1, 2, 3, 4)]
    cmds = [c for c, _ in runs + errs]
    later = [('LTOS> ', b'CD SRC\r')] + [('/SRC> ', x.encode() + b'\r') for x in cmds + ['MON']]
    b = V.Elf2K(cf, keys=b'', later=later)
    b.rtc = P3.clock()
    stat, at = [], []
    f0 = b.u.feed
    def feed():
        k = len(b.u.later)
        f0()
        if len(b.u.later) < k: stat.append(b.c.M[0x033F]); at.append(time.time())
    b.u.feed = feed
    s = b.boot_rom(3_000_000_000_000)
    t = re.sub(r'\x1b\[[0-9;?]*[A-Za-z]', '', b.text().replace('\r', ''))
    if v: print(t[-7000:]); print(' '.join('%.1f' % (y - x) for x, y in zip(at, at[1:])))
    out = re.split(r'(?m)^LTOS /SRC> ', t)[1:]
    res = [(out[k].partition('\n')[2] if k < len(out) else None, stat[k + 2] if k + 2 < len(stat) else None) for k in range(len(cmds))]
    got = {}
    def rd(m):
        for f in os.listdir(os.path.join(m, 'SRC')): got[f] = open(os.path.join(m, 'SRC', f), 'rb').read()
    P2.mac(V.image(cf, n), rd)
    def chk(ks, extra=()):
        e = [] if s == 'stop' else ['the end: %s' % s]
        for k in ks:
            c, w = (runs + errs)[k]
            if w is not None and res[k][0] != w: e.append('%s: %r\n        want %r' % (c, res[k][0], w))
            if res[k][1] != (k >= len(runs)): e.append('%s: $? %r' % (c, res[k][1]))
        return e + list(extra)
    report('T1: three parts, one of 4,096 bytes; calls between them, back to the right one, their own texts, the values', chk([0]))
    report('T2: a file read and one written while parts change for every byte', chk([1], [] if got.get('OUT.TXT') == IN.upper() else ['OUT.TXT: %r' % (got.get('OUT.TXT') or b'')[:80]]))
    report('the parts found in /LIB, /BIN, /BIN/GAMES, the root (typed alone), and by the path typed', chk(range(2, 7)))
    report('a part missing, of another build, too big, empty: said by name, $? 1, back at the prompt', chk(range(len(runs), len(runs + errs))))
    rc, _ = P2.fsck_free(V.image(cf, n))
    report('fsck_msdos: the card clean', ['fsck_msdos: %d' % rc] if rc else [])
    print('\nOVL: %s' % ('ALL PASS' if ok else 'FAIL'))
    return ok


if __name__ == '__main__':
    sys.exit(0 if main() else 1)
