# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""SEQ (seq.asm) in the simulator against Python's range.       python3 LTOS/verify_seq.py
"""
import sys
import webcard as W


def want(a):
    wide = a[0] == '-w'; n = [int(x) for x in a[wide:]]
    f, s, l = (1, 1, n[0]) if len(n) == 1 else (n[0], 1, n[1]) if len(n) == 2 else n
    o = list(range(f, l + (1 if s > 0 else -1), s)); w = max(len(str(f)), len(str(l))) if wide else 0
    return [('-' if x < 0 else '') + str(abs(x)).zfill(w - (x < 0)) for x in o]


def main():
    rep = W.Report('SEQ')
    good = ['1', '5', '10', '3 6', '10 -3 0', '-2 2', '5 1', '0 25 100', '-w 8 11', '-w -5 5 10', '-w 95 105', '32765 32767', '-32767 -1 -32768', '32000 700 32767', '7 7']
    wrong = ['', '32768', '-32769 1', '1 0 5', '-x 5', '1 2 3 4', 'abc', '5x']
    got, _ = W.run({'/L.SH': b'for N in $(SEQ 1 4); do echo item $N; done\nSEQ 1 0 5 || echo failed\nSEQ 3 > /S.TXT\nCAT /S.TXT\n'}, ['SEQ ' + s for s in good + wrong] + ['L'])
    bad = [(s, got['SEQ ' + s]) for s in good if got['SEQ ' + s] != want(s.split())]; rep('%d runs of numbers' % len(good), not bad, bad)
    bad = [(s, got['SEQ ' + s]) for s in wrong if len(got['SEQ ' + s]) < 1 or got['SEQ ' + s][0].strip('-').isdigit()]; rep('wrong ones: it says so', not bad, bad)
    rep('in a script: for N in $(SEQ 1 4), $?, >', got['L'][:4] == ['item %d' % i for i in range(1, 5)] and got['L'][-4:] == ['failed', '1', '2', '3'], got['L'])
    return rep.end()


if __name__ == '__main__': sys.exit(0 if main() else 1)
