# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""MAN, IDE, HEXEDIT, TODO, LTPLAN, LC and LTCALC in the simulator: arrow keys as a terminal sends them (ESC [ A back to back at
19200 baud) to a UART that holds one character - as verify_arrows.py does for NANO and LTWRITER.

  * 14 Down then 4 Up, 200 ms apart: the cursor 10 further on, every one taken; 33 ms apart (a key held): how many is
    said, and at least 8 of the 10; 3 at a time back to back: no damage;
  * no damage: the files as they were, no question on the screen, no key taken as a letter;
  * the longest the program went without looking at the UART while it worked (over ~30 ms, held keys are lost).

    python3 LTOS/verify_arrows6.py [man] [ide] [hexedit] [todo] [ltplan] [lc] [ltcalc]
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
N = 16384
MS = V.UART.PER * 19200 / 10 / 1000                            # instructions a millisecond
TT = ('\n'.join('task number %02d' % i for i in range(1, 31)) + '\n').encode()
PL = b'PROJECT: Test\nSTATUS: active\n' + b''.join(b'%d [ ] task %02d\n' % (i, i) for i in range(1, 31))
HX = bytes(512)
TX = b''.join(b'Manual line %03d\n' % i for i in range(1, 200))
FILES = {'TT.TXT': TT, 'PLANS/TST.PLN': PL, 'HX.BIN': HX, 'MAN/ARR.MAN': TX}
FILES.update(('SRC/F%02d.C' % i, b'main() { }\n') for i in range(1, 26))
# program: folder, command, what its first screen ends with, its reversed or > line's rows
PROGS = {'MAN': ('/', 'MAN ARR'), 'IDE': ('/SRC', 'IDE'), 'HEXEDIT': ('/', 'HEXEDIT /HX.BIN'), 'TODO': ('/', 'TODO -b TT.TXT'),
         'LTPLAN': ('/', 'LTPLAN TST'), 'LC': ('/SRC', 'LC'), 'LTCALC': ('/', 'LTCALC T.CLC')}


