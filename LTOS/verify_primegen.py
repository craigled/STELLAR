# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""PRIMEGEN in the simulator against Python's primes: -1 lists (> file, read back), the screen layout with the count
line, -c, and the usage line for bad numbers.

    python3 LTOS/verify_primegen.py [-v] [quick]      # quick: not the run to 65535
"""
import os, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import verify_phase0 as V
import verify_phase1 as P1
import verify_phase2 as P2
import verify_phase3 as P3
import build


def primes(a, b):
    s = bytearray([1]) * (b + 1); s[0:2] = b'\0\0'
    for p in range(2, int(b ** 0.5) + 1):
        if s[p]: s[p * p::p] = bytearray(len(s[p * p::p]))
    return [n for n in range(a, b + 1) if s[n]]


def screen(a, b):
    ps = primes(a, b); out = ''
    for k in range(0, len(ps), 10): out += ''.join('%7d' % n for n in ps[k:k + 10]) + '\r\n'
    return out + '%d primes from %d to %d.\r\n' % (len(ps), a, b)


def main():
    ok = True
    quick = 'quick' in sys.argv
    lists = [(1, 2), (1, 3), (1, 100), (2, 2), (90, 97), (1000, 1100), (1, 2000), (4, 4), (65500, 65535)]
    if not quick: lists.append((1, 65535))
    kimg, ksyms = build.kernel()
    mem, syms, boot = build.build(kimg)
    PRG = build.prg('primegen')
    cf, e2k, st = P1.installed_full(mem, 16384)
    def put(m):
        os.makedirs(os.path.join(m, 'BIN'), exist_ok=True)
        open(os.path.join(m, 'BIN', 'PRIMEGEN.PRG'), 'wb').write(PRG)
    img, _ = P2.mac(V.image(cf, 16384), put)
    P1.load_image(cf, img)
    cmds = ['PRIMEGEN -1 %d %d > P%d.OUT' % (a, b, i) for i, (a, b) in enumerate(lists)]
    cmds += ['PRIMEGEN 100', 'PRIMEGEN 30 60', 'PRIMEGEN -c 10000', 'PRIMEGEN', 'PRIMEGEN 1', 'PRIMEGEN 50 40',
             'PRIMEGEN 70000', 'PRIMEGEN 12x', 'PRIMEGEN -z 5']
    b, st, t = P3.session(cf, ''.join(c + '\r' for c in cmds).encode() + b'MON\r', rtc=P3.clock(),
                          cap=40_000_000_000)
    if '-v' in sys.argv: print(t[-3000:])
    _, got = P2.mac(V.image(cf, 16384), lambda m: {f[:-4]: open(os.path.join(m, f), 'rb').read()
                                                   for f in os.listdir(m) if f.endswith('.OUT')})
    e = []
    for i, (a, bb) in enumerate(lists):
        want = b''.join(b'%d\n' % n for n in primes(a, bb))
        if got.get('P%d' % i) != want: e.append('-1 %d %d: got %r' % (a, bb, (got.get('P%d' % i) or b'')[:200]))
    for c, want in [('PRIMEGEN 100', screen(1, 100)), ('PRIMEGEN 30 60', screen(30, 60)),
                    ('PRIMEGEN -c 10000', '1229 primes from 1 to 10000.\r\n')]:
        o = P2.session_out(t, c + '\r').lstrip('\r\n')
        if o != want: e.append('%s: %r, want %r' % (c, o, want))
    for c in ['PRIMEGEN', 'PRIMEGEN 1', 'PRIMEGEN 50 40', 'PRIMEGEN 70000', 'PRIMEGEN 12x', 'PRIMEGEN -z 5']:
        if 'PRIMEGEN [-c]' not in P2.session_out(t, c + '\r'): e.append('%s: %r' % (c, P2.session_out(t, c + '\r')))
    [print('    ' + x) for x in e]
    print('\nPRIMEGEN (%d lists, the screen, -c, 6 bad lines): %s' % (len(lists), 'ALL PASS' if not e else 'FAIL'))
    return not e


if __name__ == '__main__':
    sys.exit(0 if main() else 1)
