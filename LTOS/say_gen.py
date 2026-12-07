# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""say_gen.py - SAY.PRG's words: saydata.inc (committed; this needs a Mac, for `say` and `afconvert`).

Each phrase is spoken by the Mac (its default voice), made 1-bit as Craig chose from the samples (2026-12-06,
SAY-research ALL-clip-8k.wav): silence trimmed, a low cut at 150 Hz, a little treble lift, then clipped - Q on
where the wave is above zero, off below. One bit a sample, the first in bit 7.

The rate is SAY's own: a bit every 30 machine cycles at 1.79 MHz (14 + 4n with n = 4: see say.asm), 7,457 bits a
second. On another clock SAY picks the n nearest it (-s MHz).

    python3 LTOS/say_gen.py          (then build.py)
"""
import math, os, struct, subprocess, sys, tempfile, wave
HERE = os.path.dirname(os.path.abspath(__file__))
RATE = round(1789773 / 8 / 30)            # 7,457 bits a second
PHRASES = ['HELLO', 'YES', 'NO', 'OKAY', 'WORKING', 'AFFIRMATIVE', 'THANK YOU', 'WOULD YOU LIKE TO PLAY A GAME',
           'WARNING', 'RED ALERT', 'FINISHED']
SPOKEN = {'WOULD YOU LIKE TO PLAY A GAME': 'Would you like to play a game?', 'WARNING': 'Warning!',
          'RED ALERT': 'Red alert!'}       # how the Mac is asked to say it (a question, a warning)


def bits(text):
    d = tempfile.mkdtemp()
    a, w = os.path.join(d, 'w.aiff'), os.path.join(d, 'w.wav')
    subprocess.run(['say', '-o', a, text], check=True)
    subprocess.run(['afconvert', '-f', 'WAVE', '-d', 'LEI16@%d' % RATE, '-c', '1', a, w], check=True)
    f = wave.open(w); n = f.getnframes(); x = [v / 32768 for v in struct.unpack('<%dh' % n, f.readframes(n))]; f.close()
    for p in (a, w): os.remove(p)
    os.rmdir(d)
    th = 0.02
    i = next(k for k, v in enumerate(x) if abs(v) > th)
    j = len(x) - next(k for k, v in enumerate(reversed(x)) if abs(v) > th)
    x = x[max(0, i - RATE // 50): j + RATE // 50]
    c = math.exp(-2 * math.pi * 150 / RATE); y = []; p = q = 0
    for v in x: q = c * (q + v - p); p = v; y.append(q)
    y = [y[0]] + [y[k] - 0.6 * y[k - 1] for k in range(1, len(y))]
    b = [1 if v >= 0 else 0 for v in y]
    b += [b[-1]] * (-len(b) % 8)                         # (the last byte filled out with the last bit: no click)
    return bytes(sum(b[k + i] << (7 - i) for i in range(8)) for k in range(0, len(b), 8))


def main():
    data = {p: bits(SPOKEN.get(p, p.lower())) for p in PHRASES}
    order = sorted(PHRASES, key=lambda p: -len(p))       # longest first: RED ALERT before a RED alone
    out = ['; saydata.inc - made by say_gen.py: do not edit. %d phrases, %d bytes of sound, %d bits a second.'
           % (len(PHRASES), sum(len(d) for d in data.values()), RATE),
           '; WTAB: each phrase - its sound (2), its bytes (2), its name (0 after); longest first; 0, 0 at the end.',
           'SRATE   EQU     %d' % RATE, 'WTAB:']
    for k, p in enumerate(order):
        out.append("        DW      SND%d, %d" % (k, len(data[p])))
        out.append("        DB      '%s',0" % p)
    out.append('        DW      0, 0')
    out.append('; ---- the sounds')
    for k, p in enumerate(order):
        d = data[p]
        out.append('SND%d:                                   ; %s, %.2f s' % (k, p, len(d) * 8 / RATE))
        for i in range(0, len(d), 16):
            out.append('        DB      ' + ', '.join('0%02XH' % v for v in d[i:i + 16]))
    open(os.path.join(HERE, 'saydata.inc'), 'w').write('\n'.join(out) + '\n')
    for p in PHRASES: print('%-30s %5d bytes  %.2f s' % (p, len(data[p]), len(data[p]) * 8 / RATE))
    print('in all: %d bytes' % sum(len(d) for d in data.values()))


if __name__ == '__main__':
    main()
