# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""DIFF in the simulator: each run with > X.OUT, the file read back and held to
  - this file's model of DIFF's method (the same window, the same search), byte for byte;
  - the Mac's own diff, where the change is simple enough that both must say the same;
  - patching: the output applied to the first file gives the second (every text run);
  - -b: rows, .. marks, the count and the length line; $? (0 the same, 1 different) through a script.

    python3 LTOS/verify_diff.py [-v] [N]     # N random pairs as well (default 6)
"""
import os, sys, random, subprocess, tempfile
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import verify_phase0 as V
import verify_phase1 as P1
import verify_phase2 as P2
import verify_phase3 as P3
import build

MAXL = 100


def lines_of(d):
    """As DIFF reads a file: CR dropped, 255 characters a line kept, a last line with no LF counts."""
    ls = d.replace(b'\r', b'').split(b'\n')
    if ls[-1] == b'': ls.pop()
    return [l[:255] for l in ls]


class F:
    def __init__(s, d, hsz):
        s.L, s.pos, s.nw, s.weof, s.used, s.hsz = lines_of(d), 0, 0, False, 0, hsz

    def get(s, i):
        while True:
            if i < s.nw: return 0
            if s.weof: return 1 if i == s.nw else 2
            if s.nw == MAXL or s.hsz - s.used < 256: return 2
            if s.pos + s.nw < len(s.L):
                s.used += len(s.L[s.pos + s.nw]); s.nw += 1
            else: s.weof = True

    def maxi(s): return s.nw if s.weof else s.nw - 1

    def line(s, i): return s.L[s.pos + i]

    def eat(s, n):
        s.used -= sum(len(s.L[s.pos + k]) for k in range(n)); s.pos += n; s.nw -= n


def model(a, b, hsz):
    A, B = F(a, hsz), F(b, hsz)
    out = []

    def match(x, y):
        ea, eb = x == A.nw, y == B.nw
        if ea or eb: return ea and eb
        return A.line(x) == B.line(y)

    def rng(lno, n):
        if n == 0: return b'%d' % lno
        return b'%d' % (lno + 1) if n == 1 else b'%d,%d' % (lno + 1, lno + n)

    def emit(ea, eb):
        out.append(rng(A.pos, ea) + (b'c' if ea and eb else b'd' if ea else b'a') + rng(B.pos, eb))
        out.extend(b'< ' + A.line(k) for k in range(ea))
        if ea and eb: out.append(b'---')
        out.extend(b'> ' + B.line(k) for k in range(eb))

    while True:
        ga, gb = A.get(0), B.get(0)
        if ga == 1 and gb == 1: break
        if match(0, 0): A.eat(1); B.eat(1); continue
        k = 1
        while True:
            A.get(k); B.get(k)
            am, bm = A.maxi(), B.maxi()
            if k > am + bm: ea, eb = A.nw, B.nw; break
            hit = None
            for x in range(min(k, am), -1, -1):
                y = k - x
                if y > bm: break
                if match(x, y): hit = (x, y); break
            if hit: ea, eb = hit; break
            k += 1
        emit(ea, eb); A.eat(ea); B.eat(eb)
    return b''.join(l + b'\n' for l in out)


def patch(a, d):
    """Unix normal diff output d applied to the lines of a -> the lines of the result."""
    al, res, i = lines_of(a), [], 0
    ls = d.split(b'\n')[:-1] if d else []
    k = 0
    while k < len(ls):
        h = ls[k].decode('latin1'); k += 1
        op = 'c' if 'c' in h else 'd' if 'd' in h else 'a'
        l1, l2 = h.split(op)
        s1 = [int(x) for x in l1.split(',')]
        first = s1[0]
        last = s1[-1]
        start = first if op == 'a' else first - 1          # lines of a before the change
        res += al[i:start]; i = start
        if op in 'cd': i = last
        while k < len(ls) and ls[k][:2] in (b'< ', b'--', b'> '):
            if ls[k][:2] == b'> ': res.append(ls[k][2:])
            if ls[k] == b'---' or ls[k][:2] in (b'< ', b'> '): k += 1
            else: break
    return res + al[i:]


def bmodel(a, b, na, nb):
    out, n, diffs = [], min(len(a), len(b)), 0
    txt = lambda r: ''.join(chr(c) if 32 <= c < 127 else '.' for c in r)
    for o in range(0, n, 16):
        ra, rb = a[o:min(o + 16, n)], b[o:min(o + 16, n)]
        d = sum(1 for x, y in zip(ra, rb) if x != y)
        if not d: continue
        diffs += d
        out.append('%06X < ' % o + ''.join('%02X ' % c for c in ra) + '   ' * (16 - len(ra)) + ' ' + txt(ra))
        out.append('       > ' + ''.join(('.. ' if x == y else '%02X ' % y) for x, y in zip(ra, rb))
                   + '   ' * (16 - len(rb)) + ' ' + txt(rb))
    longer = None if len(a) == len(b) else (nb, len(b) - len(a)) if len(b) > len(a) else (na, len(a) - len(b))
    if diffs:
        s = '%d byte%s' % (diffs, ' differs' if diffs == 1 else 's differ')
        if longer: s += ', and %s is %d byte%s longer' % (longer[0], longer[1], '' if longer[1] == 1 else 's')
        out.append(s + '.')
    elif longer:
        out.append('The same as far as %s goes; %s is %d byte%s longer.' % (nb if longer[0] == na else na, longer[0],
                   longer[1], '' if longer[1] == 1 else 's'))
    return ''.join(l + '\n' for l in out).encode()


def mac_diff(a, b):
    with tempfile.TemporaryDirectory() as t:
        pa, pb = os.path.join(t, 'a'), os.path.join(t, 'b')
        open(pa, 'wb').write(b''.join(l + b'\n' for l in lines_of(a)))
        open(pb, 'wb').write(b''.join(l + b'\n' for l in lines_of(b)))
        return subprocess.run(['diff', pa, pb], capture_output=True).stdout


def rand_pair(rng, n=None):
    words = [b'alpha', b'beta', b'gamma', b'delta', b'', b'the end', b'In the beginning', b'x', b'42', b'  indent']
    a = [rng.choice(words) + b' %d' % rng.randrange(30) for _ in range(n or rng.randint(0, 50))]
    b = list(a)
    for _ in range(rng.randint(0, 6)):
        r, p = rng.random(), rng.randint(0, len(b))
        if r < 0.35: b[p:p] = [b'new %d' % rng.randrange(1000) for _ in range(rng.randint(1, 4))]
        elif r < 0.7: del b[p:p + rng.randint(1, 3)]
        else: b[p:p + 1] = [b'changed %d' % rng.randrange(1000)]
    j = lambda ls: b'\r\n'.join(ls) + (b'\r\n' if ls and rng.random() < 0.85 else b'')
    return j(a), j(b)


def main():
    ok = True
    n = int(sys.argv[-1]) if sys.argv[-1].isdigit() else 6
    kimg, ksyms = build.kernel()
    mem, syms = build.assemble('diff')
    hsz = syms['HSZ']
    mem, syms, boot = build.build(kimg)
    rng = random.Random(1802)
    base = [b'line %d of the first file' % i for i in range(1, 41)]
    J = lambda ls: b''.join(l + b'\n' for l in ls)
    pairs = {                                                # name: (first, second, the Mac's diff must agree)
        'SAME': (J(base), J(base), True),
        'CHG1': (J(base), J(base[:9] + [b'line 10 CHANGED'] + base[10:]), True),
        'ADD': (J(base), J(base[:5] + [b'added one', b'added two'] + base[5:]), True),
        'DEL': (J(base), J(base[:20] + base[23:]), True),
        'ADDEND': (J(base), J(base + [b'after the end']), True),
        'DELFIRST': (J(base), J(base[1:]), True),
        'EMPTYA': (b'', J(base[:3]), True),
        'EMPTYB': (J(base[:3]), b'', True),
        'MIXED': (J(base), J([b'new first'] + base[:12] + base[14:30] + [b'x', b'y'] + base[31:]), True),
        'NOLF': (b'one\r\ntwo\r\nthree', b'one\r\ntwo\r\nTHREE\r\n', False),
        'LONG': (b'a' * 300 + b'\n' + b'b\n', b'a' * 255 + b'Z' + b'\nb\n', False),
        # a change bigger than the window: all of both windows, then on
        'BIGCHG': (J([b'old %d' % i for i in range(150)] + base), J([b'new %d' % i for i in range(130)] + base), False),
        # 2,000 lines, three changes far apart: read a sector at a time, side by side
        'BIG': (J([b'%05d some text on the line' % i for i in range(2000)]),
                J([b'%05d some text on the line' % i if i not in (5, 1000, 1990) else b'%05d EDITED' % i for i in range(2000)]
                  + [b'tail']), True),
    }
    for i in range(n):
        a, b = rand_pair(rng)
        pairs['R%d' % i] = (a, b, False)
    bins = {
        'B1': (bytes(range(256)) * 3, bytes(range(256)) * 3),
        'B2': (bytes(range(256)) * 3, bytes(x if i not in (17, 300, 301, 700) else x ^ 0xFF
                                             for i, x in enumerate(bytes(range(256)) * 3))),
        'B3': (b'Hello world.ABCD' * 2, b'Hallo world.ABCD' * 2 + b'more'),
        'B4': (b'short', b'short and longer'),
        'B5': (b'abcdefghijklmnopqrstu', b'abcXefghijklmnopqrs'),
    }
    files, runs = {}, []
    for k, (a, b, _) in pairs.items():
        files[k + '.A'], files[k + '.B'] = a, b
        runs.append(('DIFF %s.A %s.B' % (k, k), model(a, b, hsz)))
    for k, (a, b) in bins.items():
        files[k + '.A'], files[k + '.B'] = a, b
        runs.append(('DIFF -b %s.A %s.B' % (k, k), bmodel(a, b, k + '.A', k + '.B')))
    e = []
    for k, (a, b, mac) in pairs.items():                    # the model itself: against the Mac, and patching
        m = model(a, b, hsz)
        if mac and m != mac_diff(a, b): e.append('%s: the model %r, the Mac %r' % (k, m[:200], mac_diff(a, b)[:200]))
        if k not in ('LONG',) and patch(a, m) != lines_of(b): e.append('%s: the patch does not give the second file' % k)
    print('The model: the Mac\'s diff where it must agree, and every output patches the first file into the second: %s'
          % ('OK' if not e else 'FAIL')); [print('    ' + x) for x in e[:8]]
    ok &= not e
    cf, e2k, st = P1.installed_full(mem, 16384)
    script = b''.join(b'DIFF %s > NUL\necho st $?\n' % c for c in (b'SAME.A SAME.B', b'CHG1.A CHG1.B', b'-b B1.A B1.B',
                                                                    b'-b B4.A B4.B'))
    def put(m):
        for k, d in files.items(): open(os.path.join(m, k), 'wb').write(d)
        open(os.path.join(m, 'ST.SH'), 'wb').write(script)
    img, _ = P2.mac(V.image(cf, 16384), put)
    P1.load_image(cf, img)
    keys = ''.join('%s > O%d.OUT\r' % (c, i) for i, (c, _) in enumerate(runs))
    b, st, t = P3.session(cf, keys.encode() + b'MON\r', rtc=P3.clock(), cap=20_000_000_000)
    _, got = P2.mac(V.image(cf, 16384), lambda m: {f[:-4]: open(os.path.join(m, f), 'rb').read()
                                                   for f in os.listdir(m) if f.endswith('.OUT')})
    bad = 0
    for i, (c, want) in enumerate(runs):
        g = got.get('O%d' % i)
        if g != want:
            bad += 1
            if bad <= 6: print('  %s: got %r\n      want %r' % (c, g[:400] if g else g, want[:400]))
    print('DIFF: %d runs (%d text, %d -b) - %s' % (len(runs), len(pairs), len(bins), 'OK' if not bad else '%d FAIL' % bad))
    ok &= not bad
    # the usage line, a missing file, and a page at the screen
    b, st, t = P3.session(cf, b'DIFF\r', rtc=P3.clock(), later=[
        ('LTOS> ', b'DIFF -x A B\r'), ('LTOS> ', b'DIFF SAME.A\r'), ('LTOS> ', b'DIFF SAME.A NOSUCH.TXT\r'),
        ('LTOS> ', b'DIFF BIGCHG.A BIGCHG.B\r'), ('--', b'q'), ('LTOS> ', b'ST\r'), ('LTOS> ', b'MON\r')])
    if '-v' in sys.argv: print(t[-3000:])
    e = []
    for c in ('DIFF\r', 'DIFF -x A B\r', 'DIFF SAME.A\r'):
        if 'DIFF [-b] name1 name2' not in P2.session_out(t, c): e.append('%r: %r' % (c, P2.session_out(t, c)))
    if 'DIFF SAME.A NOSUCH.TXT' not in t or 'no file' not in P2.session_out(t, 'DIFF SAME.A NOSUCH.TXT\r'):
        e.append('a missing file: %r' % P2.session_out(t, 'DIFF SAME.A NOSUCH.TXT\r'))
    if '-- space: more, Enter: a line, Q: stop --' not in t: e.append('no page pause on the screen')
    import re
    st = re.findall(r'st (\d)', t)
    if st != ['0', '1', '0', '1']: e.append('$? from a script: %r' % st)
    print('The usage line, a missing file, a screen at a time (Q stops), $? (0 1 0 1): %s' % ('OK' if not e else 'FAIL'))
    [print('    ' + x) for x in e]
    ok &= not e
    print('\nDIFF: %s' % ('ALL PASS' if ok else 'FAIL'))
    return ok


if __name__ == '__main__':
    sys.exit(0 if main() else 1)
