# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""LTCALC on the simulated Elf2K, read the way a terminal shows it. A model of the sheet here (whole numbers of
hundredths, in Python) says what every cell must show: hand-picked sums, random sheets of formulas, loops; then the
keys, saving and opening (the file read on the Mac, files made by hand), and how little is sent when one cell changes.

    python3 LTOS/verify_ltcalc.py [-v]
"""
import os, random, re, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import verify_phase0 as V
import verify_phase1 as P1
import verify_phase2 as P2
import build
LIM = 2 ** 31
UP, DOWN, RIGHT, LEFT, ESC = b'\x1b[A', b'\x1b[B', b'\x1b[C', b'\x1b[D', b'\x1b'
LEAVE = b'\x11'       # ^Q (2026-12-30: Esc only drops an entry or a question)
BAR = '^S save'


def colname(c): return (chr(64 + c // 26) if c > 25 else '') + chr(65 + c % 26)
def colno(n):
    v = 0
    for ch in re.match(r'[A-Z]+', n).group(): v = v * 26 + ord(ch) - 64
    return v - 1
def rowno(n): return int(re.search(r'\d+', n).group())


class Screen:
    """A VT100, as much of it as LTCALC uses."""
    def __init__(s, data=b''):
        s.c = [[' '] * 80 for _ in range(24)]; s.rev = [[False] * 80 for _ in range(24)]; s.r = s.k = 0; s.inv = False
        s.feed(data)

    def feed(s, d):
        i = 0
        while i < len(d):
            b = d[i]
            if b == 0x1b:
                m = re.compile(rb'\x1b\[([0-9;]*)([A-Za-z])').match(d, i)
                if not m: i += 1; continue
                i = m.end(); a, f = m.group(1).decode(), m.group(2)
                if f == b'H':
                    p = (a.split(';') + ['1', '1'])[:2]; s.r = int(p[0] or 1) - 1; s.k = int(p[1] or 1) - 1
                elif f == b'J':
                    s.c = [[' '] * 80 for _ in range(24)]; s.rev = [[False] * 80 for _ in range(24)]
                elif f == b'K':
                    for x in range(s.k, 80): s.c[s.r][x] = ' '; s.rev[s.r][x] = False
                elif f == b'm': s.inv = a == '7'
                continue
            i += 1
            if b == 8: s.k = max(0, s.k - 1)
            elif b == 13: s.k = 0
            elif b == 10: s.r = min(23, s.r + 1)
            elif s.r < 24 and s.k < 80:
                s.c[s.r][s.k] = chr(b); s.rev[s.r][s.k] = s.inv; s.k += 1

    def row(s, n): return ''.join(s.c[n - 1]).rstrip()
    def label(s, y):
        """The sheet's row number shown on screen row y (0-based), or None."""
        t = ''.join(s.c[y][:3]).strip()
        return int(t) if t.isdigit() else None
    def srow(s, r):
        """The screen row (0-based) showing sheet row r (1-based) - the view scrolls - or None."""
        return next((y for y in range(3, 23) if s.label(y) == r), None)
    def left(s):
        """The first column on the screen (0-based), by the headings."""
        return colno(s.row(3).split()[0])
    def cell(s, name):
        """A cell's 8 characters, given back as the 9 they used to be (2026-11-24: the 9th is now always a gap):
        a number, ERR or ######## with a space before it, text with one after. A 9th that is not blank: GAPS."""
        c, y = colno(name) - s.left(), s.srow(rowno(name))
        if y is None or not 0 <= c < 8: return None
        t = ''.join(s.c[y][4 + 9 * c:12 + 9 * c])
        if s.c[y][12 + 9 * c] != ' ': GAPS.append('%s: %r' % (name, ''.join(s.c[y][4 + 9 * c:13 + 9 * c])))
        return ' ' + t if re.fullmatch(r'[ 0-9.#-]*|\s*ERR', t) else t + ' '
    def mark(s):
        return [(colname(c + s.left()) + str(s.label(y))) for y in range(3, 23) for c in range(8) if s.rev[y][4 + 9 * c]]


