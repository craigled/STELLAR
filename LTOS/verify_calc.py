# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""CALC (calc.asm, m64.inc) in the simulator against the same sums done exactly here (fractions): the ones a person types, wrong ones,
and 150 made up.       python3 LTOS/verify_calc.py
"""
import random, re, sys
from fractions import Fraction as F
import webcard as W
M = 10 ** 6; TOP = 2 ** 63 - 1


def six(x):
    """x to six places, a half away from 0"""
    n = abs(x.numerator) * M; q, r = divmod(n, x.denominator); q += 2 * r >= x.denominator
    if q > TOP: raise OverflowError
    return F(-q if x < 0 else q, M)


def work(t):
    """The sum, each step rounded to six places as CALC does"""
    t = t.replace(',', ''); k = re.findall(r'\d+\.?\d*|\.\d+|[-+*/%^()]', t) + ['']; at = [0]
    def nxt(): at[0] += 1; return k[at[0] - 1]
    def atom():
        c = nxt()
        if c == '(': v = add(); assert nxt() == ')'; return v
        return six(F(c))
    def pw():
        v = atom()
        if k[at[0]] == '^':
            nxt(); e = un(); assert e.denominator == 1; r = F(1); b = v
            for _ in range(abs(int(e))): r = six(r * b)
            return six(1 / r) if e < 0 else r
        return v
    def un():
        if k[at[0]] == '-': nxt(); return -un()
        return pw()
    def mul():
        v = un()
        while k[at[0]] in ('*', '/', '%') and k[at[0]]:
            o = nxt(); w = un()
            if o == '*': v = six(v * w)
            elif o == '/': v = six(v / w)
            else: v = v - w * int(v / w)
        return v
    def add():
        v = mul()
        while k[at[0]] in ('+', '-') and k[at[0]]:
            o = nxt(); w = mul(); v = six(v + w if o == '+' else v - w)
        return v
    v = add(); assert at[0] == len(k) - 1; return v


def text(v):
    n = abs(v.numerator) * M // v.denominator; s = '%d.%06d' % divmod(n, M); return ('-' if v < 0 else '') + s.rstrip('0').rstrip('.')


def made(r, deep=0):
    if deep > 2 or r.random() < .3:
        return r.choice([str(r.randint(0, 99)), '%.2f' % r.uniform(0, 200), str(r.randint(100, 99999)), '%.6f' % r.uniform(0, 9)])
    a, b = made(r, deep + 1), made(r, deep + 1); o = r.choice('+-*/%')
    s = '%s%s%s' % (a, o, b)
    return '(%s)' % s if r.random() < .5 else s


def main():
    rep = W.Report('CALC'); r = random.Random(1802)
    sums = ['3*(4+5)', '10/4', '10/3', '2/3', '-2^2', '2^10', '2^-2', '1.5*1.5', '7%3', '-7%3', '7.5%2', '1,500*3', '2^40', '1.05^10', '100-0.1', '((((1))))', '-(3+4)*2', '5--3', '0.1+0.2', '-0.5', '.5/.25', '0.0000005*1']
    sums += [made(r) for _ in range(150)]
    fixed = {'$FF+1': '256', '0x3000': '12288', '-x 12288': '3000', '-x $FFFF+1': '00010000', '-x -1': 'FFFF', '-x 255': '00FF', '3+4=': '7', '"3*(4+5)"': '27', '9000000000000+200000000000': '9200000000000'}
    wrong = ['1/0', '3+', '3*(4', 'abc', '', '3 4', '9999999999999*10', '2^62', '2^0.5', '3)']
    cmds = ['CALC ' + s for s in sums + list(fixed) + wrong] + ['Q']
    got, _ = W.run({'/Q.SH': b'X=$(CALC "3*(4+5)")\necho "X=$X"\nCALC 1/0 || echo failed\nCALC 1+1 && echo good\n'}, cmds)
    bad = []
    for s in sums:
        try: w = text(work(s))
        except (OverflowError, ZeroDivisionError): w = None
        g = got['CALC ' + s]
        if w is None: ok = len(g) == 1 and not re.match(r'-?[\d.]+$', g[0])
        else: ok = g == [w]
        if not ok: bad.append((s, w, g))
    rep('%d sums, as worked out here' % len(sums), not bad, bad[:4])
    bad = [(s, got['CALC ' + s]) for s, w in fixed.items() if got['CALC ' + s] != [w]]; rep('hex, commas, quotes, = at the end, big ones', not bad, bad)
    bad = [(s, got['CALC ' + s]) for s in wrong if re.match(r'-?[\d.$]+$', got['CALC ' + s][0])]; rep('sums that are not right: it says so', not bad, bad)
    rep('in a script: $(CALC "..."), and $?', got['Q'][0] == 'X=27' and got['Q'][2:] == ['failed', '2', 'good'], got['Q'])
    return rep.end()


if __name__ == '__main__': sys.exit(0 if main() else 1)
