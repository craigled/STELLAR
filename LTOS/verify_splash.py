# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""SPLASH.PRG (src/SPLASH.C, Tiny C) in the simulator, counting machine cycles (2 an instruction, 3 for $Cx) at
1.79 MHz (223,722 a second) and at 3 MHz, with a DS12887 whose seconds go by those cycles. Every byte sent
to the screen is stamped with its time; a small VT100 (24 x 80) draws the screens as they were.
Checked: the welcome on line 3; each group's heading on line 5 and its names (from SPLASH.DEF) on lines 6 on, 0.3 s apart; 2 s after
the last one the list is rubbed out; MORE ON THE WAY!, 3 s, a clear screen, the prompt; the clock never written to;
about the same with no clock, or a stopped one; Esc skips the rest; SPLASH.DEF written other ways, missing, too big, or with no headings.

    python3 LTOS/verify_splash.py [-v] [-s]      (-s: print every screen)
"""
import concurrent.futures, os, re, sys, types
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import verify_phase0 as V
import verify_phase1 as P1
import verify_phase2 as P2
import build

CPS = 1_789_773 // 8                 # machine cycles a second at 1.79 MHz
CPS3 = 375_000                        # ... at 3 MHz
def groups_of(text):
    """SPLASH.DEF -> [(heading, [names])]"""
    g = []
    for ln in text.split('\r\n'):
        if ln[:2] == 'H:': g.append((ln[2:], []))
        elif ln[:2] == 'L:': g[-1][1].append(ln[2:])
    return g


GROUPS = groups_of(build.splash_def().decode())
WELCOME = 'Welcome to the 1802 Stellar LTOS System!'


class Clock:
    """The DS12887's time, by the machine's own cycles; stopped: its second never changes."""
    def __init__(s, m, present=True, cps=CPS, stopped=False, start=0.4):
        s.m, s.present, s.cps, s.stopped, s.start, s.writes = m, present, cps, stopped, start, []
    def rd(s, r):
        if not s.present: return 0xFF
        if r == 0x0B: return 0x02                        # BCD, 24 hours
        if r == 0:
            t = 57 if s.stopped else int(57 + s.start + s.m.cyc / s.cps) % 60
            return t // 10 * 16 + t % 10
        return {2: 0x41, 4: 0x07, 7: 0x24, 8: 0x12, 9: 0x26}.get(r, 0)
    def wr(s, r, v): s.writes.append((r, v))             # (SPLASH never writes to it)


class Out(bytearray):
    """The UART's output, each byte stamped with the machine cycle it went at."""
    def __init__(s, m): super().__init__(); s.m = m; s.t = []
    def append(s, b): super().append(b); s.t.append(s.m.cyc)


class Screen:
    """Enough VT100 for SPLASH: CUP, ED (0 / 2), SGR (ignored), text."""
    def __init__(s): s.g = [[' '] * 80 for _ in range(24)]; s.r = s.c = 0
    def feed(s, data):
        for m in re.finditer(r'\x1b\[([0-9;?]*)([A-Za-z])|([^\x1b])', data, re.S):
            if m.group(3) is not None:
                ch = m.group(3)
                if ch == '\r': s.c = 0
                elif ch == '\n': s.r = min(23, s.r + 1)
                else:
                    if s.c < 80: s.g[s.r][s.c] = ch
                    s.c += 1
                continue
            a, f = m.group(1), m.group(2)
            p = [int(x) if x else 0 for x in a.split(';')] if a and '?' not in a else []
            if f == 'H':
                s.r = (p[0] if p and p[0] else 1) - 1; s.c = (p[1] if len(p) > 1 and p[1] else 1) - 1
            elif f == 'B': s.r = min(23, s.r + 1)
            elif f == 'J':
                n = p[0] if p else 0
                if n == 2: s.g = [[' '] * 80 for _ in range(24)]
                elif n == 0:
                    s.g[s.r][s.c:] = [' '] * (80 - s.c)
                    for r in range(s.r + 1, 24): s.g[r] = [' '] * 80
            elif f == 'K' and not p:
                s.g[s.r][s.c:] = [' '] * (80 - s.c)
    def lines(s): return [''.join(r).rstrip() for r in s.g]
    def show(s): return '\n'.join('%2d|%s' % (i + 1, l) for i, l in enumerate(s.lines()))


def card():
    kimg, _ = build.kernel()
    mem, _, _ = build.build(kimg)
    n = 16384
    cf, e2k, st = P1.installed(mem, n)
    def put(m):
        os.makedirs(os.path.join(m, 'BIN'), exist_ok=True)
        open(os.path.join(m, 'BIN', 'SPLASH.PRG'), 'wb').write(build.c_prg('splash'))
    img, _ = P2.mac(V.image(cf, n), put)
    return cf, with_def(cf, img, build.splash_def())


