# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""LTWRITER typed in as a person types: a key at a time, 5 to 9 a second, on through the word wraps - so keys come
while a wrap reads LTWRITE7.OVL from the card. (2026-12-28: Craig's journal froze at "Writing ..." - a key that came
between the overlay's two sectors went into RF.1, the address the next one is read to, and it was read over
LTWRITER's own code. The other tests type faster than LTWRITER reads, or wait for it.)

(Much faster than 9 a second, on and on, its ring of 128 keys fills
and keys are lost: that is not tested.)

Six journals side by side, each at its own speed, saved with ^O and left with ^X: every one written, and the file what was
typed, broken as WCHAR breaks it (verify_ltwriter.py's wrap_typed).

    python3 LTOS/verify_ltwtype.py [a card image to try instead of this build's]
"""
import os, random, sys
from concurrent.futures import ThreadPoolExecutor
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import webcard as W
from verify_ltwriter import wrap_typed

WORDS = ('today I went down to the shop and then we walked by the river because the weather was fine; my friend said it would '
         'rain later, but it did not. a good day and a quiet evening after all').split()


def journal(seed, n):
    r = random.Random(seed); t = ''
    while len(t) < n: t += r.choice(WORDS) + ('\r\r' if r.randrange(40) == 0 else ' ')
    return t.strip() + '.'


def main():
    img = sys.argv[1] if len(sys.argv) > 1 else W.base()
    R = W.Report('LTWRITER typed at a person\'s speed')
    def one(k):
        t = journal(k, 2600); gap = (0.112, 0.12, 0.131, 0.143, 0.16, 0.19)[k]
        st = [('LTOS> ', 'LTWRITER /JRN%d.TXT\r' % k), (' LTWRITER ', ''), ('@3', '')] + [('@%.3f' % gap, c) for c in t] \
            + [('@5', '\x0f'), ('Wrote ', '', 60), ('@1', '\x18'), ('LTOS> ', '')]
        try: _, card = W.steps({}, st, img=img)
        except RuntimeError as e: return k, gap, 'stuck: ' + str(e)[-160:]
        got, want = card.read('/JRN%d.TXT' % k), wrap_typed(t.replace('\r', '\n'), 72)
        if got is None: return k, gap, 'no file'
        got = got.rstrip(b'\n'); want = want.rstrip(b'\n')
        if got == want: return k, gap, ''
        i = next((i for i, (a, b) in enumerate(zip(got, want)) if a != b), min(len(got), len(want)))
        return k, gap, '%d bytes for %d; at %d: %r, not %r' % (len(got), len(want), i, got[i - 20:i + 40], want[i - 20:i + 40])
    with ThreadPoolExecutor(6) as ex:
        for k, gap, e in ex.map(one, range(6)):
            R('journal %d, %.1f keys a second: written whole' % (k + 1, 1 / gap), not e, e)
    return R.end()


if __name__ == '__main__':
    sys.exit(0 if main() else 1)