def show(v):
    """A value's text as the program makes it."""
    a = abs(v); return '%s%d.%02d' % ('-' if v < 0 else '', a // 100, a % 100)


GAPS = []          # cells whose 9th character (the gap between columns) was not blank


def cellshow(v):
    if v is None: return ' ' * 9
    if v == 'ERR': return '      ERR'
    t = show(v)
    return t.rjust(9) if len(t) <= 8 else ' ' + '#' * 8


class Err(Exception): pass


class Sheet:
    """The model: {name: text} -> {name: value in hundredths, 'ERR', None, or text}."""
    def __init__(s, cells): s.cells = cells; s.val = {}; s.busy = set()

    def literal(s, t):
        m = re.fullmatch(r'([-+]?)(\d*)(?:\.(\d*))?', t)
        if not m or not (m.group(2) or m.group(3)): return None
        return (m.group(1) == '-', m.group(2) or '0', (m.group(3) or ''))

    def num(s, whole, frac):
        v = int(whole) * 100 + int((frac + '00')[:2])
        if len(frac) > 2 and frac[2] >= '5': v += 1
        if v >= LIM: raise Err()
        return v

    def get(s, n):
        if n in s.val:
            if s.val[n] == 'ERR': raise Err()
            return s.val[n]
        if n in s.busy: raise Err()
        t = s.cells.get(n)
        if t is None: return None
        s.busy.add(n)
        try:
            if t.startswith('='):
                s.p, s.t = 0, t[1:].upper()
                saved = (s.p, s.t)
                v = s.expr()
                s.ws()
                if s.p != len(s.t): raise Err()
            else:
                l = s.literal(t)
                if l is None: s.val[n] = t; s.busy.discard(n); return t
                v = s.num(l[1], l[2]); v = -v if l[0] else v
        except Err:
            s.val[n] = 'ERR'; s.busy.discard(n); raise
        s.val[n] = v; s.busy.discard(n)
        return v

    def ws(s):
        while s.p < len(s.t) and s.t[s.p] == ' ': s.p += 1
    def peek(s):
        s.ws(); return s.t[s.p] if s.p < len(s.t) else ''

    def cv(s, n):
        p, t = s.p, s.t
        v = s.get(n)
        s.p, s.t = p, t
        return v if isinstance(v, int) else (0 if True else None)

    def expr(s):
        v = s.term()
        while s.peek() in ('+', '-'):
            o = s.peek(); s.p += 1; w = s.term(); v = v + w if o == '+' else v - w
            if abs(v) >= LIM: raise Err()
        return v

    def term(s):
        v = s.unary()
        while s.peek() in ('*', '/'):
            o = s.peek(); s.p += 1; w = s.unary()
            if o == '*': q = (abs(v * w) + 50) // 100
            else:
                if w == 0: raise Err()
                q = (2 * abs(v) * 100 + abs(w)) // (2 * abs(w))
            if q >= LIM: raise Err()
            v = -q if (v < 0) != (w < 0) else q
        return v

    def unary(s):
        c = s.peek()
        if c == '-': s.p += 1; return -s.unary()
        if c == '+': s.p += 1; return s.unary()
        if c == '(':
            s.p += 1; v = s.expr()
            if s.peek() != ')': raise Err()
            s.p += 1; return v
        m = re.compile(r'(\d*)(?:\.(\d*))?').match(s.t, s.p)
        if c and (c.isdigit() or c == '.'):
            s.p = m.end(); return s.num(m.group(1) or '0', m.group(2) or '')
        m = re.compile(r'[A-Z]{1,2}\d{1,3}').match(s.t, s.p)
        if m and s.valid(m.group()):
            s.p = m.end(); return s.cv(m.group())
        m = re.compile(r'(SUM|AVG|MIN|MAX|COUNT)\(').match(s.t, s.p)
        if not m: raise Err()
        s.p = m.end(); f = m.group(1); vals = []
        while True:
            a = s.ref(); b = a
            if s.peek() == ':': s.p += 1; b = s.ref()
            for r in range(min(a[1], b[1]), max(a[1], b[1]) + 1):
                for k in range(min(a[0], b[0]), max(a[0], b[0]) + 1):
                    p, t = s.p, s.t
                    v = s.get('%s%d' % (colname(k), r))
                    s.p, s.t = p, t
                    if isinstance(v, int):
                        vals.append(v)
                        if abs(sum(vals)) >= LIM: raise Err()
            if s.peek() != ',': break
            s.p += 1
        if s.peek() != ')': raise Err()
        s.p += 1
        if f == 'SUM': return sum(vals)
        if f == 'COUNT': return len(vals) * 100
        if f == 'MIN': return min(vals) if vals else 0
        if f == 'MAX': return max(vals) if vals else 0
        if not vals: raise Err()
        t = sum(vals); q = (2 * abs(t) + len(vals)) // (2 * len(vals))
        return -q if t < 0 else q

    def valid(s, n): return 1 <= rowno(n) <= 254 and colno(n) <= 255
    def ref(s):
        s.ws(); m = re.compile(r'[A-Z]{1,2}\d{1,3}').match(s.t, s.p)
        if not m or not s.valid(m.group()): raise Err()
        s.p = m.end(); return (colno(m.group()), rowno(m.group()))

    def solve(s):
        for n in s.cells:
            try: s.get(n)
            except Err: pass
        return s.val


def typed(cells):
    """The keys that type a sheet in: the cells in order, going there with the arrows from A1."""
    k, r, c = b'', 0, 0
    for n, t in cells.items():
        c2, r2 = colno(n), rowno(n) - 1
        k += (DOWN * (r2 - r) if r2 > r else UP * (r - r2)) + (RIGHT * (c2 - c) if c2 > c else LEFT * (c - c2))
        k += t.encode() + b'\r'; r, c = r2 + 1, c2
        if r > 253: r = 253
    return k


def chunks(cells):
    """typed(), a cell at a time: each waits until LTCALC is idle (it writes row 1 only then), as fast fingers would."""
    out, r, c = [], 0, 0
    for n, t in (cells.items() if isinstance(cells, dict) else cells):
        c2, r2 = colno(n), rowno(n) - 1
        k = (DOWN * (r2 - r) if r2 > r else UP * (r - r2)) + (RIGHT * (c2 - c) if c2 > c else LEFT * (c - c2)) + t.encode() + b'\r'
        r, c = min(r2 + 1, 253), c2
        out.append((BAR if not out else IDLE, k))
    return out


IDLE = '\x1b[1;1H'


def run(cf, name, steps, cap=2_500_000_000):
    """LTCALC name, then steps: [(text to wait for, keys)], ending at the prompt. -> state, the bytes it sent."""
    later = [('LTOS> ', b'LTCALC %s\r' % name)] + steps + [('LTOS> ', b'MON\r')]
    b = V.Elf2K(cf, keys=b'', later=later)
    b.last = None                                   # memory as the last keys are sent (MON loads over it)
    feed0 = b.u.feed
    def feed():
        feed0()
        if b.last is None and len(b.u.later) == 1: b.last = bytes(b.c.M[0:0x8000])
    b.u.feed = feed
    st = b.boot_rom(cap)
    d = bytes(b.u.out)
    i = d.find(b'LTCALC %s' % name)
    return st, d[i:], b


def quit_(*saved):
    return [(BAR, LEAVE)] if not saved else [('Saved.', LEAVE)]


def main():
    ok = True
    def report(label, e):
        nonlocal ok
        print('%s: %s' % (label, 'OK' if not e else 'FAIL')); [print('    ' + str(x)) for x in e[:12]]; ok &= not e
    only = [a for a in sys.argv[1:] if not a.startswith('-')]
    kimg, _ = build.kernel()
    mem, _, _ = build.build(kimg)
    n = 16384
    cf, e2k, st = P1.installed_full(mem, n)
    base = V.image(cf, n)
    prg = build.prg('ltcalc'); SY = build.assemble('ltcalc')[1]
    def put(m):
        d = os.path.join(m, 'BIN'); os.makedirs(d, exist_ok=True)
        open(os.path.join(d, 'LTCALC.PRG'), 'wb').write(prg)
        os.makedirs(os.path.join(m, 'LIB'), exist_ok=True); open(os.path.join(m, 'LIB', 'LTCALC.OVL'), 'wb').write(build.ltcalc_ovl())
    base, _ = P2.mac(base, put)

    def fresh(files=None):
        img = base
        if files:
            def put(m):
                for k, v in files.items():
                    p = os.path.join(m, k); os.makedirs(os.path.dirname(p), exist_ok=True); open(p, 'wb').write(v)
            img, _ = P2.mac(base, put)
        P1.load_image(cf, img)

    def sheet_session(cells, tag, e, then=()):
        """Type a sheet in and compare every cell with the model."""
        fresh()
        st, d, b = run(cf, b'', chunks(list(cells.items()) + list(then)) + [(IDLE, UP * 32 + b'\x13'), ('Save as: ', b'T\r'), ('Saved.', LEAVE)])   # (up to row 1: Enter past row 20 scrolls the view)
        if st != 'stop': e.append('%s: %s %r' % (tag, st, d[-200:])); return None
        s = Screen(d[d.find(b'\x1b[2J'):d.rfind(b'\x1b[2J')])
        cells = {**cells, **dict(then)}
        want = Sheet(dict(cells)).solve()
        for r in range(1, 21):
            for c in 'ABCDEFGH':
                nm = '%s%d' % (c, r); v = want.get(nm)
                w = (v[:8] + ' ' * 9)[:9] if isinstance(v, str) and v != 'ERR' else cellshow(v)
                if s.cell(nm) != w: e.append('%s %s %r: shows %r, should be %r' % (tag, nm, cells.get(nm), s.cell(nm), w))
        return s, want, b

    # 1. the look of it
    if not only or '1' in only:
        e = []
        fresh()
        st, d, b = run(cf, b'', [(BAR, b'12.5\r' + b'Rent\r' + UP + UP + RIGHT + b'=A1*2\r'), ('25.00', LEAVE), ('Save the', b'N')])
        s = Screen(d[d.find(b'\x1b[2J'):d.rfind(b'\x1b[2J')])
        if st != 'stop': e.append('%s %r' % (st, d[-300:]))
        if s.row(3).split() != list('ABCDEFGH'): e.append('headings: %r' % s.row(3))
        if [s.row(3 + r)[:3].strip() for r in range(1, 21)] != [str(r) for r in range(1, 21)]: e.append('row numbers')
        for k, w in (('A1', '    12.50'), ('A2', 'Rent     '), ('B1', '    25.00')):
            if s.cell(k) != w: e.append('%s: %r' % (k, s.cell(k)))
        if s.mark() != ['B2']: e.append('the mark: %s' % s.mark())
        if '(no name)*' not in s.row(24): e.append('row 24: %r' % s.row(24))
        if '-v' in sys.argv: print('\n'.join(s.row(r) for r in range(1, 25)))
        report('The screen: headings, row numbers, numbers to the right, text to the left, the mark', e)
    def later_file(path):
        got = {}
        def rd(m):
            p = os.path.join(m, path)
            got['b'] = open(p, 'rb').read() if os.path.exists(p) else None
        P2.mac(V.image(cf, n), rd)
        return got['b']

    # 2. the sums, worked by hand
    if not only or '2' in only:
        e = []
        HAND = [('5', '5.00'), ('-3.5', '-3.50'), ('.25', '0.25'), ('1.005', '1.01'), ('1.004', '1.00'), ('0', '0.00'), ('+7', '7.00'),
                ('=1+2*3', '7.00'), ('=(1+2)*3', '9.00'), ('=10/4', '2.50'), ('=1/3', '0.33'), ('=2/3', '0.67'), ('=-2*3', '-6.00'),
                ('=2*-3', '-6.00'), ('=-2*-3', '6.00'), ('=1.5*1.5', '2.25'), ('=0.05*0.1', '0.01'), ('=0.01*0.01', '0.00'), ('=-0.05*0.1', '-0.01'),
                ('=7-10', '-3.00'), ('=100-0.01', '99.99'), ('=1000/3', '333.33'), ('= 1 + 2 ', '3.00'), ('=2*(3+(4-1))', '12.00'), ('=-(1+2)', '-3.00'),
                ('=99999.99', '99999.99'), ('=999999.99', '########'), ('=-99999.99', '########'), ('=-999999.99', '########'), ('=1000000', '########'),
                ('=100000*100000', 'ERR'), ('=1/0', 'ERR'), ('=21474836.47+0.01', 'ERR'), ('=-21474836.47-0.01', 'ERR'), ('=21474836.48', 'ERR'), ('21474836.48', 'ERR'),
                ('=1+', 'ERR'), ('=(1', 'ERR'), ('=1)', 'ERR'), ('=Z1', '0.00'), ('=IV254+1', '1.00'), ('=A255', 'ERR'), ('=IW1', 'ERR'), ('=J', 'ERR'), ('=AAA1', 'ERR'), ('=A999', 'ERR'), ('=A0', 'ERR'), ('=', 'ERR'), ('=FOO(A1)', 'ERR'), ('=SUM(A1', 'ERR'), ('=1 2', 'ERR'),
                ('=4634.17*4634.17', 'ERR'), ('=4634*4634', 'ERR'), ('=46.34*46.34', '2147.40'), ('=123456.78/1.5', '82304.52'), ('=1000000/3.33', '########')]
        fix = {'=4634*4634': '########'}
        cols = 'ABCDEFGH'
        for part in range(0, len(HAND), 40):
            cells = {}
            for i, (t, w) in enumerate(HAND[part:part + 40]):
                cells['%s%d' % ('CDEF'[i // 20], i % 20 + 1)] = t
            r = sheet_session(cells, 'hand', e)
            if r:
                for i, (t, w) in enumerate(HAND[part:part + 40]):
                    nm = '%s%d' % ('CDEF'[i // 20], i % 20 + 1)
                    w = fix.get(t, w)
                    if r[0].cell(nm).strip() != w: e.append('%s %r: shows %r, by hand %r' % (nm, t, r[0].cell(nm), w))
        report('%d sums worked by hand: rounding, signs, brackets, too big, bad formulas' % len(HAND), e)

    # 3. functions, references, order, loops
    if not only or '3' in only:
        e = []
        cells = {'A1': '10', 'A2': '20.5', 'A3': 'text', 'A5': '-4', 'B1': '=SUM(A1:A5)', 'B2': '=AVG(A1:A5)', 'B3': '=MIN(A1:A5)', 'B4': '=MAX(A1:A5)',
                 'B5': '=COUNT(A1:A5)', 'B6': '=sum(a5:a1)', 'B7': '=SUM(A1,A2,A5)', 'B8': '=SUM(A1:A2,A5:A5)+1', 'B9': '=AVG(H1:H3)', 'B10': '=MIN(H1:H3)',
                 'B11': '=COUNT(H1:H3)', 'B12': '=SUM(A1:B1)', 'B13': '=A3+1', 'B14': '=H9*2', 'C1': '=D1+1', 'D1': '=E1+1', 'E1': '=F1+1', 'F1': '=G1+1', 'G1': '5',
                 'C2': '=D2', 'D2': '=C2', 'E2': '=D2+1', 'C3': '=C3', 'C4': '=SUM(C3:C5)', 'D3': '=SUM(A1:H1)*0', 'E3': '=SUM(D3:D3)', 'F3': '=SUM(A1:A5)/COUNT(A1:A5)',
                 'C6': '1', 'C7': '=C6+1', 'C8': '=C7+1', 'C9': '=C8+C7', 'C10': '=MAX(C6:C9)*MIN(C6:C9)', 'D6': '=COUNT(A1:H5)'}
        r = sheet_session(cells, 'functions', e)
        if r:
            w = {'B1': '26.50', 'B2': '8.83', 'B3': '-4.00', 'B4': '20.50', 'B5': '3.00', 'B9': 'ERR', 'B10': '0.00', 'B11': '0.00', 'C1': '9.00', 'C2': 'ERR', 'D2': 'ERR', 'E2': 'ERR', 'C3': 'ERR', 'C4': 'ERR'}
            for k, v in w.items():
                if r[0].cell(k).strip() != v: e.append('%s: %r, by hand %s' % (k, r[0].cell(k), v))
        r = sheet_session({'A1': '1', 'A2': '=A1+1', 'A3': '=A2+1', 'A4': '=SUM(A1:A3)', 'B1': '=C1', 'C1': '=B1', 'D1': '=C1+1', 'E1': '=A4', 'F1': '=SUM(A3:A4)', 'G1': '=1/A1'}, 'changes', e,
                          [('A1', '2'), ('C1', '5'), ('A2', '10'), ('A1', '0'), ('A3', '=A4'), ('A3', '3')])
        if r and (r[0].cell('D1').strip() != '6.00' or r[0].cell('B1').strip() != '5.00' or r[0].cell('G1').strip() != 'ERR'): e.append('changes: %r' % r[0].cell('D1'))
        report('SUM AVG MIN MAX COUNT, ranges either way, lists; formulas needing later cells; loops show ERR', e)

    # 4. random sheets against the model
    if not only or '4' in only:
        e = []
        rnd = random.Random(1802)
        names = ['%s%d' % (c, r) for r in range(1, 21) for c in 'ABCDEFGH']
        def num():
            return rnd.choice(['%d' % rnd.randint(0, 9999), '%d.%02d' % (rnd.randint(0, 999), rnd.randint(0, 99)), '%d.%d' % (rnd.randint(0, 99), rnd.randint(0, 9)),
                               '0.0%d' % rnd.randint(1, 9), '%d' % rnd.randint(100000, 9999999)])
        def ex(d, used):
            k = rnd.randint(0, 9 if d else 3)
            if k == 0: return num()
            if k <= 3: return rnd.choice(used)
            if k == 4: return '(' + ex(d - 1, used) + ')'
            if k == 5: return '-' + ex(d - 1, used)
            if k == 6:
                a, b = rnd.choice(names), rnd.choice(names)
                return '%s(%s:%s)' % (rnd.choice(['SUM', 'AVG', 'MIN', 'MAX', 'COUNT']), a, b)
            return ex(d - 1, used) + rnd.choice(['+', '-', '*', '/']) + ex(d - 1, used)
        for seed in range(3):
            pick = rnd.sample(names, 44); cells = {}
            for i, nm in enumerate(sorted(pick, key=names.index)):
                t = rnd.random()
                if t < .35: cells[nm] = rnd.choice(['', '-']) + num()
                elif t < .42: cells[nm] = rnd.choice(['Rent', 'Total', 'a', 'Long text here'])
                else:
                    x = '=' + ex(3, pick)
                    cells[nm] = x if len(x) <= 58 else '=1+1'
            forms = [k for k in cells if cells[k].startswith('=')]
            then = [(k, rnd.choice(['', '-']) + num()) for k in rnd.sample(sorted(cells), 8)] + [(k, '=' + ex(2, pick)) for k in rnd.sample(forms, 4)]
            sheet_session(cells, 'random %d' % seed, e, [(k, v if len(v) <= 58 else '7') for k, v in then])
        report('3 random sheets of 44 cells, 12 cells then changed, the screen against the model in all 160 cells', e)

    # 5. the keys
    if not only or '5' in only:
        e = []
        fresh()
        st, d, b = run(cf, b'', [(BAR, b'11\r22'), ('\x1b[K2', ESC), ('A2 ', b'33' + UP), ('A1 11', RIGHT + b'44\t55' + LEFT),
                                 ('B1 44', LEFT + LEFT + UP + b'\x05'), ('> 11', b'\x7f1\x7f7\r'), ('17.00', UP + b'\x08'),
                                 ('A1 ', DOWN * 40), ('A41 ', RIGHT * 12), ('M41 ', UP * 45), ('M1 ', LEFT * 14),
                                 ('A1 ', b'\t' + b'x' * 70 + b'\r'), ('xxxxxxxxx', UP), ('B1 xxx', b'\x1b[3~'), (IDLE, b'\x1b[5~\x1b[H\x1bx\x18' + LEAVE), ('Save the', ESC),
                                 ('A1 ', LEAVE), ('Save the', b'N')])
        if b'B1 ' + b'x' * 60 + b'\x1b' not in d: e.append('not 60 characters')
        if st != 'stop': e.append('%s %r' % (st, d[-200:]))
        # the screen just before the last Esc
        s = Screen(d[d.find(b'\x1b[2J'):d.rfind(b'\x1b[2J')])
        for k, w in (('A1', '         '), ('A2', '    33.00'), ('B1', '         '), ('C1', '    55.00')):
            if s.cell(k) != w: e.append('%s: %r' % (k, s.cell(k)))
        if s.mark() != ['A1']: e.append('the mark (PgUp, Home): %s' % s.mark())
        if d.rfind(b'\x1b[2J') < 0: e.append('did not leave')
        report('Enter, Tab, arrows take an entry; Esc drops it; ^E edits; Backspace and Delete empty; the edges stop; 60 characters at most', e)

    # 6. saving and opening
    if not only or '6' in only:
        e = []
        fresh()
        st, d, b = run(cf, b'BUDGET', [(BAR, b'Rent\r12.5\r=A2*2\r' + RIGHT + b'x\r' + b'\x13'), ('Saved.', LEAVE)])
        f = later_file('BUDGET.CLC')
        if f != b'A1 Rent\nB4 x\nA2 12.5\nA3 =A2*2\n'.replace(b'B4 x\nA2 12.5\nA3 =A2*2\n', b'A2 12.5\nA3 =A2*2\nB4 x\n'): e.append('the file: %r' % f)
        if 'BUDGET.CLC*' in Screen(d[:d.rfind(b'\x1b[2J')]).row(24): e.append('the star after saving')
        st, d, b = run(cf, b'BUDGET.CLC', [(BAR, DOWN * 1 + b'20\r'), ('40.00', b'\x13'), ('Saved.', LEAVE)])
        s = Screen(d[d.find(b'\x1b[2J'):d.rfind(b'\x1b[2J')])
        if s.cell('A3') != '    40.00' or s.cell('A1') != 'Rent     ' or s.cell('B4') != 'x        ': e.append('opened: %r %r' % (s.cell('A3'), s.cell('A1')))
        f = later_file('BUDGET.CLC')
        if f != b'A1 Rent\nA2 20\nA3 =A2*2\nB4 x\n': e.append('saved again: %r' % f)
        report('A name gets .CLC; the file is plain lines in cell order; opened, changed, saved again', e)

        e = []
        hand = b'c3 =A1+B1\r\nB1 2.5\r\nnot a cell\n\n A1 9\nZ9 8\nA99 7\nA1 5\nH20 =C3*2'
        fresh({'HAND.CLC': hand, 'DATA/S.CLC': b'A1 77\n', 'BIG.CLC': b'A1 1\n' * 1500})
        st, d, b = run(cf, b'HAND.CLC', [(BAR, LEAVE)])
        s = Screen(d[d.find(b'\x1b[2J'):d.rfind(b'\x1b[2J')])
        for k, w in (('C3', '     7.50'), ('H20', '    15.00'), ('A1', '     5.00')):
            if s.cell(k) != w: e.append('hand %s: %r' % (k, s.cell(k)))
        st, d, b = run(cf, b'HAND.CLC', [(BAR, b'\x13'), ('Saved.', LEAVE)])
        if later_file('HAND.CLC') != hand + b'\n': e.append('a file by hand saved untouched: %r' % later_file('HAND.CLC'))
        st, d, b = run(cf, b'/DATA/S', [(BAR, b'\r5\r\x13'), ('Saved.', LEAVE)])
        if later_file('DATA/S.CLC') != b'A1 77\nA2 5\n': e.append('in a folder: %r' % later_file('DATA/S.CLC'))
        if later_file('S.CLC') is not None: e.append('saved in the wrong folder')
        st, d, b = run(cf, b'BIG', [])
        if b'Too big: over 256' not in d: e.append('too big: %r' % d[-100:])
        st, d, b = run(cf, b'', [(BAR, b'1\r\x0f'), ('Save the', b'\x1b'), ('A2 ', b'\x0f'), ('Save the', b'N'), ('Open: ', b'NOPE\r'), ('no such file', b'\x0f'), ('Save the', b'N'), ('Open: ', b'BIG\r'),
                                 ('Too big: over', b'\x0f'), ('Save the', b'N'), ('Open: ', b'*\r'), ('not a file name', b'x'), ('A2 ', b'\x0f'), ('Save the', b'N'), ('Open: ', b'DATA/S\r'), ('S.CLC', b'\x01'),
                                 ('Save as: ', b'/COPY\r'), ('Saved.', b'\x01'), ('Save as: ', b'COPY\r'), ('Replace', b'N'), ('A1', b'\x01'), ('Save as: ', b'COPY.CLC\r'), ('Replace', b'Y'), ('Saved.', LEAVE)])
        if st != 'stop': e.append('the questions: %s %r' % (st, d[-200:]))
        if later_file('COPY.CLC') != b'A1 77\nA2 5\n': e.append('save as: %r' % later_file('COPY.CLC'))
        st, d, b = run(cf, b'', [(BAR, b'\x13'), ('Save as: ', b'EMPTY\r'), ('Saved.', LEAVE)])
        if later_file('EMPTY.CLC') != b'': e.append('an empty sheet: %r' % later_file('EMPTY.CLC'))
        st, d, b = run(cf, b'EMPTY', [(BAR, b'3\r'), ('A2', LEAVE), ('Save the', b'N')])
        if st != 'stop' or b'EMPTY.CLC' not in d: e.append('an empty file opened: %s' % st)
        # the question on leaving is NANO's (2026-12-31): Y saves and goes on, N goes on, Esc goes back, other keys wait
        Q_ = ('Save the changes? Y N (Esc: back)', None)
        st, d, b = run(cf, b'QS', [(BAR, b'1\r'), ('A2', LEAVE), (Q_[0], b'xq\r\x1b'), ('A2 ', LEAVE), (Q_[0], b'y')])
        if st != 'stop' or later_file('QS.CLC') != b'A1 1\n': e.append('^Q, Esc, ^Q, Y: %s %r' % (st, later_file('QS.CLC')))
        st, d, b = run(cf, b'QS', [(BAR, b'2\r'), ('A2', LEAVE), (Q_[0], b'n')])
        if st != 'stop' or later_file('QS.CLC') != b'A1 1\n': e.append('^Q, N: %s %r' % (st, later_file('QS.CLC')))
        st, d, b = run(cf, b'', [(BAR, b'5\r'), ('A2', LEAVE), (Q_[0], b'Y'), ('Save as: ', b'\x1b'), ('A2 ', b'\x01'), ('Save as: ', b'QT\r'), ('Saved.', b'6\r'), ('A3', LEAVE), (Q_[0], b'Y')])
        if st != 'stop' or later_file('QT.CLC') != b'A1 5\nA2 6\n': e.append('no name yet, Esc, ^A (stays), ^Q Y: %s %r' % (st, later_file('QT.CLC')))
        st, d, b = run(cf, b'', [(BAR, b'7\r'), ('A2', LEAVE), (Q_[0], b'Y'), ('Save as: ', b'QU\r')])
        if st != 'stop' or later_file('QU.CLC') != b'A1 7\n': e.append('^Q Y, a name: %s %r' % (st, later_file('QU.CLC')))
        st, d, b = run(cf, b'QS', [(BAR, b'3\r'), ('A2', b'\x0f'), (Q_[0], b'Y'), ('Open: ', b'\x1b'), ('A2 ', b'4\r'), ('A3', b'\x0f'), (Q_[0], b'Y'), ('Open: ', b'QT\r'), ('QT.CLC', b'8\r'), ('A2', b'\x13'), ('Saved.', LEAVE)])
        if st != 'stop' or later_file('QS.CLC') != b'A1 3\nA2 4\n' or later_file('QT.CLC') != b'A1 8\nA2 6\n': e.append('^O Y: %s %r %r' % (st, later_file('QS.CLC'), later_file('QT.CLC')))
        code = P2.fsck_free(V.image(cf, n))
        if code and code[0]: e.append('fsck: %r' % (code,))
        report('A file made by hand (any order, CR LF, no last LF, bad lines); folders; too big; every question; an empty sheet; fsck', e)

    # 8. 256 cells: 32 rows, the view scrolling (2026-11-24)
    if not only or '8' in only:
        e = []
        fresh()
        cells = {'B1': '=A32*2'}                  # (B1 first: the sheet typed ends at H32, the view at the bottom)
        cells.update({'A%d' % r: str(r) for r in range(1, 33)})
        cells.update({'B32': '=SUM(A1:A32)', 'H32': '=AVG(A1:A32)'})
        st, d, b = run(cf, b'', chunks(cells) + [(IDLE, b'\x13'), ('Save as: ', b'BIG\r'), ('Saved.', b'x' + UP * 32)],
                       cap=4_000_000_000)
        s = Screen(d[d.find(b'\x1b[2J'):])
        s32 = Screen(d[d.find(b'\x1b[2J'):d.rfind(b'Saved.')])
        if '-v' in sys.argv: print('\n'.join(s32.row(r) for r in range(1, 25)))
        if [s32.label(y) for y in (3, 22)] != [14, 33]: e.append('at the bottom, rows %r' % [s32.label(y) for y in (3, 22)])
        if s.label(3) != 1 or s.cell('B1') != '    64.00' or s.mark() != ['H1']: e.append('back up: row %r, B1 %r, %s' % (s.label(3), s.cell('B1'), s.mark()))
        for k, w in (('B32', '   528.00'), ('H32', '    16.50'), ('A21', '    21.00')):
            if s32.cell(k) != w: e.append('at the bottom %s: %r' % (k, s32.cell(k)))
        st2, d2, b2 = run(cf, b'BIG', [(BAR, DOWN * 31 + RIGHT), ('B32 =SUM', LEAVE)], cap=4_000_000_000)
        s2 = Screen(d2[d2.find(b'\x1b[2J'):d2.rfind(b'\x1b[2J')])
        if st2 != 'stop': e.append('opened again: %s %r' % (st2, d2[-200:]))
        if s2.cell('B32') != '   528.00' or s2.mark() != ['B32']: e.append('opened again, B32: %r %s' % (s2.cell('B32'), s2.mark()))
        f = later_file('BIG.CLC') or b''
        if b'A32 32\n' not in f or b'B32 =SUM(A1:A32)\n' not in f: e.append('the file: %r' % f[-80:])
        # every one of the 256 cells: 1 .. 255, and H32 adds them all
        full = b''.join(b'%s%d %d\n' % (bytes([65 + i % 8]), i // 8 + 1, i + 1) for i in range(255)) + b'H32 =SUM(A1:G32)+SUM(H1:H31)\n'
        fresh({'ALL.CLC': full})
        st3, d3, b3 = run(cf, b'ALL', [(BAR, DOWN * 31 + RIGHT * 7), ('H32 =SUM', UP * 31 + LEFT * 7), ('A1 1', LEAVE)], cap=4_000_000_000)
        s3 = Screen(d3[d3.find(b'\x1b[2J'):d3.find(b'H32 =SUM') + 40])      # (when the cursor reached H32)
        if s3.cell('H32') != ' 32640.00' or s3.cell('G32') != '   255.00': e.append('all 256: H32 %r G32 %r' % (s3.cell('H32'), s3.cell('G32')))
        s4 = Screen(d3[d3.find(b'\x1b[2J'):d3.rfind(b'\x1b[2J')])
        if s4.cell('A1') != '     1.00' or s4.label(3) != 1: e.append('back at A1: %r, row %r' % (s4.cell('A1'), s4.label(3)))
        if st3 != 'stop': e.append('all 256: %s %r' % (st3, d3[-200:]))
        report('256 cells: A21-A32 typed, the view scrolls down and back; B32 =SUM(A1:A32) 528, saved and opened again; '
               'a file with all 256 cells: H32 adds the other 255 (32640)', e)

    # 9. CSV: read in, and the values written out (2026-11-24)
    if not only or '9' in only:
        e = []
        CSV = (b'\xef\xbb\xbfItem,Cost,Note\r\n'              # Excel's mark, CR LF
               b'Rent,500,"monthly, due 1st"\r\n'
               b'Food,  120.5,"say ""cheap"""\r\n'           # spaces before a field; a "" in quotes
               b',,\r\n'                                     # an empty row: a row all the same
               b'Total,=B2+B3,,,,,,,In column I\r\n'
               b'Last,7\r\n'
               b'Big,"1,234.50","-12,000","3,4x",","\r\n')      # numbers with commas: numbers; others text
        fresh({'DATA.CSV': CSV})
        st, d, b = run(cf, b'DATA.CSV', [(BAR, b'\x01'), ('Save as: ', b'COPY\r'), ('Saved.', LEAVE)])
        s = Screen(d[d.find(b'\x1b[2J'):d.rfind(b'Save as')])
        for k, w in (('A1', 'Item     '), ('B1', 'Cost     '), ('A2', 'Rent     '), ('B2', '   500.00'), ('C2', 'monthly, '),
                     ('B3', '   120.50'), ('C3', 'say "che '), ('A4', '         '), ('B5', '   620.50'), ('A6', 'Last     '), ('B6', '     7.00'),
                     ('B7', '  1234.50'), ('C7', ' ########'), ('D7', '3,4x     '), ('E7', ',        ')):
            if s.cell(k) != w: e.append('read %s: %r, want %r' % (k, s.cell(k), w))
        if '(no name)*' not in s.row(24): e.append('a CSV read has no name yet: %r' % s.row(24))
        f = later_file('COPY.CLC') or b''
        for ln in (b'C2 monthly, due 1st\n', b'C3 say "cheap"\n', b'B5 =B2+B3\n', b'B6 7\n', b'B7 1234.50\n', b'C7 -12000\n'):
            if ln not in f: e.append('COPY.CLC: no %r in %r' % (ln, f[:200]))
        if b'I5 In column I\n' not in f: e.append('column I')
        if later_file('DATA.CSV') != CSV: e.append('the CSV was changed')
        # the values out
        fresh()
        cells = {'A1': 'Name', 'B1': 'Sum', 'A2': 'a, b', 'B2': '1.5', 'A3': 'say "hi"', 'B3': '=B2*2', 'C3': '=1/0', 'D4': '-0.25'}
        st, d, b = run(cf, b'', chunks(cells) + [(IDLE, b'\x01'), ('Save as: ', b'OUT.CSV\r'), ('as CSV', b'\x01'), ('Save as: ', b'OUT\r'),
                                                 ('Saved.', LEAVE)])
        want = (b'Name,Sum,,\r\n"a, b",1.50,,\r\n"say ""hi""",3.00,ERR,\r\n,,,-0.25\r\n')
        if later_file('OUT.CSV') != want: e.append('OUT.CSV %r, want %r' % (later_file('OUT.CSV'), want))
        if b'B3 =B2*2\n' not in (later_file('OUT.CLC') or b''): e.append('after the CSV the sheet still has its formulas: %r' % later_file('OUT.CLC'))
        if st != 'stop': e.append('%s %r' % (st, d[-200:]))
        # ^O of a CSV says so
        fresh({'DATA.CSV': CSV})
        st, d, b = run(cf, b'', [(BAR, b'\x0f'), ('Open: ', b'DATA.CSV\r'), ('From a CSV', LEAVE), ('Save the', b'N')])
        if b'From a CSV' not in d or st != 'stop': e.append('^O of a CSV: %s %r' % (st, d[-200:]))
        st, d, b = run(cf, b'', [(BAR, b'\x0f'), ('Open: ', b'NOPE.CSV\r'), ('no such file', LEAVE), ('LTOS> ', b'')])
        if b'There is no such file' not in d: e.append('^O of a CSV not there: %r' % d[-200:])
        # CSV2CLC alone: NAME.CLC beside it, never over one there
        fresh({'DATA.CSV': CSV})
        b = V.Elf2K(cf, keys=b'', later=[('LTOS> ', b'CSV2CLC DATA.CSV\r'), ('LTOS> ', b'CSV2CLC DATA.CSV\r'),
                                         ('LTOS> ', b'CSV2CLC NOPE.CSV\r'), ('LTOS> ', b'MON\r')])
        b.boot_rom(2_500_000_000); t = bytes(b.u.out).decode('latin1')
        f = later_file('DATA.CLC') or b''
        if b'B7 1234.50\n' not in f or b'C2 monthly, due 1st\n' not in f: e.append('CSV2CLC DATA.CSV: %r' % f[:120])
        if 'Saved the sheet' not in t or 'there already' not in t or 'no such file' not in t: e.append('CSV2CLC said: %r' % t[-300:])
        report('CSV (CSV2CLC, from LTCALC and alone): Excel\'s (a mark, CR LF, quotes, "", spaces, past H, 1,234.50 a number) '
               'read in, no name yet, ^A keeps it as a sheet; CSV2CLC alone makes NAME.CLC, never over one; the values written out (two decimals, ERR, quotes when needed, CR LF), the formulas kept', e)

    # 11. the big sheet: A-IV by 1-254 (2026-12-24)
    if not only or '11' in only or 'far' in only:
        e = []
        far = {'A1': '=IV254*2', 'IV254': '21', 'AA100': '5', 'Z100': '=AA100+1', 'IA1': '=SUM(A1:IV254)-A1', 'I254': '=SUM(A253:B254)'}
        # each cell gone to with ^G, typed; emptied again; the far one changed: A1 follows
        steps = [(BAR, b'')]
        for k, v in far.items(): steps += [(IDLE, b'\x07'), ('Go to cell: ', k.lower().encode() + b'\r'), (k + ' ', v.encode() + b'\r')]
        steps += [(IDLE, b'\x07'), ('Go to cell: ', b'IW1\r'), ('No such cell', b'\x07'), ('Go to cell: ', b'IV254\r'), ('IV254 21', DOWN + RIGHT + b'30' + UP), ('IV253 ', b'\x13'),
                  ('Save as: ', b'FAR\r'), ('Saved.', b'\x1b[1~'), ('A1 =IV254*2', b'\x1b[6~'), ('A21 ', b'\x1b[6~'), ('A41 ', b'\x1b[5~'), ('A21 ', b'\x1b[5~'), ('A1 =IV254*2', LEAVE)]
        fresh()
        st, d, b = run(cf, b'', steps, cap=6_000_000_000)
        if st != 'stop': e.append('far cells: %s %r' % (st, d[-300:]))
        s = Screen(d[d.find(b'\x1b[2J'):d.rfind(b'Saved.')])
        if [s.label(y) for y in (3, 22)] != [235, 254] or s.left() != 248 or s.row(3).split() != ['IO', 'IP', 'IQ', 'IR', 'IS', 'IT', 'IU', 'IV']: e.append('the far corner: %r' % s.row(3))
        if s.cell('IV254') != '    30.00' or s.mark() != ['IV253']: e.append('IV254 %r %s' % (s.cell('IV254'), s.mark()))
        s = Screen(d[d.find(b'\x1b[2J'):d.rfind(b'\x1b[2J')])
        if s.cell('A1') != '    60.00' or s.mark() != ['A1']: e.append('A1 %r %s' % (s.cell('A1'), s.mark()))
        f = later_file('FAR.CLC')
        w = b'A1 =IV254*2\nIA1 =SUM(A1:IV254)-A1\nZ100 =AA100+1\nAA100 5\nI254 =SUM(A253:B254)\nIV254 30\n'
        if f != w: e.append('FAR.CLC %r' % f)
        # the loop IA1 (it is in its own range) shows ERR; Z100 6.00 at the left edge of a view
        st, d, b = run(cf, b'FAR', [(BAR, b'\x07'), ('Go to cell: ', b'IA1\r'), ('IA1 =', b'\x07'), ('Go to cell: ', b'Z100\r'), ('Z100 =', LEAVE)], cap=4_000_000_000)
        s = Screen(d[d.find(b'\x1b[2J'):d.rfind(b'\x1b[2J')])
        if s.cell('Z100') != '     6.00' or s.cell('AA100') != '     5.00': e.append('Z100 %r AA100 %r' % (s.cell('Z100'), s.cell('AA100')))
        if b'ERR' not in d: e.append('IA1 is a loop: no ERR')
        report('Cells as far as IV254: ^G there, typed, the edges stop, a formula in A1 follows, IW1 refused; Home, PgUp, PgDn; saved in order, opened again', e)
    if not only or '11' in only or any(x in only for x in ('spread', 'tall', 'wide', 'block')):
        e = []
        # 256 cells anywhere, against the model: every value (as CSV would need 65,024 fields, each is looked at with ^G)
        for shape, (nr, nc, r0, c0) in {'spread': (254, 256, 0, 0), 'tall': (250, 1, 0, 2), 'wide': (1, 256, 6, 0), 'a block': (16, 16, 100, 60)}.items():
            if only and '11' not in only and shape.split()[-1] not in only: continue
            rnd = random.Random(shape)
            pos = [(r, c) for r in range(nr) for c in range(nc)]
            pick = sorted(rnd.sample(pos, min(len(pos), 250)))
            nm = [colname(c + c0) + str(r + r0 + 1) for r, c in pick]
            cells = {}
            for i, k in enumerate(nm):
                x = rnd.random()
                cells[k] = str(rnd.randint(1, 999)) if x < .8 or i < 5 else '=%s+%s' % (rnd.choice(nm[:i]), rnd.choice(nm)) if x < .97 else '=SUM(%s:%s)' % (rnd.choice(nm), rnd.choice(nm))
            lines = ['%s %s\n' % kv for kv in cells.items()]
            order = lines[:]; rnd.shuffle(order)
            text = ''.join(order).encode()
            if len(text) > 4176: e.append('%s: the test file is %d bytes' % (shape, len(text))); continue
            want = Sheet(dict(cells)).solve()
            look = rnd.sample([k for k in nm if cells[k].startswith('=')], 12) + rnd.sample(nm, 6)
            fresh({'S.CLC': text})
            steps = [(BAR, b'')]
            for k in look: steps += [(IDLE, b'\x07'), ('Go to cell: ', k.encode() + b'\r')]
            steps += [(IDLE, LEAVE)]
            st, d, b = run(cf, b'S', steps, cap=9_000_000_000)
            if st != 'stop': e.append('%s: %s %r' % (shape, st, d[-200:])); continue
            at = 0
            for k in look:
                at = d.index(b'Go to cell: ' , at) + 5
                j = d.find(b'Go to cell: ', at); s = Screen(d[d.find(b'\x1b[2J'):j if j > 0 else d.rfind(b'\x1b[2J')])
                if s.cell(k) != cellshow(want[k]) or s.mark() != [k]: e.append('%s: %s %r shows %r, want %r, at %s' % (shape, k, cells[k], s.cell(k), cellshow(want[k]), s.mark()))
            # every cell once more: the slots in the Elf2K's own memory
            m = b.last; ROW, COL, V0 = 0x7700, 0x7800, SY['V0']
            seen = {}
            for i in range(256):
                if m[ROW + i] in (0, 255): continue
                k = colname(m[COL + i]) + str(m[ROW + i]); v = int.from_bytes(bytes(m[V0 + 256 * j + i] for j in range(4)), 'big'); v -= (v >> 31) << 32
                seen[k] = 'ERR' if m[SY['TYP'] + i] & 7 == 4 else v
            if seen != want: e.append('%s: in memory %d cells, %d wrong' % (shape, len(seen), sum(seen.get(k) != want[k] for k in want)))
            print('    %-8s %d cells, %d bytes' % (shape, len(cells), len(text)))
        report('Sheets of 250 cells spread anywhere, in one column, one row and a block: every value is the model\'s', e)
    if not only or '11' in only or 'full' in only:
        e = []
        # 257 cells: said, and the prompt; from ^O: an empty sheet with no name
        fresh({'MANY.CLC': b''.join(b'%s%d 1\n' % (colname(i % 7).encode(), i // 7 + 1) for i in range(257))})
        st, d, b = run(cf, b'MANY', [])
        if b'Too big: over 256 cells' not in d: e.append('257 cells: %r' % d[-100:])
        st, d, b = run(cf, b'', [(BAR, b'\x0f'), ('Open: ', b'MANY\r'), ('over 256 cells', LEAVE)])
        s = Screen(d[d.rfind(b'\x1b[2J', 0, d.rfind(b'\x1b[2J')):d.rfind(b'\x1b[2J')])
        if '(no name) ' not in s.row(24) or s.cell('A1').strip(): e.append('257 from ^O: %r' % s.row(24))
        report('257 cells: said', e)
        e = []
        # slots given back: 300 cells typed and emptied by turns in a full sheet
        full = b''.join(b'%s%d 1\n' % (colname(i % 16).encode(), i // 16 + 1) for i in range(256))
        fresh({'F.CLC': full})
        steps = [(BAR, b'\x07'), ('Go to cell: ', b'T3\r'), ('T3 ', b'5\r')]
        for k in range(20): steps += [(IDLE if k else 'sheet is full', b'\x07'), ('Go to cell: ', b'%s%d\r' % (colname(k % 16).encode(), k // 16 + 1)), (IDLE, b'\x08'), (IDLE, b'\x07'), ('Go to cell: ', b'AB%d\r' % (200 + k)), (IDLE, b'7\r')]
        steps += [(IDLE, b'\x07'), ('Go to cell: ', b'E2\r'), (IDLE, b'\x08'), (IDLE, b'\x07'), ('Go to cell: ', b'D2\r'), (IDLE, b'=SUM(A1:IV253)\r'), (IDLE, b'\x13'), ('Saved.', LEAVE)]
        st, d, b = run(cf, b'F', steps, cap=2_500_000_000)
        f = (later_file('F.CLC') or b'').decode().split('\n')[:-1]
        gone = ['%s%d' % (colname(k % 16), k // 16 + 1) for k in range(20)]
        want = [l for l in full.decode().split('\n')[:-1] if l.split()[0] not in gone + ['E2']] + ['AB%d 7' % (200 + k) for k in range(20)]
        want.insert(0, 'D2 =SUM(A1:IV253)')
        if f != want or st != 'stop': e.append('%s, %d lines, want %d: %r' % (st, len(f), len(want), [x for x in f if x not in want][:5]))
        s = Screen(d[d.find(b'\x1b[2J'):d.rfind(b'\x1b[2J')])
        report('A full sheet (256): one more refused; 20 emptied and 20 others typed by turns, saved in order', e)
    if not only or '11' in only or 'csv' in only:
        # a CSV 30 fields wide, 200 rows down
        e = []
        fresh({'W.CSV': b','.join(b'%d' % i for i in range(1, 31)) + b'\r\n' * 199 + b'x,"=SUM(A1:AD1)"\r\n'})
        st, d, b = run(cf, b'W.CSV', [(BAR, b'\x01'), ('Save as: ', b'W\r'), ('Saved.', b'\x01'), ('Save as: ', b'W2.CSV\r'), ('no room for', LEAVE)], cap=4_000_000_000)
        f = later_file('W.CLC') or b''
        if b'AD1 30\n' not in f or b'Z1 26\nAA1 27\n' not in f or not f.endswith(b'A200 x\nB200 =SUM(A1:AD1)\n'): e.append('W.CLC %r' % f[-120:])
        f = later_file('W2.CSV') 
        if f is not None: e.append('W2.CSV: %d bytes, more than fits' % len(f))
        fresh({'N.CLC': b'C1 5\nAB2 =C1*2\n'})
        st, d, b = run(cf, b'N', [(BAR, b'\x01'), ('Save as: ', b'N.CSV\r'), ('as CSV', LEAVE)])
        if later_file('N.CSV') != b',,5.00' + b',' * 25 + b'\r\n' + b',' * 27 + b'10.00\r\n': e.append('N.CSV %r' % later_file('N.CSV'))
        report('CSV: 30 fields wide and 200 rows down read in; values written out to column AB; too much for the room said', e)

    if not only or {'11', 'toobig', 'fits'} & set(only):
        # a CSV with more than a sheet holds: said, with how much there is; nothing written; just enough still opens (2026-12-30)
        e = []
        room = SY['POOLE'] - SY['POOL']
        def grid(n, wide=16, t=b'1'): return b'\r\n'.join(b','.join([t] * min(wide, n - i)) for i in range(0, n, wide)) + b'\r\n'
        def lines(c): return sum(len('%s%d ' % (colname(j), i + 1)) + len(x) + 1 for i, r in enumerate(c.decode().split('\r\n')) for j, x in enumerate(r.split(',')) if x)
        def text(want):                                  # a CSV whose sheet has exactly this many bytes, under 256 cells
            c = [b'x' * 50] * (want // 60)
            f = lambda c: b'\r\n'.join(b','.join(c[i:i + 4]) for i in range(0, len(c), 4)) + b'\r\n'
            while lines(f(c)) < want - 60: c.append(b'x' * 50)
            c.append(b'y'); c[-1] = b'y' * (1 + want - lines(f(c))); assert lines(f(c)) == want and len(c[-1]) <= 60; return f(c)
        files = {'OK.CSV': grid(256), 'MANY.CSV': grid(262), 'HUGE.CSV': b'1,' * 250 + b'\r\n' + (b'1,' * 250 + b'\r\n') * 10,
                 'FITS.CSV': text(room), 'LONG.CSV': text(room + 1)}
        fresh({**files, 'KEEP.CLC': b'A1 5\n'})
        both = not only or '11' in only
        many, huge, long_ = b'Too many filled cells: 262, and a sheet holds 256.', b'Too many filled cells: 2750, and a sheet holds 256.', b'Too much text: %d bytes, and a sheet holds %d' % (room + 1, room)
        hb = b'Too much text: %d bytes, and a sheet holds %d' % (lines(files['HUGE.CSV']), room)
        if both or 'toobig' in only:
            b = V.Elf2K(cf, keys=b'', later=[('LTOS> ', b'LTCALC %s\r' % x) for x in (b'MANY.CSV', b'HUGE.CSV', b'LONG.CSV')]
                        + [('LTOS> ', b'CSV2CLC %s\r' % x) for x in (b'MANY.CSV', b'OK.CSV', b'FITS.CSV', b'LONG.CSV')]
                        + [('LTOS> ', b'LTCALC KEEP\r'), (BAR, b'\x0f'), ('Open: ', b'MANY.CSV\r'), ('LTOS> ', b'VER\r'), ('LTOS> ', b'MON\r')])
            st = b.boot_rom(5_000_000_000); d = bytes(b.u.out)
            for w, n_ in ((many, 3), (huge, 1), (hb, 1), (long_, 2), (b'Saved the sheet', 2), (b'LTOS> VER', 1)):
                if d.count(w) != n_: e.append('%r: %d times, not %d' % (w, d.count(w), n_))
            if st != 'stop': e.append('%s %r' % (st, d[-300:]))
            for f in ('MANY.CLC', 'LONG.CLC'):
                if later_file(f) is not None: e.append(f + ' was written')
            if (later_file('OK.CLC') or b'').count(b'\n') != 256 or len(later_file('FITS.CLC') or b'') != room: e.append('OK.CLC or FITS.CLC')
        for x, last in ((b'OK.CSV', b'P16'), (b'FITS.CSV', b'A1')) if both or 'fits' in only else ():
            st, d, b = run(cf, x, [(BAR, b'\x07'), ('Go to cell: ', last + b'\r'), (last.decode() + ' ', LEAVE), ('Save the', b'N')])
            if b'From a CSV' not in d or st != 'stop': e.append('%s did not open: %s %r' % (x, st, d[-200:]))
        report('A CSV too big for a sheet: how many cells or bytes, and how many fit; nothing written; 256 cells and %d bytes just fit' % room, e)

    # 10. ^R / ^L: rows and columns inserted and deleted, the formulas following (2026-11-24)
    if not only or '10' in only:
        e = []
        # (the lines stay in the order the file had them)
        BASE = b'A1 1\nB1 =A3*2\nA2 2\nC2 =A2\nA3 3\nA4 =SUM(A1:A3)\nD5 =A2+1\n'
        def go(tag, sheet, keys, want, shows=()):
            fresh({'T.CLC': sheet})
            st, d, b = run(cf, b'T', [(BAR, keys[0])] + keys[1:] + [(BAR, b'\x13'), ('Saved.', LEAVE)])
            f = later_file('T.CLC')
            if f != want: e.append('%s: %r, want %r' % (tag, f, want))
            s9 = Screen(d[d.find(b'\x1b[2J'):d.rfind(b'Saved.')])
            for k, w in shows:
                if (s9.cell(k) or '').strip() != w: e.append('%s: %s shows %r, want %r' % (tag, k, s9.cell(k), w))
            if st != 'stop': e.append('%s: %s %r' % (tag, st, d[-200:]))
        go('a row inserted at 2', BASE, [DOWN + b'\x12', ('Row:', b'I')],
           b'A1 1\nB1 =A4*2\nA3 2\nC3 =A3\nA4 3\nA5 =SUM(A1:A4)\nD6 =A3+1\n', [('A5', '6.00'), ('B1', '6.00'), ('C3', '2.00'), ('A2', '')])
        go('row 2 deleted', BASE, [DOWN + b'\x12', ('Row:', b'd')],
           b'A1 1\nB1 =A2*2\nA2 3\nA3 =SUM(A1:A2)\nD4 =A0+1\n', [('A3', '4.00'), ('B1', '6.00'), ('D4', 'ERR')])
        go('a column inserted at B', BASE + b'E1 =B1+1\n', [RIGHT + b'\x0c', ('Column:', b'I')],
           b'A1 1\nC1 =A3*2\nA2 2\nD2 =A2\nA3 3\nA4 =SUM(A1:A3)\nE5 =A2+1\nF1 =C1+1\n', [('C1', '6.00'), ('F1', '7.00'), ('B1', '')])
        go('column C deleted', BASE + b'E1 =B1+1\nF2 =SUM(A1:E1)\n', [RIGHT + RIGHT + b'\x0c', ('Column:', b'D')],
           b'A1 1\nB1 =A3*2\nA2 2\nA3 3\nA4 =SUM(A1:A3)\nC5 =A2+1\nD1 =B1+1\nE2 =SUM(A1:D1)\n', [('D1', '7.00'), ('E2', '14.00')])
        fresh({'T.CLC': BASE + b'IV1 x\n'})
        st, d, b = run(cf, b'T', [(BAR, b'\x0c'), ('Column:', b'I'), ('Column IV is not empty', b'\x12'), ('Row:', ESC), (IDLE, LEAVE)])
        if b'Column IV is not empty' not in d or st != 'stop' or later_file('T.CLC') != BASE + b'IV1 x\n':
            e.append('column IV not empty: %s %r' % (st, d[-200:]))
        report('^R / ^L: a row inserted (formulas follow: =SUM(A1:A3) -> A1:A4), a row deleted (a range shrinks, a reference '
               'to it =A0: ERR), a column inserted and deleted; refused when column IV holds something; Esc: nothing', e)

    # 12. ^B: a column as bars (2026-12-28)
    if not only or '12' in only:
        e = []
        def bars(cells, c, first=0):
            """What ^B must show of column c: its pages, each a list of (row, name, number, columns of the bar, the line's column)."""
            v = Sheet(dict(cells)).solve(); rows = []
            nums = {r: v.get('%s%d' % (c, r)) for r in range(1, 255)}
            nums = {r: x for r, x in nums.items() if isinstance(x, int) or x == 'ERR'}
            real = [x for x in nums.values() if x != 'ERR']
            big = max([1] + [abs(x) for x in real]); neg = any(x < 0 for x in real)
            for r, x in nums.items():
                k = v.get('%s%d' % ('B' if c == 'A' else 'A', r))
                nm = '' if k is None else k[:8].strip() if isinstance(k, str) and k != 'ERR' else cellshow(k).strip()
                if x == 'ERR': rows.append((r, nm, 'ERR', [], None)); continue
                q = (2 * abs(x) * 100 + big) // (2 * big); n = max((q + 2) // 4 if neg else (q + 1) // 2, 1 if x else 0)
                ax = 52 if neg else 27
                rows.append((r, nm, show(x), list(range(ax - n, ax)) if x < 0 else list(range(ax + 1, ax + 1 + n)), ax))
            return [rows[i:i + 20] for i in range(0, len(rows), 20)]
        def look(tag, cells, c, head, extra=b''):
            pages = bars(cells, c); name = c + '1'
            fresh({'B.CLC': extra + ''.join('%s %s\n' % kv for kv in cells.items()).encode()})
            steps = [(BAR, b'\x07'), ('Go to cell: ', name.encode() + b'\r'), (IDLE, b'\x04')]
            steps += [('Space: more', b' ')] * (len(pages) - 1) + [('Any key', b'q'), (BAR, b''), (IDLE, LEAVE)]
            st, d, b = run(cf, b'B', steps, cap=6_000_000_000)
            if st != 'stop': e.append('%s: %s %r' % (tag, st, d[-300:])); return
            clear = [m.start() for m in re.finditer(rb'\x1b\[2J', d)]
            k0 = len(clear) - 2 - len(pages)                    # (the sheet; drawn again if ^G moved the view; the pages; the sheet; LTCALC left)
            for p, want in enumerate(pages):
                a = clear[k0 + p]; s = Screen(d[a:clear[k0 + p + 1]])
                if s.row(1) != head: e.append('%s: heading %r, want %r' % (tag, s.row(1), head))
                got = []
                for y in range(3, 23):
                    t = s.row(y)
                    if not t: continue
                    ax = t.find('|', 26)
                    got.append((int(t[:4]), t[4:12].strip(), t[12:25].strip() if ax >= 0 else t[12:].strip(), [k + 1 for k in range(80) if s.rev[y - 1][k]], ax + 1 if ax >= 0 else None))
                if '-v' in sys.argv: print('\n'.join(''.join('#' if s.rev[y][x] else s.c[y][x] for x in range(80)).rstrip() for y in range(24)))
                if got != want: e.append('%s, page %d: %r' % (tag, p + 1, [(g, w) for g, w in zip(got + [None] * 20, want + [None] * 20) if g != w][:3]))
            s = Screen(d[clear[-2]:clear[-1]])
            if s.mark() != [name] or BAR not in s.row(24) or '*' in s.row(24): e.append('%s: back at the sheet: %s %r' % (tag, s.mark(), s.row(24)))
        S = {'A1': 'Item', 'B1': 'Cost', 'C1': 'Qty', 'D1': 'Total', 'A2': 'Paper', 'B2': '4.25', 'C2': '3', 'D2': '=B2*C2', 'A3': 'Ink, a long name', 'B3': '18.50', 'C3': '2', 'D3': '=B3*C3',
             'A4': 'Stamps', 'B4': '0.73', 'C4': '20', 'D4': '=B4*C4', 'A5': 'Bad', 'D5': '=1/0', 'A6': 'Nothing', 'D6': '0', 'A7': 'Tiny', 'D7': '0.01'}
        look('formulas', S, 'D', 'Column D: Total')
        fresh({'LONGNAME.CLC': b'A1 5\n'})
        st, d, b = run(cf, b'LONGNAME', [(BAR, b'6\r'), (IDLE, b'\x07'), ('Go to cell: ', b'A1\r'), (IDLE, b'\x04'), ('Any key', b'q'), (BAR, b''), (IDLE, LEAVE), ('Save the', b'N')])
        s = Screen(d[d.rfind(b'\x1b[2J', 0, d.rfind(b'\x1b[2J')):d.rfind(b'\x1b[2J')])
        if not s.row(24).startswith('LONGNAME.CLC*') or not s.row(24).endswith('^Q quit') or len(s.row(24)) > 79: e.append('the last line with a long name: %r' % s.row(24))
        look('minus', {'A1': '7', 'A2': '-14', 'A3': '-0.01', 'A4': '0', 'B1': 'seven', 'B2': '55.5'}, 'A', 'Column A')
        look('the biggest there are', {'IV1': '21474836.47', 'IV2': '-21474836.47', 'IV3': '10737418.24', 'IV254': '1', 'A254': 'the last'}, 'IV', 'Column IV')
        look('all 0', {'C2': '0', 'C9': '=C2'}, 'C', 'Column C')
        rnd = random.Random(12)
        look('three pages', {'B1': 'Many', **{'B%d' % r: '%.2f' % rnd.uniform(-90, 100) for r in range(2, 47)}, 'A20': '20'}, 'B', 'Column B: Many')
        look('20 rows: one page', {'B%d' % r: str(r) for r in range(1, 21)}, 'B', 'Column B')
        # nothing to draw; Esc on a page that is not the last; what is not saved is still there; the part missing, or another LTCALC's
        fresh({'B.CLC': ''.join('B%d %d\n' % (r, r) for r in range(1, 30)).encode()})
        st, d, b = run(cf, b'B', [(BAR, b'\x04'), ('No numbers in this column', RIGHT + b'5\r'), (IDLE, b'\x04'), ('Space: more', ESC), (BAR, b''), (IDLE, b'\x13'), ('Saved.', LEAVE)], cap=4_000_000_000)
        f = later_file('B.CLC') or b''
        if st != 'stop' or not f.startswith(b'B1 5\nB2 2\n') or f.count(b'\n') != 29 or b'Any key' in d: e.append('Esc, saved after: %s %r' % (st, f[:40]))
        for tag, ovl in (('missing', None), ('old', b'\0' * 1024)):
            def put2(m):
                p = os.path.join(m, 'LIB', 'LTCALC.OVL'); os.remove(p)
                if ovl: open(p, 'wb').write(ovl)
                open(os.path.join(m, 'B.CLC'), 'wb').write(b'A1 5\n')
            P1.load_image(cf, P2.mac(base, put2)[0])
            st, d, b = run(cf, b'B', [(BAR, b'8\r\x04'), ('needs its own /LIB/LTCALC.OVL', b'\x13'), ('Saved.', LEAVE)])
            if st != 'stop' or later_file('B.CLC') != b'A1 8\n': e.append('its part %s: %s %r' % (tag, st, d[-200:]))
        report('^B: a column as bars (each length against the sums here): formulas, ERR, minus numbers, the biggest, 0s, pages; back to the sheet, nothing lost; its part missing or old', e)

    # 13. ^C / ^V: a cell, a row or a column copied, against the model (2026-12-30). Parts: paste, pasterand, pastefull
    def moved(t, dr, dc):
        """What a cell holds (text t) after it is copied dr rows down and dc columns right."""
        if not t.startswith('='): return t
        def one(m):
            n = m.group().upper()
            if not (1 <= rowno(n) <= 254 and colno(n) <= 255): return m.group()
            r, c = rowno(n) + dr, colno(n) + dc
            return '%s%d' % (colname(c), r) if 1 <= r <= 254 and 0 <= c <= 255 else 'A0'
        return re.sub(r'(?<![A-Za-z0-9])[A-Za-z]{1,2}\d{1,3}', one, t)
    def pasted(cells, how, src, dst):
        """The model's paste: how C, R or L; src and dst cells' names."""
        r0, c0, r1, c1 = rowno(src), colno(src), rowno(dst), colno(dst)
        if how == 'R': c0 = c1 = 0
        if how == 'L': r0 = r1 = 0
        inn = lambda n, r, c: (how == 'L' or rowno(n) == r) and (how == 'R' or colno(n) == c)
        new = {'%s%d' % (colname(colno(n) + c1 - c0), rowno(n) + r1 - r0): moved(t, r1 - r0, c1 - c0) for n, t in cells.items() if inn(n, r0, c0)}
        return {**{n: t for n, t in cells.items() if not inn(n, r1, c1)}, **new}, any(inn(n, r1, c1) for n in cells)
    def goto(n, seen=IDLE): return [(seen, b'\x07'), ('Go to cell: ', n.encode() + b'\r')]
    def clc(cells): return ''.join('%s %s\n' % kv for kv in cells.items()).encode()
    def asdict(f): return dict(l.split(' ', 1) for l in (f or b'').decode().split('\n')[:-1])
    def pastes(tag, cells, ops, e, cap=700_000_000):
        """ops: (C R or L, from, [to, ...]). The file saved after, and every cell on the screen, against the model."""
        fresh({'P.CLC': clc(cells)}); steps = []; seen = BAR
        for how, src, dsts in ops:
            steps += goto(src, seen) + [(IDLE, b'\x03'), ('Copy: ', how.encode())]; seen = 'Copied'
            for d in dsts:
                cells, over = pasted(cells, how, src, d)
                steps += goto(d, seen) + [(IDLE, b'\x16')] + ([('Paste over', b'y')] if over else []); seen = BAR
        steps += goto('A1', seen) + [(IDLE, b'\x13'), ('Saved.', LEAVE)]
        st, d, b = run(cf, b'P', steps, cap=cap); f = later_file('P.CLC'); got = asdict(f)
        if st != 'stop': e.append('%s: %s %r' % (tag, st, d[-300:])); return
        if got != cells or f.count(b'\n') != len(cells): e.append('%s: %r' % (tag, sorted(set(got.items()) ^ set(cells.items()))[:8]))
        s = Screen(d[d.find(b'\x1b[2J'):d.rfind(b'\x1b[2J')]); want = Sheet(dict(cells)).solve()
        for r in range(1, 21):
            for c in 'ABCDEFGH':
                nm = '%s%d' % (c, r); v = want.get(nm); w = (v[:8] + ' ' * 9)[:9] if isinstance(v, str) and v != 'ERR' else cellshow(v)
                if s.cell(nm) != w: e.append('%s: %s %r shows %r, should be %r' % (tag, nm, cells.get(nm), s.cell(nm), w))
    PP = {'13', 'paste', 'paste1', 'paste2', 'paste3', 'paste4'}
    if not only or PP & set(only):
        e = []; part = lambda k: not only or {'13', 'paste', 'paste%d' % k} & set(only)
        S = {'A1': 'Item', 'B1': 'Cost', 'C1': 'Qty', 'D1': 'Total', 'A2': 'A1 Paper B2', 'B2': '4.25', 'C2': '3', 'D2': '=B2*C2', 'A3': 'Ink', 'B3': '18.5', 'C3': '2',
             'D3': '=SUM(B1:C3,B2)-MAX(A1,b2)+A0*0', 'E5': '=D4+1', 'F1': '=1/3+A1', 'H20': '=IV254+A1', 'E3': 'gone soon'}
        if part(1): pastes('cells, rows and columns', S, [('C', 'D2', ['D4', 'E2', 'A5', 'D3']), ('R', 'B2', ['A4', 'H20', 'C3']), ('L', 'D1', ['F9', 'G1'])], e)
        if part(2): pastes('the edges', {'A1': '=B2', 'B2': '7', 'IV254': '=IU253+A1', 'B254': '=B253', 'IU3': '5'}, [('C', 'A1', ['IV254', 'IU254', 'IV1']), ('C', 'B254', ['B1', 'C2']), ('R', 'C254', ['A1']), ('L', 'IV9', ['A9']), ('L', 'IU1', ['IV2'])], e)
        if part(3):
            # what it says, and nothing changed by it; ^C's key forgotten when rows move; the last one it noted, as it is now
            base_ = {'A1': '1', 'B1': '=A1+1', 'A3': '3'}
            fresh({'P.CLC': clc(base_)})
            st, d, b = run(cf, b'P', [(BAR, b'\x16'), ('Nothing copied yet', b'\x03'), ('Copy: ', ESC), (IDLE, b'\x03'), ('Copy: ', b'c'), ('Copied', b'\x16'), ('the one you copied', DOWN), (IDLE, b'\x03'), ('Copy: ', b'R'), ('Nothing there', b'\x16'),
                                     ('Nothing copied yet', UP), (IDLE, b'\x03'), ('Copy: ', b'R'), ('Copied', DOWN + DOWN), (IDLE, b'\x16'), ('Paste over', b'n'), (IDLE, b'\x12'), ('Row:', b'I'), (IDLE, b'\x16'), ('Nothing copied yet', b'\x13'), ('Saved.', LEAVE)], cap=700_000_000)
            if st != 'stop' or asdict(later_file('P.CLC')) != {'A1': '1', 'B1': '=A1+1', 'A4': '3'}: e.append('what it says: %s %r %r' % (st, later_file('P.CLC'), d[-200:]))
            fresh({'P.CLC': clc(base_)})
            st, d, b = run(cf, b'P', [(BAR, b'\x03'), ('Copy: ', b'c'), ('Copied', b'9\r'), (IDLE, b'\x16'), (IDLE, UP + b'\x08'), (IDLE, RIGHT + b'\x16'), ('Nothing there', b'\x13'), ('Saved.', LEAVE)], cap=700_000_000)
            if st != 'stop' or asdict(later_file('P.CLC')) != {'A2': '9', 'B1': '=A1+1', 'A3': '3'}: e.append('as it is now: %s %r' % (st, later_file('P.CLC')))
        if part(4):
            def old(m):
                p = os.path.join(m, 'LIB', 'LTCALC.OVL'); o = open(p, 'rb').read()[:1024]; open(p, 'wb').write(o); open(os.path.join(m, 'P.CLC'), 'wb').write(b'A1 5\n')
            P1.load_image(cf, P2.mac(base, old)[0])
            st, d, b = run(cf, b'P', [(BAR, b'8\r\x03'), ('needs its own /LIB/LTCALC.OVL', b'\x13'), ('Saved.', LEAVE)], cap=700_000_000)
            if st != 'stop' or later_file('P.CLC') != b'A1 8\n': e.append('a part without it: %s %r' % (st, d[-200:]))
        report('^C / ^V: cells, rows and columns copied, again and again, over others; formulas follow, off the sheet: A0; the edges; what it says; an old part', e)
    if not only or {'13', 'pasterand'} & set(only):
        e = []; rnd = random.Random(1230)
        for k in range(3):
            cells = {}
            for i in range(45):
                nm = '%s%d' % (rnd.choice('ABCDEFGH'), rnd.randint(1, 20)); a, b_ = ('%s%d' % (rnd.choice('ABCDEFGHI'), rnd.randint(1, 21)) for _ in '12')
                cells[nm] = rnd.choice(['%.2f' % rnd.uniform(-99, 99), str(rnd.randint(0, 50)), 'text %d' % i, '=%s+%s' % (a, b_), '=SUM(%s:%s)' % (a, b_), '=%s*2-1' % a, '=MAX(%s,%s)' % (a, b_)])
            ops, now = [], cells
            for _ in range(5):
                how = rnd.choice('CRL'); src = rnd.choice(sorted(now)); dst = []
                while len(dst) < 2:
                    x = '%s%d' % (rnd.choice('ABCDEFGH'), rnd.randint(1, 20))
                    if (how == 'R' and rowno(x) == rowno(src)) or (how == 'L' and colno(x) == colno(src)) or x == src: continue
                    dst.append(x); now, _o = pasted(now, how, src, x)
                ops.append((how, src, dst))
            pastes('random %d' % k, cells, ops, e)
        report('^C / ^V: 30 random pastes in 3 sheets of formulas: every cell, and the file, as the model', e)
    if not only or {'13', 'pastefull'} & set(only):
        e = []; room = SY['POOLE'] - SY['POOL']
        # 256 slots: 250 cells, a row of 6 fits, then nothing more; pasted over cells it needs none
        full = {'%s%d' % (colname(i % 10), i // 10 + 1): '1' for i in range(240)}; full.update({'%s30' % c: '=%s1+1' % c for c in 'ABCDE'}); full.update({'%s40' % c: 'x' for c in 'ABCDE'})
        want, _o = pasted(full, 'R', 'A30', 'A50'); want, _o = pasted(want, 'R', 'A30', 'A40'); assert len(want) == 255
        fresh({'P.CLC': clc(full)})
        st, d, b = run(cf, b'P', goto('A30', BAR) + [(IDLE, b'\x03'), ('Copy: ', b'R')] + goto('B50', 'Copied') + [(IDLE, b'\x16')] + goto('C60', BAR) + [(IDLE, b'\x16')]
                       + goto('A40', 'No room to do that') + [(IDLE, b'\x16'), ('Paste over', b'Y'), (IDLE, b'\x13'), ('Saved.', LEAVE)], cap=4_000_000_000)
        if st != 'stop' or asdict(later_file('P.CLC')) != want: e.append('256 cells: %s %r' % (st, sorted(set(asdict(later_file('P.CLC')).items()) ^ set(want.items()))[:6]))
        # the text's room: a line of 54 fits exactly (PUTO stops at the last byte), one byte less does not
        for less in (1, 0):
            c = {'A%d' % r: 'y' * 55 for r in range(1, 10)}; c.update({'%s%d' % (x, r): 'y' * 50 for x in 'BCDEFGHI' for r in range(1, 10)})
            while len(clc(c)) > room - 54 - less - 70: c.pop(sorted(c)[-1])
            c['J1'] = 'z' * 50; left = room - len(clc(c)) - 54 - less        # (filled exactly: J2, and K2 if one cell's text is not enough)
            c['J2'] = 'w' * min(left - 4, 60 if left - 64 > 4 else 50)
            if left > 64: c['K2'] = 'v' * (room - len(clc(c)) - 54 - less - 4)
            assert len(clc(c)) == room - 54 - less, (len(clc(c)), room)
            spare = room - len(clc(c)); c2 = dict(c); fits = len(clc({'J3': c['J1']})) < spare
            fresh({'P.CLC': clc(c)})
            st, d, b = run(cf, b'P', goto('J1', BAR) + [(IDLE, b'\x03'), ('Copy: ', b'C')] + goto('J3', 'Copied') + [(IDLE, b'\x16')]
                           + goto('A1', BAR if fits else 'No room to do that') + [(IDLE, b'\x13'), ('Saved.', LEAVE)], cap=4_000_000_000)
            if fits: c2['J3'] = c['J1']
            f = later_file('P.CLC')
            if st != 'stop' or asdict(f) != c2 or len(f) > room: e.append('text: %d spare, fits %s: %s, %d bytes' % (spare, fits, st, len(f or b'')))
        report('^C / ^V in a nearly full sheet: what fits is pasted; what does not changes nothing', e)

    # 14. ^K: all the keys on one screen (2026-12-30): every control key the program knows is there; then the sheet again
    if not only or '14' in only:
        e = []
        src = open(os.path.join(HERE, 'ltcalc.asm')).read(); a = src.index('MAINL:  SEP'); loop = src[a:src.index('SMI     20H', a)]
        keys = sorted({int(x, 16) for x in re.findall(r"XRI     (0?[0-9A-F]{2})H", loop)} - {0x0D, 0x0A, 0x09, 0x1B, 0x08, 0x7F})
        fresh({'K.CLC': b'A1 5\nB2 =A1+1\n'})
        st, d, b = run(cf, b'K', [(BAR, b'7\r\x0b'), ('Any key: the sheet', b'z'), (BAR, b''), (IDLE, b'\x13'), ('Saved.', LEAVE)])
        p = d.rfind(b'\x1b[2J', 0, d.find(b'Any key: the sheet')); s = Screen(d[p:d.find(b'the sheet', p) + 9]); t_ = '\n'.join(s.row(y) for y in range(1, 25))
        if '-v' in sys.argv: print(t_)
        for k_ in keys:
            if '^' + chr(k_ + 64) not in t_: e.append('^%s is not on the screen' % chr(k_ + 64))
        if 'Backspace' not in t_ or 'Any key: the sheet' not in s.row(24) + s.row(23) or not s.row(1).startswith('LTCALC'): e.append('the screen: %r' % t_[:200])
        s = Screen(d[d.find(b'\x1b[2J', p + 4):d.rfind(b'\x1b[2J')])
        if st != 'stop' or s.cell('B2').strip() != '8.00' or s.cell('A2').strip() or later_file('K.CLC') != b'A1 7\nB2 =A1+1\n': e.append('back at the sheet: %s %r' % (st, later_file('K.CLC')))
        report('^K: all the keys on one screen (%s); any key: the sheet as it was' % ' '.join('^' + chr(k_ + 64) for k_ in keys), e)

    # 7. the sheet full, and how much is sent
    if not only or '7' in only:
        e = []
        room = 0x65FE - build.assemble('ltcalc')[1]['POOL']
        pad = b''.join(b'%s%d %s\n' % (bytes([65 + i % 8]), i // 8 + 1, b'y' * 58) for i in range(room // 64 - 1))
        pad += b'H20 ' + b'y' * (room - len(pad) - 12) + b'\n'
        fresh({'FULL.CLC': pad})
        st, d, b = run(cf, b'FULL', [(BAR, DOWN * 19 + b'hello there\r'), ('sheet is full', UP + b'\x08'), ('^S', b'abc\r'), ('abc', LEAVE), ('Save the', b'N')])
        if b'sheet is full' not in d: e.append('no message: %d %r' % (len(pad), d[-200:]))
        fresh()
        cells = {'A%d' % r: str(r) for r in range(1, 21)}
        cells.update({'B%d' % r: '=A%d*1.5' % r for r in range(1, 21)})
        cells.update({'C1': '=SUM(B1:B20)', 'C2': '=AVG(A1:A20)'})
        fresh()
        class T(list):
            def append(s, x): s.at.append(b.c.steps if hasattr(b.c, 'steps') else b.steps); list.append(s, x)
        st_ = [('LTOS> ', b'LTCALC\r')] + chunks(cells) + [(IDLE, b'\x13'), ('Save as: ', b'R\r'), ('Saved.', UP * 3 + LEFT * 2 + b'7Q'), ('\x1b[KQ', b'\x7f\r'), ('324.00', LEAVE), ('Save the', b'N'), ('LTOS> ', b'MON\r')]
        b = V.Elf2K(cf, keys=b'', later=st_)
        o = T(); o.at = []; b.u.out = o
        st = b.boot_rom(2_500_000_000)
        dd = bytes(o); i = dd.rfind(b'\x08 \x08') + 3
        j = dd.find(b'Save the', i)
        sent = dd[i:j]
        gap = max(o.at[x + 1] - o.at[x] for x in range(i, j - 1))
        tot = o.at[j - 1] - o.at[i]
        print('    one cell changed, 3 cells follow: %d bytes sent, %.2f s on the Elf2K (the longest quiet %.2f s)' % (len(sent), (tot + 0) / 110000, gap / 110000))
        if gap > 0.65 * 110000: e.append('too slow')     # (0.57 s with 160 cells, 0.61 s with 256: the passes look at 96 more)
        if len(sent) > 260: e.append('%d bytes sent: %r' % (len(sent), sent))
        s = Screen(dd[dd.find(b'\x1b[2J'):j])
        if s.cell('A1').strip() != '7.00' or s.cell('B1').strip() != '10.50' or s.cell('C1').strip() != '324.00': e.append('after: %r %r %r' % (s.cell('A1'), s.cell('B1'), s.cell('C1')))
        report('A full sheet says so and keeps working; changing one cell sends only what changed', e)
    if GAPS: print('A cell ran into the next column (the 9th not blank): FAIL'); [print('    ' + g) for g in GAPS[:8]]; ok = False
    else: print('Every cell shown left the 9th character blank (the gap between columns): OK')
    print('ok' if ok else 'FAILED')
    return ok


if __name__ == '__main__':
    sys.exit(0 if main() else 1)
