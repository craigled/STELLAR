# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""SAY.PRG on a simulated 1802 (verify_play's: every machine cycle counted, Q's edges logged):

  * SAY -s 1.79 HELLO: Q read back at every bit's middle, 30 cycles apart, is HELLO's sound bit for bit, and every
    edge falls on the 30-cycle grid - the byte fetch in the eighth bit's wait costs nothing (4 cycles more once in
    256 bytes, where the count's high byte is looked at);
  * 1.79 MHz is the default (no -s); at 3.58 and 3.00: 62 and 50 cycles a bit, the same bits;
  * every phrase, by its name in any case with punctuation (WOULD YOU LIKE TO PLAY A GAME? / red alert!);
  * two in one line, in turn; a word not known: named, passed over, $? 1; a key stops it between words;
  * SAY -l lists the eleven; SAY alone: the usage, $? 1; -s 0.5: the clock message.

    python3 LTOS/verify_say.py [-v]
"""
import os, re, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import build
import verify_play as VP


def sounds():
    """saydata.inc -> {phrase: bytes}, in the table's order"""
    t = open(os.path.join(HERE, 'saydata.inc')).read()
    out = {}
    for m in re.finditer(r'(?ms)^SND\d+:\s+; (.+?), [\d.]+ s\n(.*?)(?=^SND|\Z)', t):
        out[m.group(1)] = bytes(int(x[:-1], 16) for x in re.findall(r'0[0-9A-F]{2}H', m.group(2)))
    return out


def bits(d):
    return [(b >> (7 - i)) & 1 for b in d for i in range(8)]


def bit_time(j, per, nbytes):
    """When bit j starts, from bit 0: per a bit, and 4 cycles more after each byte whose fetch finds the count's low
    byte 0 but not the count (SPEAK's GHI RC / BZ: once in 256 bytes - 18 us at 1.79 MHz, not heard)"""
    i = j // 8                                          # bit j is in byte i; the bytes before it fetched
    extra = sum(1 for k in range(i) if (nbytes - 1 - k) % 256 == 0 and nbytes - 1 - k)
    return j * per + 4 * extra


def readback(r, n_bits, per, first_one):
    """Q at each bit's middle, the times set by the first rising edge (bit first_one); -> (bits, edges off time)"""
    import bisect
    e = r.edges; nb = n_bits // 8
    t0 = e[0][0] - bit_time(first_one, per, nb)
    starts = {t0 + bit_time(j, per, nb) for j in range(n_bits)}
    off = sum(1 for t, q in e[:-1] if t not in starts) + (e[-1][0] not in starts and e[-1][1] != 0)   # (the last: SPK9's REQ)
    ts = [t for t, _ in e]
    got = []
    for j in range(n_bits):
        k = bisect.bisect_right(ts, t0 + bit_time(j, per, nb) + per // 2)
        got.append(e[k - 1][1] if k else 0)
    return got, off


def main():
    v = '-v' in sys.argv
    prg = build.prg('say')
    snd = sounds()
    ok = True
    def report(label, e):
        nonlocal ok
        print('%s: %s' % (label, 'OK' if not e else 'FAIL')); [print('    ' + x) for x in e[:12]]; ok &= not e
    stat = lambda r: r.mem[0x033F]

    e = [] if len(snd) == 11 else ['saydata.inc: %d phrases' % len(snd)]
    for mhz, per, args in ((1.79, 30, 'HELLO'), (3.58, 62, '-s 3.58 hello'), (3.0, 50, '-s 3.00 Hello.')):
        r = VP.Run(prg, args, mhz=mhz, max_s=5)
        want = bits(snd['HELLO'])
        got, off = readback(r, len(want), per, want.index(1))
        if r.end != 'returned' or stat(r) or r.out: e.append('%s: %s $?=%d %r' % (args, r.end, stat(r), r.out))
        if got != want: e.append('%s: %d of %d bits differ' % (args, sum(a != b for a, b in zip(got, want)), len(want)))
        if off: e.append('%s: %d edges off the %d-cycle grid' % (args, off, per))
        if r.qend: e.append('%s: Q left on' % args)
        if v: print('   %s: %d bits, %d edges, %.3f s' % (args, len(want), len(r.edges), r.edges[-1][0] / r.clk))
    report('HELLO bit for bit at 1.79 MHz (the default: 30 cycles a bit), 3.58 (62) and 3.00 (50); every edge on the grid', e)

    e = []
    for name, d in snd.items():
        said = name.lower().replace('game', 'game?').replace('alert', 'alert!')
        r = VP.Run(prg, '-s 1.79 ' + said, mhz=1.79, max_s=5)
        want = bits(d)
        got, off = readback(r, len(want), 30, want.index(1))
        if r.end != 'returned' or stat(r) or r.out or got != want or off:
            e.append('%s: %s $?=%d %r, %d bits differ, %d off grid' % (said, r.end, stat(r), r.out,
                                                                       sum(a != b for a, b in zip(got, want)), off))
    report('all eleven phrases, any case, ? and ! ignored', e)

    e = []
    r = VP.Run(prg, '-s 1.79 red alert warning', mhz=1.79, max_s=8)
    rises = lambda d: sum(1 for a, b in zip([0] + bits(d), bits(d)) if b and not a)
    n = sum(1 for _, q in r.edges if q)
    if stat(r) or r.out or n != rises(snd['RED ALERT']) + rises(snd['WARNING']):
        e.append('RED ALERT WARNING: $?=%d %r, %d rises (want %d)' % (stat(r), r.out, n,
                                                                        rises(snd['RED ALERT']) + rises(snd['WARNING'])))
    r = VP.Run(prg, '-s 1.79 hello banana yes', mhz=1.79, max_s=8)
    n = sum(1 for _, q in r.edges if q)
    if stat(r) != 1 or 'SAY: no word BANANA' not in r.out or n != rises(snd['HELLO']) + rises(snd['YES']):
        e.append('hello banana yes: $?=%d %r, %d rises' % (stat(r), r.out, n))
    r = VP.Run(prg, '-s 1.79 hello yes no', mhz=1.79, max_s=8, key_at=0.1)
    n = sum(1 for _, q in r.edges if q)
    if n != rises(snd['HELLO']) or r.qend: e.append('a key: %d rises (want HELLO\'s %d)' % (n, rises(snd['HELLO'])))
    report('two in turn; a word not known named and passed over ($? 1); a key stops it after the word', e)

    e = []
    r = VP.Run(prg, '-l', max_s=2)
    lines = [x.strip() for x in r.out.split('\r\n') if x.strip()]
    if sorted(lines) != sorted(snd) or stat(r): e.append('-l: %r' % r.out)
    r = VP.Run(prg, '', max_s=2)
    if 'SAY word' not in r.out or stat(r) != 1: e.append('usage: %r %d' % (r.out, stat(r)))
    r = VP.Run(prg, '-s 0.5 hello', max_s=2)
    if 'SAY -s MHz' not in r.out or stat(r) != 1 or r.edges: e.append('-s 0.5: %r' % r.out)
    report('-l lists the eleven; SAY alone: the usage ($? 1); -s 0.5: the clock message ($? 1)', e)

    print('\nSAY: %s' % ('ALL PASS' if ok else 'FAIL'))
    return ok


if __name__ == '__main__':
    sys.exit(0 if main() else 1)
