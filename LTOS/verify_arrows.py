# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""NANO and LTWRITER in the simulator: arrow keys sent as a terminal sends them, ESC [ A back to back at 19200 baud, to
a UART that holds one character (Craig 2026-12-23: [A and [B put into the text, from screen and picocom on Linux).

  * 60 arrows 200 ms apart, 33 ms apart (a key held down), and 3 in a row back to back: the file as it was;
  * the 200 ms ones all taken: Alt-C says where the cursor must be;
  * Home, End, Page Up and Down, Shift + arrows likewise, 33 ms apart; typing "ABCD[A~6~" at a hand's speed: all of it typed.

    python3 LTOS/verify_arrows.py [nano] [ltwriter]
"""
import multiprocessing, os, re, sys, time
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import verify_phase0 as V
import verify_phase1 as P1
import verify_phase2 as P2
import verify_phase3 as P3
import verify_phase5 as P5
import build
MS = V.UART.PER * 19200 / 10 / 1000                            # instructions a millisecond
LINES = [b'Line %02d of the arrow test, some words here' % k for k in range(1, 13)]
TEXT = b'\n'.join(LINES) + b'\n'
ARROWS = [b'\x1b[' + bytes([c]) for c in b'BBBBBBCCCCCCAAAADDDD' * 3]


def main():
    ok = True
    kimg, ksyms = build.kernel()
    mem, syms, boot = build.build(kimg)
    BASE = V.image(P1.installed_full(mem, 32768)[0], 32768)
    LTW = dict(('%s.%s' % (n[:8].decode().strip(), n[8:].decode()), d) for n, d in build.ltwriter_files())
    def clean(t): return re.sub(r'\x1b\[[0-9;?]*[A-Za-z]', ' ', t)
    def session(prog, keys, gap, then=b'\x13'):
        cf = P1.CV.CF(sectors=32768); P1.load_image(cf, BASE)
        def put(m):
            open(os.path.join(m, 'ARR.TXT'), 'wb').write(TEXT)
            if prog == 'LTWRITER':
                for d in ('BIN', 'LIB'): os.makedirs(os.path.join(m, d), exist_ok=True)
                for n, d in LTW.items(): open(os.path.join(m, 'LIB' if n.endswith('OVL') else 'BIN', n), 'wb').write(d)
        P1.load_image(cf, P2.mac(V.image(cf, 32768), put)[0])
        wait = [b''] * int(3000 * MS / gap)                    # (the screen drawn first; and 12 s to do the last of them, 36 s with whole pages drawn: Alt-C is two bytes, its Esc lost if the editor is still busy)
        b = V.Elf2K(cf, keys=b'', later=[('LTOS> ', prog.encode() + b' ARR.TXT\r'), ('Line 12', wait + keys + wait * (12 if b'\x1b[5~' in keys else 4) + [b'\x1bc'], 'timed', gap),
                                          (', bytes ', then), ('bytes to ARR.TXT', b'\x11'), ('LTOS> ', b'MON\r')])
        b.rtc = P3.clock(); st = b.boot_rom(4_000_000_000); t = clean(b.text())
        _, fl = P2.mac(V.image(cf, 32768), P5.walk)
        m = re.search(r'Line (\d+) col (\d+), bytes', t)
        return st, fl.get('ARR.TXT') or b'', (int(m.group(1)), int(m.group(2))) if m else None, b.u.lost, t
    def check(prog, label, keys, ms, want=TEXT, at=None):
        st, d, pos, lost, t = session(prog, keys, int(ms * MS)); e = []
        if st != 'stop': e.append('the end: %s %r' % (st, t[-200:]))
        if d != want: e.append('the file: %d characters too many; %s' % (len(d) - len(want), [x for x in d.split(b'\n') if x not in want.split(b'\n')][:3]))
        if at and pos != at: e.append('the cursor at %s, not %s' % (pos, at))
        print('\n    '.join(['%s: %s (the UART lost %d characters; cursor at %s): %s' % (prog, label, lost, pos, 'FAIL' if e else 'OK')] + e), flush=True)
        return not e
    LONG = [b'\x1b[H', b'\x1b[F', b'\x1b[1~', b'\x1b[4~', b'\x1b[6~', b'\x1b[5~', b'\x1b[1;2C', b'\x1b[1;2D'] * 5
    jobs = [(p,) + c for p in [a.upper() for a in sys.argv[1:]] or ['NANO', 'LTWRITER'] for c in (
        ('60 arrows, 200 ms apart', ARROWS, 200, TEXT, (7, 7)),
        ('60 arrows, 33 ms apart', ARROWS, 33),
        ('60 arrows, 3 at a time back to back', [b''.join(ARROWS[k:k + 3]) for k in range(0, 60, 3)], 60),
        ('Home End Page Up, Page Down, Shift + arrows, 33 ms apart', LONG, 33),
        ('Page Down held, 33 ms apart', [b'\x1b[6~'] * 40, 33),
        ('typed, 150 ms apart: ABCD[A~6~', [bytes([c]) for c in b'ABCD[A~6~'], 150, b'ABCD[A~6~' + TEXT))]
    kids = []                                                   # each in its own process, 4 at a time
    for job in jobs:
        while len([k for k in kids if k.exitcode is None]) >= 4: time.sleep(0.5)
        k = multiprocessing.get_context('fork').Process(target=lambda j=job: sys.exit(0 if check(*j) else 1)); k.start(); kids.append(k)
    for k in kids: k.join()
    ok = all(k.exitcode == 0 for k in kids)
    return ok


if __name__ == '__main__': sys.exit(0 if main() else 1)