def with_def(cf, img, data):
    """The card with this /BIN/SPLASH.DEF (None: without one)."""
    def put(m):
        p = os.path.join(m, 'BIN', 'SPLASH.DEF')
        if data is None:
            if os.path.exists(p): os.remove(p)
        else: open(p, 'wb').write(data)
    P1.load_image(cf, P2.mac(img, put)[0])
    return V.image(cf, 16384)


def run(cf, base, present=True, esc_at=None, cmd='SPLASH', key=0x1B, cps=CPS, stopped=False):
    """SPLASH on a fresh boot -> (machine, clock, the output after the command, its stamps)."""
    P1.load_image(cf, base)
    b = V.Elf2K(cf, keys=b'', later=[('LTOS> ', cmd.encode() + b'\r'), ('LTOS> ', b'MON\r')])
    b.cyc = 0
    b.u.out = Out(b)
    c = b.c; step0 = c.step
    def step():
        op = c.M[c.R[c.P]]
        r = step0(); b.cyc += 3 if op >> 4 == 0xC else 2
        if esc_at is not None and b.cyc >= esc_at[0] and not esc_at[1]: b.u.q.append(key); esc_at[1] = True
        return r
    c.step = step
    ck = Clock(b, present, cps, stopped)
    b.rtc = ck.rd; b.rtcw = ck.wr
    if esc_at is not None: esc_at = [esc_at, False]
    s = b.boot_rom(2_000_000_000)
    out = bytes(b.u.out).decode('latin1'); k0 = out.index(cmd + '\r') + len(cmd) + 1; i = out.find('\x1b[2J', k0)
    if i < 0: i = k0      # (after the echo)
    j = out.index('LTOS> ', i)
    return s, ck, out[i:j], b.u.out.t[i:j], b


def frames(data, ts, cps=CPS):
    """Split the output into bursts (bytes less than 1/100 s apart): [(start s, screen lines after it, bytes, end s)]."""
    scr = Screen(); res = []; k = 0
    while k < len(data):
        e = k
        while e + 1 < len(data) and ts[e + 1] - ts[e] < cps / 100: e += 1
        scr.feed(data[k:e + 1]); res.append((ts[k] / cps, scr.lines()[:], data[k:e + 1], ts[e] / cps))
        k = e + 1
    return res, scr


def check(fr, final, slack=0.0, groups=None):
    # Each wait is timed from the end of the burst before it; a tick (1/64 s) either way is allowed, since the clock's
    # one flag bit may already be set when a wait starts.
    """Bursts: the welcome; for each group its heading at column 28 (2 s after the welcome or the last name - the old
    list rubbed out and its heading put in the left list, column 3 from line 5, in the same burst), then its names
    0.3 s apart at column 30; 2 s after the last group MORE ON THE WAY! beside the whole left list, 3 s, clear."""
    groups = groups or GROUPS; e = []
    def has(lines, row, col, text): return lines[row - 1][col - 1:col - 1 + len(text)] == text
    if len(fr) < 2: return ['too few screens: %d' % len(fr)]
    L = fr[0][1]
    if not has(L, 3, 21, WELCOME) or any(l for i, l in enumerate(L) if i != 2): e.append('first screen: %r' % L[:6])
    k = 1; t = fr[0][3]
    for g, (h, names) in enumerate(groups):
        if k + len(names) >= len(fr): e.append('ran out at %s' % h); return e
        tm, L = fr[k][:2]
        if abs(tm - t - 2.0) > 0.02 + 1 / 64 + slack: e.append('%s after %.3f s (want 2)' % (h, tm - t))
        left = [groups[i][0][:24] for i in range(g)]
        want = [''] * 24; want[2] = ' ' * 20 + WELCOME
        for i, x in enumerate(left): want[4 + i] = '  ' + x
        want[4] = (want[4] or '').ljust(27) + h
        if [l.rstrip() for l in L] != want: e.append('%s heading screen: %r' % (h, L[:12]))
        t = fr[k][3]; k += 1                  # (the names timed from the heading, at the end of the rub-out burst)
        for i, n in enumerate(names):
            tm, L = fr[k][:2]
            if abs(tm - t - 0.3) > 0.01 + 1 / 64 + slack: e.append('%s %s after %.3f s (want 0.3)' % (h, n, tm - t))
            if not has(L, 6 + i, 30, n): e.append('%s: line %d %r (want %r)' % (h, 6 + i, L[5 + i], n))
            t = fr[k][3]; k += 1
        if names and (any(l[27:].strip() for l in L[6 + len(names):]) or not has(L, 5, 28, h)):
            e.append('%s full list: %r' % (h, L))
    tm, L = fr[k][:2]
    if abs(tm - t - 3.0) > 0.02 + 1 / 64 + slack: e.append('cleared after %.3f s (want 3)' % (tm - t))
    if any(final.lines()): e.append('not clear at the end: %r' % [l for l in final.lines() if l])
    if k != len(fr) - 1: e.append('%d bursts after the clear' % (len(fr) - 1 - k))
    return e


