# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""/SRC's LTOS commands in Tiny C (CAT CLS DATE ECHO POS SLEEP TIME TIMER TYPE) and FRIENDS.C: compiled on the simulated Elf2K by
CC and ASM - the same .PRG, byte for byte, as the Mac's tsn makes - and run beside LTOS's own.       python3 LTOS/verify_srccmd.py
"""
import re, sys
import webcard as W, build
N = 'CAT CLS DATE ECHO POS SLEEP TIME TIMER TYPE FRIENDS'.split()


def main():
    rep = W.Report('/SRC\'s commands in C'); src = {n: s for n, s in build.srcfiles()}
    got, card = W.run({'/SRC/%s.C' % n: src[n.ljust(8).encode() + b'C  '] for n in N}, ['CD /SRC'] + [c + n for n in N for c in ('CC ', 'ASM ')])
    prg = {n: card.read('/SRC/%s.PRG' % n) for n in N}; bad = [(n, got['CC ' + n], got['ASM ' + n]) for n in N if prg[n] != build.c_prg(n.lower())]
    rep('CC and ASM on the card make the same as the Mac: %s' % ' '.join(N), not bad, bad)
    long = W.lines(*['line %d' % i for i in range(1, 20)], 'w' * 200, *['line %d' % i for i in range(20, 60)])
    files = {'/A.TXT': W.lines('one', 'two  "x"', ''), '/B.TXT': b'three', '/L.TXT': long}; files.update({'/SRC/%s.PRG' % n: prg[n] for n in N if prg[n]})
    same = ['ECHO', 'ECHO hi', 'ECHO  hi   there ', 'ECHO "a   b"  c', "ECHO 'it is' \"x  y\"z", 'ECHO -nx y', 'ECHO - n', 'CAT /A.TXT', 'CAT /A.TXT /A.TXT', 'TYPE /A.TXT', 'TYPE /L.TXT', 'DATE']
    e = [(c, c, '/BIN/' + c) for c in same]                        # each here, then the one in /BIN
    g, after = W.run(files, ['CD /SRC'] + [x for _, a, b in e for x in (a, b)])
    bad = [(c, g[a][:4], g[b][:4]) for c, a, b in e if g[a] != g[b]]; rep('%d command lines: the same as LTOS\'s own' % len(e), not bad, bad[:3])
    bad = []
    for c in ('CLS > /X.TXT', 'POS 80 24 > /X.TXT'):
        g, after = W.run(files, ['CD /SRC', c, '/BIN/' + c.replace('/X', '/Y')]); bad += [] if after.read('/X.TXT') == after.read('/Y.TXT') and after.read('/X.TXT') else [(c, after.read('/X.TXT'), after.read('/Y.TXT'))]
    rep('CLS and POS: the same codes', not bad, bad)
    sh = {'/SRC/T.SH': b'CAT /A.TXT /B.TXT > /C.TXT\n/BIN/CAT /A.TXT /B.TXT > /E.TXT\nTYPE /L.TXT > /D.TXT\nCAT NOPE || echo no1\nTYPE /NOPE || echo no2\nTIME 25:00 || echo no3\nDATE 2027-02-29 || echo no4\n'}
    g, after = W.run(dict(files, **sh), ['CD /SRC', 'T']); lf = lambda b: b.replace(b'\r', b'')
    rep('CAT and TYPE into a file; $? when it fails', after.read('/C.TXT') == after.read('/E.TXT') and lf(after.read('/C.TXT')) == lf(files['/A.TXT'] + files['/B.TXT']) and lf(after.read('/D.TXT') or b'') == lf(long) and [x for x in g['T'] if x[:2] == 'no'] == ['no1', 'no2', 'no3', 'no4'], (g['T'], after.read('/C.TXT'), after.read('/E.TXT')))
    want = {'TIME 14:30': '14:30:00', 'TIME 0:05:09': '00:05:09', 'TIME 12:01': '12:01:00', 'TIME 23:59:59': '23:59:59', 'DATE 2028-02-29': 'Tuesday 2028-02-29', 'DATE 2000-1-1': 'Saturday 2000-01-01', 'DATE 2099-12-31': 'Thursday 2099-12-31', 'DATE 2026-12-27': 'Sunday 2026-12-27'}
    bad = []
    for b in ('00', '02', '04', '06'):                            # the clock's four ways: set by one, shown by the other
        cm = ['CD /SRC']; k = 0
        for c in want: k += 1; cm += [c, '/BIN/%s%s' % (c[:4], ' ' * k)]
        g, _ = W.run(files, cm, env={'WEBRUN_CLOCK': b}); k = 0
        for c, w in want.items():
            k += 1; bad += [] if g[c] == [w] == g['/BIN/%s%s' % (c[:4], ' ' * k)] else [(b, c, g[c], g['/BIN/%s%s' % (c[:4], ' ' * k)])]
    rep('TIME and DATE set the clock (BCD or binary, 12 or 24 hours)', not bad, bad[:4])
    t, _ = W.steps(files, [('LTOS> ', 'CD /SRC\r'), ('> ', 'SLEEP 3; TIME\r'), ('> ', 'SLEEP 3\r'), ('> ', 'SLEEP 60\r'), ('@1', '\x1b'), ('> ', '')], env={'WEBSTEPS_CLOCK': '10:00:00'})
    rep('SLEEP: goes on after its time; Esc stops it', t.count('LTOS /SRC> ') >= 4, t[-300:])
    return rep.end()


if __name__ == '__main__': sys.exit(0 if main() else 1)
