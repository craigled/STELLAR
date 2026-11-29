# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""verify_timer.py - TIMER.PRG (SC/native/TIMER.C, built by build.c_prg) on the simulated Elf2K, with a clock that
ticks with the 1802's own time (375,000 machine cycles a second: 2 a instruction, 3 for $Cx) and Q's every edge timed.

  text:   0:0:3 - 00:00:03 ... 00:00:00, one a second (each 1.00 s apart), "Time is up", then the alarm: beeps of
          0.1 s at ~1040 Hz, 4 to a round, ~0.09 s apart, ~0.67 s after the fourth; a key stops it at once, Q off
  big:    0:1:1 - the screen (a VT100 model) shows 00:01:01, 00:01:00, 00:00:59 in big digits, each read back by
          its blocks; Esc stops it ("Stopped.")
  none:   N - nothing printed from the answer to the end; the alarm; a key ends it
  input:  75 seconds is 00:01:15; 0:0:0 is "Nothing to time."; Esc at a question goes back to LTOS
"""
import os, re, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import build, verify_phase0 as V, verify_phase1 as P1, verify_phase2 as P2
CLK = 375000
FONT = [0x7B6F, 0x2C97, 0x73E7, 0x73CF, 0x5BC9, 0x79CF, 0x79EF, 0x7249, 0x7BEF, 0x7BCF]


def card():
    kimg, _ = build.kernel()
    mem, _, _ = build.build(kimg)
    cf, e2k, st = P1.installed(mem, 32768)
    prg = build.c_prg('timer')
    img, _ = P2.mac(V.image(cf, 32768), lambda m: open(os.path.join(m, 'TIMER.PRG'), 'wb').write(prg))
    return img


def run(img, answers, key_after_beeps=0, esc_at=0, snaps=0, max_s=30):
    """TIMER with these answers ([(prompt, keys)]); snaps: the screen after each of the first n big-clock redraws
    (each ends with ESC [24;1H). -> {out, marks, edges, ticks, snaps, q}"""
    cf = __import__('cftest_verify').CF(sectors=len(img) // 512); P1.load_image(cf, img)
    b = V.Elf2K(cf, keys=b'', later=[('LTOS> ', b'TIMER\r')] + [(p, k.encode('latin1')) for p, k in answers])
    cyc = [0]; base = 7 * 3600 + 41 * 60 + 13
    def rtc(r):
        t = base + cyc[0] // CLK; bcd = lambda v: int('%d' % v, 16)
        return {0x0A: 0, 0x0B: 0x02, 0: bcd(t % 60), 2: bcd(t // 60 % 60), 4: bcd(t // 3600 % 24),
                7: 0x29, 8: 0x11, 9: 0x26}.get(r, 0)
    b.rtc = rtc
    c = b.c; c.R[2] = 0x7EF0; c.X = 2; c.R[0xE] = 0x0100; c.R[3] = 0xFF00; c.P = 3     # the BIOS's BOOT
    u = b.u; edges = []; q = c.Q; marks = {}; ticks = []; shots = []; started = None
    while cyc[0] < max_s * CLK:
        op = c.M[c.R[c.P]]
        if not c.step(): break
        cyc[0] += 3 if op >> 4 == 0xC else 2
        u.feed()
        if c.Q != q: q = c.Q; edges.append(cyc[0])
        out = bytes(u.out)
        if started is None and b'TIMER - a countdown' in out: started = len(out)
        if key_after_beeps and 'key' not in marks and len(edges) >= key_after_beeps * 2 * 104:
            u.q = [ord('x')]; marks['key'] = cyc[0]
        if esc_at and 'esc' not in marks and cyc[0] >= esc_at * CLK: u.q = [27]; marks['esc'] = cyc[0]
        if len(shots) < snaps and out.count(b'\x1b[24;1H') > len(shots): shots.append(screen(out))
        if started is not None and out.count(b' left ') > len(ticks): ticks.append(cyc[0] / CLK)
        for w in (b'Time is up', b'Stopped.'):
            if w in out and w not in marks: marks[w] = cyc[0]
        if started is not None and out.endswith(b'LTOS> ') and len(out) > started: marks['prompt'] = cyc[0]; break
    t = bytes(u.out).decode('latin1')
    return {'out': t[t.find('TIMER - a countdown'):], 'marks': marks, 'edges': edges, 'ticks': ticks, 'snaps': shots, 'q': c.Q}


def screen(raw):
    """A VT100 (CUP, CUD, CUB, ED 2, SGR 0 / 7) -> 24 lines; reverse-video cells as '#'."""
    g = [[' '] * 80 for _ in range(24)]; r = col = 0; inv = False; i = 0; s = raw.decode('latin1')
    while i < len(s):
        ch = s[i]
        if ch == '\x1b':
            m = re.match(r'\x1b\[([0-9;]*)([A-Za-z])', s[i:])
            if not m: break
            a, f = m.group(1), m.group(2); i += len(m.group(0))
            if f == 'H': p = (a or '1;1').split(';'); r, col = int(p[0]) - 1, int(p[1]) - 1
            elif f == 'B': r = min(r + int(a or 1), 23)
            elif f == 'D': col = max(col - int(a or 1), 0)
            elif f == 'm': inv = a == '7'
            elif f == 'J': g = [[' '] * 80 for _ in range(24)]
            continue
        if ch == '\r': col = 0
        elif ch == '\n': r = min(r + 1, 23)
        elif ch == '\b': col = max(col - 1, 0)
        else:
            if 0 <= r < 24 and 0 <= col < 80: g[r][col] = '#' if inv else ch
            col += 1
        i += 1
    return [''.join(x) for x in g]


def readbig(scr):
    """The big clock's six digits read back off the screen (rows 7-16, columns as TIMER puts them), or None."""
    ds = []
    for i in range(6):
        c0 = 13 + i * 8 + (i // 2) * 4
        bits = 0
        for r in range(5):
            for k in range(2):
                row = scr[6 + r * 2 + k][c0:c0 + 6]
                v = sum((1 << (2 - j)) for j in range(3) if row[2 * j:2 * j + 2] == '##')
                if any(row[2 * j:2 * j + 2] not in ('##', '  ') for j in range(3)): return None
                if k == 0: bits = bits << 3 | v
                elif v != bits & 7: return None
        if bits not in FONT: return None
        ds.append(FONT.index(bits))
    return '%d%d:%d%d:%d%d' % tuple(ds)


def beeps(edges):
    """Q's edges -> [(on s, quiet after s)] and the tone's Hz."""
    bs = []; st = pr = edges[0]
    for e in edges[1:]:
        if e - pr > 3000: bs.append((st, pr)); st = e
        pr = e
    bs.append((st, pr))
    hz = CLK / ((edges[2] - edges[0])) if len(edges) > 2 else 0
    return [((b - a) / CLK, (bs[i + 1][0] - b) / CLK) for i, (a, b) in enumerate(bs[:-1])], hz


def main():
    ok = True
    def report(label, e):
        nonlocal ok
        print('%s: %s' % (label, 'OK' if not e else 'FAIL'))
        for x in e: print('    ' + x)
        ok = ok and not e
    img = card()
    A = lambda h, m, s, mode: [('Hours:', h + '\r'), ('Minutes:', m + '\r'), ('Seconds:', s + '\r'), ('(T): ', mode)]

    r = run(img, A('', '', '3', 't'), key_after_beeps=6)
    e = []
    want = ['00:00:03', '00:00:02', '00:00:01', '00:00:00']
    got = re.findall(r'(\d\d:\d\d:\d\d) left', r['out'])
    if got != want: e.append('the count: %r' % got)
    gaps = [round(b - a, 3) for a, b in zip(r['ticks'], r['ticks'][1:])]
    if not gaps or any(abs(g - 1) > 0.01 for g in gaps): e.append('a second apart: %r' % gaps)
    if 'Hours:   0\r\nMinutes: 0\r\nSeconds: 3\r\n' not in r['out']: e.append('the answers, each shown once: %r' % r['out'][:160])
    if 'Time is up - press a key.' not in r['out']: e.append('no "Time is up"')
    bp, hz = beeps(r['edges']) if r['edges'] else ([], 0)
    if not 1000 < hz < 1090: e.append('the beep %.0f Hz' % hz)
    if len(bp) < 5 or any(abs(on - 0.1) > 0.01 for on, _ in bp): e.append('the beeps: %r' % bp[:6])
    elif not (abs(bp[0][1] - 0.094) < 0.015 and abs(bp[3][1] - 0.67) < 0.05): e.append('the quiet between: %r' % bp[:5])
    k, p = r['marks'].get('key'), r['marks'].get('prompt')
    if not k or not p or (p - k) / CLK > 0.05 or r['q']: e.append('a key stops it (%.3f s), Q %d' % (((p or 0) - (k or 0)) / CLK, r['q']))
    report('text: counts a second at a time to 0, beeps 0.1 s at ~1040 Hz four to a round until a key, Q off after', e)

    r = run(img, A('', '1', '1', 'b'), esc_at=6.8, snaps=3)
    e = []
    rd = [readbig(s) for s in r['snaps']]
    if rd != ['00:01:01', '00:01:00', '00:00:59']: e.append('the big clock read %r' % rd)
    if r['snaps'] and 'TIMER - Esc stops it' not in r['snaps'][0][2]: e.append('no title on row 3')
    if 'Stopped.' not in r['out'] or 'prompt' not in r['marks'] or r['edges']: e.append('Esc: %r' % r['out'][-60:])
    report('big: 00:01:01, 00:01:00, 00:00:59 read back off the screen; Esc stops it', e)

    r = run(img, A('', '', '2', 'n'), key_after_beeps=2)
    e = []
    tail = r['out'][r['out'].find('(T): '):]
    if tail.replace('\r', '').replace('\n', '') not in ('(T): NLTOS> ',): e.append('printed: %r' % tail)
    if len(r['edges']) < 100 or r['q']: e.append('the alarm: %d edges, Q %d' % (len(r['edges']), r['q']))
    report('none: nothing printed after the answer; the alarm; a key ends it', e)

    r = run(img, A('', '', '75', 't'), esc_at=4.2)
    e = []
    if '00:01:15 left' not in r['out']: e.append('75 s: %r' % r['out'][-120:])
    r2 = run(img, A('', '', '', 't'))
    if 'Nothing to time.' not in r2['out']: e.append('0:0:0: %r' % r2['out'][-80:])
    r3 = run(img, [('Hours:', '\x1b')])
    if 'prompt' not in r3['marks']: e.append('Esc at Hours: %r' % r3['out'][-80:])
    report('input: 75 s is 00:01:15; 0:0:0 is "Nothing to time."; Esc at a question ends it', e)
    print('\nTIMER: %s' % ('ALL PASS' if ok else 'FAIL'))
    return ok


if __name__ == '__main__':
    sys.exit(0 if main() else 1)
