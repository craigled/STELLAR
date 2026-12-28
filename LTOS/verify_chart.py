# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""CHART (chart.asm) in the simulator against the same bars and lines drawn here.       python3 LTOS/verify_chart.py

  bars    each bar's length and its number, minus numbers, a heading, quotes, ; and tabs, spaces, lines with no number, -c, -n
  line    -l: few points (joined), many (averaged), one, all the same
  other   > a file (#), a pipe, a terminal (reverse video); no numbers, no file, too many lines
"""
import math, random, sys
import webcard as W
HALF = lambda a, b: (2 * a + b) // (2 * b)                       # a / b, a half up


def mic(t): s = -1 if t[0] == '-' else 1; a, _, b = t.lstrip('+-').partition('.'); return s * (int(a or 0) * 10 ** 6 + int((b + '000000')[:6]))
def num(n): s = '%d.%06d' % divmod(abs(n), 10 ** 6); return ('-' if n < 0 else '') + s.rstrip('0').rstrip('.')


def bars(rows, head='', out=0):
    """rows: [(name, number as text)] -> the lines CHART puts in a file"""
    v = [mic(t) for _, t in rows]; lo, hi = min(v + [0]), max(v + [0]); span = hi - lo or 1; z = HALF(-lo * 50, span); o = [head] if head else []
    for (n, _), x in zip(rows, v):
        b = HALF(abs(x) * 50, span) or (x != 0)
        o.append(n[:12].ljust(13) + num(x).rjust(11) + ' ' + ((' ' * max(0, z - b) + '#' * b + '|') if x < 0 else ' ' * z + '|' + '#' * b))
    return o + (['(lines with no number there, left out: %d)' % out] if out else [])


def line(rows, head=''):
    v = [mic(t) for _, t in rows]; lo, hi = min(v), max(v); span = hi - lo or 1; p = [HALF((x - lo) * 255, span) for x in v]; n = len(p); g = {}
    if n <= 64:
        st = 8 if n == 1 else min(8, 63 // (n - 1))
        for i, y in enumerate(p):
            g[i * st] = (y >> 4, '*')
            if i < n - 1:
                d = abs(p[i + 1] - y) * 256 // st * (1 if p[i + 1] >= y else -1)
                for k in range(1, st): g[i * st + k] = ((y * 256 + d * k) >> 12, '.')
    else:
        i = e = 0
        for c in range(64):
            t = k = 0
            while True:
                t += p[i]; k += 1; i += 1; e += 64
                if e >= n: e -= n; break
            g[c] = (t // k >> 4, '*')
    o = [head] if head else []; w = max(g) + 1
    for y in range(15, -1, -1):
        r = ''.join(g[c][1] if c in g and g[c][0] == y else ' ' for c in range(64)).rstrip()
        o.append((num(hi) if y == 15 else num(lo) if y == 0 else '').rjust(11) + ' | ' + r)
    o.append(' ' * 11 + ' +-' + '-' * w)
    a, z = rows[0][0][:12], rows[-1][0][:12]
    o.append(' ' * 14 + (a if n == 1 else a + ' ' * max(1, w - len(a) - len(z)) + z)); return o


def main():
    rep = W.Report('CHART'); r = random.Random(5)
    csv = lambda rows: W.lines(*('%s,%s' % x for x in rows))
    A = [('n%d' % i, '%.2f' % r.uniform(-50, 200)) for i in range(20)]; B = [('w%d' % i, '%.3f' % (20 + 10 * math.sin(i / 20))) for i in range(200)]
    C = [('p%d' % i, str(r.randint(0, 1000))) for i in range(12)]; D = [('q%d' % i, str(r.randint(-9, 9))) for i in range(64)]
    E = [('x', '7')]; F = [('x', '7'), ('y', '7')]; G = [('g%d' % i, str(i)) for i in range(450)]; I = [('t%d' % i, str(r.randint(0, 9999))) for i in range(65)]
    files = {'/A.CSV': csv(A), '/B.CSV': csv(B), '/C.CSV': csv(C), '/D.CSV': csv(D), '/E.CSV': csv(E), '/F.CSV': csv(F), '/G.CSV': csv(G), '/I.CSV': csv(I), '/J.CSV': csv(G + [('z', '1')]),
             '/S.CSV': W.lines('Sales', 'Month,Sales,Cost', 'Jan,120,80', '"March, ""late""", 210 ,-90', 'April,0,100', 'Jun,n/a,3', 'A very long name here,"1,500.25",7', '', 'Aug,15%'),
             '/T.TXT': b'a;1;5\n b b ; 2 ;6\n', '/U.TXT': b'a\t1\nb\t+2.5', '/V.TXT': W.lines('   12 apples', '    3 pears', '140 figs'), '/N.TXT': b'hello\r\n', '/O.TXT': b'', '/P.TXT': W.lines('3', '1', '4')}
    S = [('Jan', '120'), ('March, "late"', '210'), ('April', '0'), ('A very long name here', '1500.25'), ('Aug', '15')]
    T = {}                                                       # what is typed -> what it should draw
    for k, v in (('A', A), ('C', C), ('F', F), ('G', G)): T['CHART %s.CSV' % k] = bars(v)
    for k, v in (('A', A), ('B', B), ('C', C), ('D', D), ('E', E), ('F', F), ('G', G), ('I', I)): T['CHART -l %s.CSV' % k] = line(v)
    T['CHART S.CSV'] = bars(S, 'Sales', 1); T['CHART -L S.CSV'] = line(S, 'Sales') + ['(lines with no number there, left out: 1)']
    T['CHART -c 3 S.CSV'] = bars([('Jan', '80'), (S[1][0], '-90'), ('April', '100'), ('Jun', '3'), (S[3][0], '7')], 'Cost', 1)
    T['CHART -n 3 -c 2 S.CSV'] = bars([('80', '120'), ('-90', '210'), ('100', '0'), ('7', '1500.25'), ('', '15')], 'Sales', 1)
    T['CHART T.TXT'] = bars([('a', '1'), ('b b', '2')]); T['CHART -c 3 T.TXT'] = bars([('a', '5'), ('b b', '6')]); T['CHART U.TXT'] = bars([('a', '1'), ('b', '2.5')])
    T['CHART V.TXT'] = bars([('apples', '12'), ('pears', '3'), ('figs', '140')]); T['CHART P.TXT'] = bars([('', '3'), ('', '1'), ('', '4')])
    said = {'CHART': 'Usage', 'CHART -c 99 A.CSV': 'Usage', 'CHART -x A.CSV': 'Usage', 'CHART N.TXT': 'no numbers', 'CHART O.TXT': 'no numbers', 'CHART NOPE.X': 'no file', 'CHART /BIN': 'no file', 'CHART J.CSV': '450'}
    c = [x for k, t in enumerate(T) for x in ('%s > O%d' % (t, k), 'TYPE O%d' % k)] + list(said) + ['CHART C.CSV', 'CHART C.CSV | TYPE', 'CHART N.TXT > O0', 'TYPE O0 ']
    got, after = W.run(files, c)
    def file(k): return [l.rstrip() for l in (after.read('/O%d' % k) or b'').decode().replace('\r', '').split('\n')[:-1]]
    bad = [(t, [x for x in zip(file(k), T[t]) if x[0] != x[1].rstrip()][:3], len(file(k)), len(T[t])) for k, t in enumerate(T) if file(k) != [l.rstrip() for l in T[t]]]
    rep('%d charts, line for line' % len(T), not bad, bad[:3])
    bad = [(s, got[s]) for s, w in said.items() if w not in ' '.join(got[s])]; rep('what it says when it cannot', not bad, bad)
    rep('a chart that failed leaves > FILE as it was', file(0) == [l.rstrip() for l in list(T.values())[0]])
    b = bars(C); rep('| TYPE', got['CHART C.CSV | TYPE'] == b, got['CHART C.CSV | TYPE'])
    rv = [l.replace('\x1b[7m', '<').replace('\x1b[0m', '>') for l in got['CHART C.CSV']]
    rep('on the screen: reverse video, the same lengths', [len(l.split('<')[1].split('>')[0]) if '<' in l else 0 for l in rv] == [l.count('#') for l in b], rv)
    return rep.end()


if __name__ == '__main__': sys.exit(0 if main() else 1)
