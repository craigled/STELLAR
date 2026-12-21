# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""say_gen.py - SAY.PRG's words: saydata.inc (committed; this needs a Mac, for `say` and `afconvert`).

Each phrase is spoken by the Mac (its default voice), made 1-bit as Craig chose from the samples (2026-12-06,
SAY-research ALL-clip-8k.wav): silence trimmed, a low cut at 150 Hz, a little treble lift, then clipped - Q on
where the wave is above zero, off below. One bit a sample, the first in bit 7.

The rate is SAY's own: a bit every 30 machine cycles at 1.79 MHz (14 + 4n with n = 4: see say.asm), 7,457 bits a
second. On another clock SAY picks the n nearest it (-s MHz).

    python3 LTOS/say_gen.py          (then build.py)

A phrase can come from a recording instead of the Mac's voice: LTOS/saywords/HELLO.wav (or .mp3, .m4a, .aiff;
THANK_YOU for THANK YOU) - made on any text-to-speech website - is used in place of `say` when it is there.

    python3 LTOS/say_gen.py --preview a.mp3 [b.wav ...]
        each file made 1-bit as SAY makes it and written beside it as a-Q.wav: what Q would play (nothing else changes)
"""
import math, os, struct, subprocess, sys, tempfile, wave
HERE = os.path.dirname(os.path.abspath(__file__))
RATE = round(1789773 / 8 / 30)            # 7,457 bits a second
PHRASES = ['HELLO', 'YES', 'NO', 'OKAY', 'WORKING', 'AFFIRMATIVE', 'THANK YOU', 'WOULD YOU LIKE TO PLAY A GAME',
           'WARNING', 'RED ALERT', 'FINISHED',
           'DONE', 'BEGIN', 'END', 'ERROR', 'NOT FOUND', 'TRY AGAIN', 'ZERO', 'ONE', 'TWO', 'THREE', 'FOUR', 'FIVE',
           'SIX', 'SEVEN', 'EIGHT', 'NINE', 'WAITING', 'STOPPED', 'PLEASE', 'WAIT', 'GOODBYE']    # (Craig 2026-12-21)
ALIASES = {'OK': 'OKAY'}                   # another name for a phrase's sound (no more bytes)
OVLS = [['ZERO', 'ONE', 'TWO', 'THREE', 'FOUR', 'FIVE', 'SIX', 'SEVEN', 'EIGHT', 'NINE'],          # /LIB/SAY1.OVL
        ['AFFIRMATIVE', 'WOULD YOU LIKE TO PLAY A GAME', 'RED ALERT', 'FINISHED']]               # /LIB/SAY2.OVL
# All the sounds do not fit in a program's room ($3000-$6BFF) or in one part of the install bundle, so SAY.PRG holds
# the rest and these come from /LIB when one of their words is said: SAYn.OVL = SAYSUM (2), n, then its sounds;
# loaded at OVLA (after SAY's variables). In WTAB a sound's length has its OVL's number in its top 2 bits.
SPOKEN = {'WOULD YOU LIKE TO PLAY A GAME': 'Would you like to play a game?', 'WARNING': 'Warning!',
          'RED ALERT': 'Red alert!'}       # how the Mac is asked to say it (a question, a warning)


def load(src):
    """A sound file (anything afconvert reads) as samples at RATE, -1 to 1."""
    d = tempfile.mkdtemp(); w = os.path.join(d, 'w.wav')
    subprocess.run(['afconvert', '-f', 'WAVE', '-d', 'LEI16@%d' % RATE, '-c', '1', src, w], check=True)
    r = open(w, 'rb').read(); os.remove(w); os.rmdir(d)
    k = 12                                               # the data chunk (afconvert may write an extensible header)
    while r[k:k + 4] != b'data': k += 8 + struct.unpack('<I', r[k + 4:k + 8])[0]
    n = struct.unpack('<I', r[k + 4:k + 8])[0] // 2
    x = [v / 32768 for v in struct.unpack('<%dh' % n, r[k + 8:k + 8 + 2 * n])]
    return x


def spoken(text):
    """The Mac's default voice saying text, as samples at RATE."""
    d = tempfile.mkdtemp(); a = os.path.join(d, 'w.aiff')
    subprocess.run(['say', '-o', a, text], check=True)
    x = load(a); os.remove(a); os.rmdir(d)
    return x