class Screen:
    """What a VT100 shows: 24 x 80 (character, reversed)"""
    def __init__(s, b):
        s.g = [[(' ', 0)] * 80 for _ in range(24)]; s.r = s.c = rev = 0
        for m in re.finditer(r'\x1b\[([0-9;?]*)([A-Za-z])|\x1b.|([\s\S])', b.decode('latin1')):
            a, k, ch = m.groups()
            if k:
                n = [int(x) if x.isdigit() else 0 for x in a.split(';')]
                if k in 'Hf': s.r = min(23, max(0, (n[0] or 1) - 1)); s.c = min(79, max(0, ((n[1] if len(n) > 1 else 1) or 1) - 1))
                elif k == 'K': s.g[s.r][s.c if n[0] == 0 else 0:] = [(' ', 0)] * (80 - (s.c if n[0] == 0 else 0))
                elif k == 'J':
                    for y in range(0 if n[0] == 2 else s.r + 1, 24): s.g[y] = [(' ', 0)] * 80
                elif k == 'm': rev = 1 if 7 in n else 0
                elif k == 'A': s.r = max(0, s.r - (n[0] or 1))
                elif k == 'B': s.r = min(23, s.r + (n[0] or 1))
                elif k == 'C': s.c = min(79, s.c + (n[0] or 1))
                elif k == 'D': s.c = max(0, s.c - (n[0] or 1))
            elif ch == '\r': s.c = 0
            elif ch == '\n':
                if s.r == 23: s.g = s.g[1:] + [[(' ', 0)] * 80]
                else: s.r += 1
            elif ch == '\b': s.c = max(0, s.c - 1)
            elif ch and ch >= ' ': s.g[s.r][min(79, s.c)] = (ch, rev); s.c += 1
        s.t = [''.join(c for c, _ in r).rstrip() for r in s.g]
    def where(s, prog):
        if prog == 'MAN': m = re.search(r'line (\d+)', s.t[23]); return [int(m.group(1)) - 1] if m else ['?']
        if prog == 'LTCALC': m = re.match(r'A(\d+)$', s.t[0]); return [int(m.group(1)) - 1] if m and s.t[1] == '' else ['?']
        if prog == 'LC': return [y - 2 for y in range(2, 21) if sum(v for _, v in s.g[y]) > 2]
        if prog == 'HEXEDIT': return [((s.r - 2) * 16 + (s.c - 6) // 3) // 16]
        return [y - 2 for y in range(2, 22) if s.t[y][:1] == '>']


def main():
    ok = True
    kimg, _ = build.kernel(); mem, _, _ = build.build(kimg)
    cf = P1.installed(mem, N)[0]
    progs = {'MAN.PRG': 'man', 'IDE.PRG': 'ltide', 'HEXEDIT.PRG': 'hexedit', 'TODO.PRG': 'todo', 'LTPLAN.PRG': 'ltplan', 'LC.PRG': 'lc', 'LTCALC.PRG': 'ltcalc',
             'CD.PRG': 'cd'}
    files = dict(('BIN/' + k, build.prg(v)) for k, v in progs.items())
    files.update(('LIB/LTPLAN%d.OVL' % k, d) for k, d in enumerate(build.ltplan_ovl()))
    files.update(('LIB/LC%d.OVL' % k, d) for k, d in enumerate(build.lc_ovl())); files.update(FILES)
    def put(m):
        for n, d in files.items():
            p = os.path.join(m, n); os.makedirs(os.path.dirname(p), exist_ok=True); open(p, 'wb').write(d)
    BASE = P2.mac(V.image(cf, N), put)[0]
    def session(prog, keys, gap):
        cf = P1.CV.CF(sectors=N); P1.load_image(cf, BASE); d, cmd = PROGS[prog]
        wait = [b''] * int(4000 * MS / gap)
        b = V.Elf2K(cf, keys=b'', later=[('LTOS> ', ('CD %s\r' % d).encode()), ('LTOS> ' if d == '/' else 'LTOS /SRC> ', cmd.encode() + b'\r'), ('\x1b[', wait + keys + wait, 'timed', gap)])
        b.rtc = P3.clock(); u = b.u; log = {'last': 0, 'gap': 0, 'pc': 0, 'at': None}; r0 = u.ready; end = {}
        def ready():                                           # the status read while the keys come
            if u.timed and u.came:
                g = u.now - log['last']
                if g > log['gap']: log.update(gap=g, pc=b.c.R[b.c.P], ret=b.c.M[b.c.R[2] + 1:b.c.R[2] + 9].hex())
            log['last'] = u.now; return r0()
        u.ready = ready
        st = b.boot_rom(int((9000 + len(keys) * gap / MS + 8000) * MS) + 30_000_000)
        return st, bytes(u.out), u.lost, log, cf
    def check(prog, label, keys, ms, least):
        st, out, lost, log, cf = session(prog, keys, int(ms * MS)); e = []
        i = out.find(b'> ' + PROGS[prog][1].encode() + b'\r'); s = Screen(out[i:]); w = s.where(prog)
        if not log['last']: e.append('no keys taken: %s, printed: %r' % (st, out[-500:]))
        if len(w) != 1 or w[0] == '?' or not least <= w[0] <= 10: e.append('the cursor at %s, not %s' % (w, least if least == 10 else '%d-10' % least))
        _, fl = P2.mac(V.image(cf, N), P5.walk)
        for n, d in FILES.items():
            g = [v for k, v in fl.items() if k.lstrip('/').upper() == n]
            if g != [d]: e.append('%s changed' % n)
        t = '\n'.join(s.t)
        for q in ('New task', 'Find:', 'Go to', 'Save the', 'New file', 'Delete'):
            if q in s.t[21] + s.t[22] + (s.t[23] if prog in ('TODO', 'LTPLAN') else ''): e.append('a question on the screen: %r' % s.t[21:])
        print('\n    '.join(['%s: %s: cursor %s; the UART lost %d characters; longest without a look %d ms (%04X, stack %s): %s'
                             % (prog, label, w, lost, log['gap'] / MS, log['pc'], log.get('ret'), 'FAIL' if e else 'OK')] + e), flush=True)
        return not e
    A = [b'\x1b[B'] * 14 + [b'\x1b[A'] * 4
    jobs = [(p,) + c for p in [a.upper() for a in sys.argv[1:]] or list(PROGS) for c in (
        ('200 ms apart', A, 200, 10), ('33 ms apart', A, 33, 8), ('3 at a time back to back', [b''.join(A[k:k + 3]) for k in range(0, 18, 3)], 200, 0))]
    kids = []                                                  # each in its own process, 4 at a time
    for job in jobs:
        while len([k for k in kids if k.exitcode is None]) >= 4: time.sleep(0.5)
        k = multiprocessing.get_context('fork').Process(target=lambda j=job: sys.exit(0 if check(*j) else 1)); k.start(); kids.append(k)
    for k in kids: k.join()
    ok = all(k.exitcode == 0 for k in kids)
    print('ARROWS6: ' + ('ALL PASS' if ok else 'FAIL'))
    return ok


if __name__ == '__main__': sys.exit(0 if main() else 1)