def one(img, kw):
    """A run in a process of its own (main runs them all side by side)."""
    s, ck, data, ts, b = run(P1.CV.CF(sectors=16384), img, **kw)
    return s, types.SimpleNamespace(writes=ck.writes), data, ts


def main():
    v = '-v' in sys.argv; show = '-s' in sys.argv
    ok = True
    def report(label, e):
        nonlocal ok
        print('%s: %s' % (label, 'OK' if not e else 'FAIL')); [print('    ' + x) for x in e[:16]]; ok &= not e
    cf, base = card()
    # The file written other ways: CR alone, small letters, remarks, a UTF-8 mark, smart punctuation, a long line, no empty
    # line between two groups, spaces, several empty lines (at the end too), no end to the last line.
    alt = ('\ufeffh:One\r; a remark\rl: a\u2026b \u2018c\u2019 \u201cd\u201d\r  L:' + 'x' * 70 + '\rH:A heading longer than twenty-four\rL:only\r \r\r'
           'H:Last\rL:p\rL:q')
    altg = [('One', ["a...b 'c' \"d\"", 'x' * 50]), ('A heading longer than twenty-four', ['only']), ('Last', ['p', 'q'])]
    names = ['name %d' % i for i in range(1, 41)]
    many = ('L:before any heading\nH:MANY\n' + ''.join('L:%s\n' % n for n in names) + '\nL:after\n\n' + ''.join('H:T%d\n' % i for i in range(1, 23)))
    bad = ((None, 'There is no /BIN/SPLASH.DEF'), (b'nothing here\r\n', 'has no headings'), (b'', 'has no headings'), (b'x' * 20000, 'has no headings'), (b'H:A\r\n' + b'L:a name of some length\r\n' * 400, 'is too big'))
    usage = ('SPLASH -x', 'SPLASH -l 2', 'SPLASH x')
    jobs = {True: (base, {}), False: (base, dict(present=False)), 'stopped': (base, dict(stopped=True)), '3 MHz': (base, dict(cps=CPS3)),
            'Esc': (base, dict(esc_at=int(5 * CPS))), 'Ctrl-X': (base, dict(esc_at=int(5 * CPS), key=0x18))}
    jobs['-l'] = (with_def(cf, base, alt.encode()), dict(esc_at=int(42 * CPS), cmd='SPLASH -l', key=0x18))
    for c in usage: jobs[c] = (base, dict(cmd=c))
    for k, d in [('CR', alt.encode()), ('LF, a tail', (alt.replace('\r', '\n') + '\n\n\n').encode()), ('many', many.encode())] + [(d, d) for d, _ in bad]:
        jobs[k] = (with_def(cf, base, d), {})
    pool = concurrent.futures.ProcessPoolExecutor(10)
    jobs = {k: pool.submit(one, img, kw) for k, (img, kw) in jobs.items()}
    go = lambda k: jobs[k].result()

    for present, label, cps in ((True, 'with the clock, at 1.79 MHz', CPS), ('3 MHz', 'with the clock, at 3 MHz', CPS3), (False, 'with no clock (a set number of looks)', CPS)):
        s, ck, data, ts = go(present)
        fr, final = frames(data, ts, cps)
        if show:
            for tm, L, *_ in fr: print('--- %.3f s' % tm); print('\n'.join('%2d|%s' % (i + 1, l) for i, l in enumerate(L)))
        if v: print(label, s, len(fr), 'bursts, %.3f s in all' % (fr[-1][0] - fr[0][0]), 'A writes', ck.writes)
        e = check(fr, final, 0 if present else 0.06)      # (the loop: the text's own time on top)
        if ck.writes: e.append('the clock written to: %s' % ck.writes)
        if s != 'stop': e.append('ended %s' % s)
        report('SPLASH %s: the screens in order, 2 s / 0.3 s / 2 s / 3 s (%.2f s in all)' % (label, fr[-1][0] - fr[0][0]), e)
        if present is True:
            g = m = None
            for tm, L, *_ in fr:
                if L[4][27:].strip() == 'GAMES' and L[20].strip() == 'More...': g = L
                if L[4][27:].strip() == 'MORE ON THE WAY!': m = L
            if g:
                print('    The GAMES screen, at its fullest:')
                print('\n'.join('    %2d|%s' % (i + 1, l) for i, l in enumerate(g)))
            if m:
                print('    The last screen:')
                print('\n'.join('    %2d|%s' % (i + 1, l) for i, l in enumerate(m[:12])))

    e = []
    s, ck, data, ts = go('Esc')
    fr, final = frames(data, ts)
    if any(final.lines()) or ck.writes or s != 'stop': e.append('Esc: %r %s %s' % (final.lines()[:6], ck.writes, s))
    if fr[-1][0] - fr[0][0] > 5.1: e.append('Esc at 5 s: ended at %.2f s' % (fr[-1][0] - fr[0][0]))
    report('Esc skips the rest: a clear screen at once, the clock not written to, the prompt', e)
    e = []
    s, ck, data, ts = go('Ctrl-X')
    fr, final = frames(data, ts)
    if any(final.lines()) or ck.writes or s != 'stop' or fr[-1][0] - fr[0][0] > 5.1:
        e.append('Ctrl-X: %r %s %s %.2f s' % (final.lines()[:6], ck.writes, s, fr[-1][0] - fr[0][0]))
    s, ck, data, ts = go('-l')
    fr, final = frames(data, ts)
    welc = [tm for tm, L, d, _ in fr if WELCOME in d]
    gaps = [round(b2 - a2, 2) for a2, b2 in zip(welc, welc[1:])]
    d2, t2 = go('CR')[2:]; f2 = frames(d2, t2)[0]; rnd = f2[-1][0] - f2[0][0]      # one round of the same file
    if len(welc) < 3 or any(abs(g - rnd) > 0.1 for g in gaps): e.append('-l: welcomes at %s (gaps %s)' % (welc, gaps))
    if any(final.lines()) or ck.writes or s != 'stop': e.append('-l end: %r %s %s' % (final.lines()[:6], ck.writes, s))
    if v: print('-l welcomes at', welc, 'gaps', gaps)
    for c in usage:
        s, ck, data, ts = go(c)
        if 'Usage: SPLASH [-l]' not in data or ck.writes: e.append('%s: %r %s' % (c, data[:80], ck.writes))
    report('Ctrl-X stops it; -l goes round again every %.2f s until Ctrl-X; usage for anything else' % rnd, e)
    e = []
    for label, g in (('CR', altg), ('LF, a tail', altg)):
        s, ck, data, ts = go(label)
        fr, final = frames(data, ts)
        e += [label + ': ' + x for x in check(fr, final, 0.02, g)]
    report('SPLASH.DEF with other line ends, remarks, smart punctuation, long lines, no empty line', e)
    s, ck, data, ts = go('stopped')
    fr, final = frames(data, ts)
    e = [x for x in check(fr, final, 0.06) if not x.startswith(GROUPS[0][0] + ' after')]     # (the welcome: longer)
    if s != 'stop': e.append('ended %s' % s)
    report('A clock that has stopped: the same show, the welcome up for %.0f s' % (fr[1][0] - fr[0][0]), e)
    e = []
    s, ck, data, ts = go('many')
    fr, final = frames(data, ts); seen = [x for _, L, *_ in fr for x in [L]]
    if 'before any' in data: e.append('a name before any heading shown')
    for top, last in ((1, 18), (19, 36), (37, 40)):
        want = [' ' * 29 + n for n in names[top - 1:last]]
        if not any(L[5:5 + len(want)] == want and not any(L[5 + len(want):]) and L[4] == ' ' * 27 + 'MANY' for L in seen): e.append('no screen with names %d-%d' % (top, last))
    if not any(L[9] == ' ' * 29 + 'after' and L[8] == ' ' * 29 + 'name 40' for L in seen): e.append('a name after an empty line: not on the same list')
    L = seen[-2]
    if [x[:27].strip() for x in L[4:23]] != ['MANY'] + ['T%d' % i for i in range(1, 19)] or L[23] or L[4][27:] != 'T22': e.append('the left list, full: %r' % L)
    if s != 'stop' or any(final.lines()): e.append('ended %s' % s)
    report('40 names go on to a second and a third list; 23 headings: the left list stops at line 23', e)
    e = []
    for d, want in bad:
        s, ck, data, ts = go(d)
        if v: print(repr(data))
        if want not in data or ck.writes or s != 'stop' or 'Welcome' in data: e.append('%r: %r %s %s' % (d and d[:12], data[:120], ck.writes, s))
    report('No SPLASH.DEF, one with no headings, an empty one, one too big: said, and the prompt', e)
    print('\nSPLASH: %s' % ('ALL PASS' if ok else 'FAIL'))
    return ok


if __name__ == '__main__':
    sys.exit(0 if main() else 1)