def onebit(x):
    """Samples made SAY's bits: silence trimmed, a low cut at 150 Hz, a little treble lift, then clipped."""
    th = 0.02
    i = next(k for k, v in enumerate(x) if abs(v) > th)
    j = len(x) - next(k for k, v in enumerate(reversed(x)) if abs(v) > th)
    x = x[max(0, i - RATE // 50): j + RATE // 50]
    c = math.exp(-2 * math.pi * 150 / RATE); y = []; p = q = 0
    for v in x: q = c * (q + v - p); p = v; y.append(q)
    y = [y[0]] + [y[k] - 0.6 * y[k - 1] for k in range(1, len(y))]
    b = [1 if v >= 0 else 0 for v in y]
    b += [0] * (-len(b) % 8 or (8 if b[-1] else 0))      # ends with Q off, as SAY leaves it (at 3 MHz and up SAY
                                                         # turns Q off a little before the last bit has had its time)
    return bytes(sum(b[k + i] << (7 - i) for i in range(8)) for k in range(0, len(b), 8))


def recording(phrase):
    """LTOS/saywords/PHRASE.* if there is one (spaces as _), else None."""
    for ext in ('wav', 'mp3', 'm4a', 'aiff', 'aif'):
        f = os.path.join(HERE, 'saywords', '%s.%s' % (phrase.replace(' ', '_'), ext))
        if os.path.exists(f): return f
    return None


def bits(phrase):
    f = recording(phrase)
    return onebit(load(f) if f else spoken(SPOKEN.get(phrase, phrase.lower())))


def preview(files):
    """Each file as Q would play it: SAY's bits back into sound (Q on = +, off = -), a -Q.wav beside it."""
    for src in files:
        d = onebit(load(src))
        b = [(v >> (7 - i)) & 1 for v in d for i in range(8)]
        dst = os.path.splitext(src)[0] + '-Q.wav'
        f = wave.open(dst, 'wb'); f.setnchannels(1); f.setsampwidth(2); f.setframerate(RATE)
        f.writeframes(struct.pack('<%dh' % len(b), *[12000 if v else -12000 for v in b])); f.close()
        print('%s -> %s  (%d bytes on the Elf2K, %.2f s)' % (src, dst, len(d), len(d) * 8 / RATE))


def main():
    if sys.argv[1:2] == ['--preview']: return preview(sys.argv[2:])
    data = {p: bits(p) for p in PHRASES}
    order = sorted(PHRASES, key=lambda p: -len(p))       # longest first: RED ALERT before a RED alone
    names = sorted(PHRASES + list(ALIASES), key=lambda p: -len(p))
    bank = {w: k + 1 for k, ws in enumerate(OVLS) for w in ws}
    total = b''.join(data[p] for p in PHRASES)
    ssum = sum(total) & 0xFFFF                           # SAYSUM: an OVL is this SAY's
    where = {}
    for k, ws in enumerate(OVLS):
        blob = bytes([ssum >> 8, ssum & 0xFF, k + 1])
        for w in ws: where[w] = len(blob); blob += data[w]
        open(os.path.join(HERE, 'say%d.ovl' % (k + 1)), 'wb').write(blob)
    out = ['; saydata.inc - made by say_gen.py: do not edit. %d phrases, %d bytes of sound, %d bits a second.'
           % (len(PHRASES) + len(ALIASES), sum(len(d) for d in data.values()), RATE),
           '; WTAB: each phrase - its sound (2), its bytes (2), its name (0 after); longest first; 0, 0 at the end.',
           'SRATE   EQU     %d' % RATE, 'SAYSUM  EQU     0%04XH' % ssum]
    for w in sorted(where, key=lambda w: (bank[w], where[w])):
        out.append('; OVL %d %s, at %d, %d bytes' % (bank[w], w, where[w], len(data[w])))
    out.append('WTAB:')
    for n in names:
        p = ALIASES.get(n, n)
        if p in bank: out.append("        DW      OVLA + %d, %d + %d * 4000H" % (where[p], len(data[p]), bank[p]))
        else: out.append("        DW      SND%d, %d" % (order.index(p), len(data[p])))
        out.append("        DB      '%s',0" % n)
    out.append('        DW      0, 0')
    out.append('; ---- the sounds')
    for k, p in enumerate(order):
        d = data[p]
        if p in bank: continue
        out.append('SND%d:                                   ; %s, %.2f s' % (k, p, len(d) * 8 / RATE))
        for i in range(0, len(d), 16):
            out.append('        DB      ' + ', '.join('0%02XH' % v for v in d[i:i + 16]))
    open(os.path.join(HERE, 'saydata.inc'), 'w').write('\n'.join(out) + '\n')
    for p in PHRASES: print('%-30s %5d bytes  %.2f s%s' % (p, len(data[p]), len(data[p]) * 8 / RATE,
                            '  (' + os.path.basename(recording(p)) + ')' if recording(p) else ''))
    print('in all: %d bytes (SAY.PRG %d, %s)' % (len(total), sum(len(d) for w, d in data.items() if w not in bank),
          ', '.join('SAY%d.OVL %d' % (k + 1, 3 + sum(len(data[w]) for w in ws)) for k, ws in enumerate(OVLS))))


if __name__ == '__main__':
    main()
