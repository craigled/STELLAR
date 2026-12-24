# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""XRAY in the simulator.
 1. LTOS boots, XRAY 1 opens on the screen; the machine is then kept as it is, waiting for a key.
 2. Its 1802 against cpu1802.py: every opcode from random states (registers, D, DF, P, X, T, Q, IE, EF1-4, switches, memory),
    the chip and all of its 2 KB compared after each; nothing outside XRAY's own memory written; one step back (POPH) then
    gives the state before. Register pointers outside the sandbox: nothing done, the message.
 3. The screen after each of those: no line passes column 79, the registers, D, DF, P, X, memory and the listing as they are.
 4. A session with keys: the menu, a lesson to its end, back, run, the switches and EF4, go to an address, memory changed,
    RESET, a file, a missing file, an LTOS program, Esc back to LTOS>.

LTOS is booted once; the opcodes and the sessions then run side by side, each on its own copy of that machine.

    python3 LTOS/verify_xray.py [-v] [-n states]      (states for each opcode: 6)
"""
import multiprocessing, os, random, re, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import verify_phase0 as V
import verify_phase1 as P1
import verify_phase2 as P2
import verify_phase3 as P3
import build, xray_gen
from cpu1802 import CPU


class Screen:
    """A VT100: 24 x 80, with each cell's colour. over: text that passed column 79."""
    def __init__(s): s.t = [[' '] * 80 for _ in range(24)]; s.a = [[''] * 80 for _ in range(24)]; s.r = s.c = 0; s.at = ''; s.over = []; s.buf = ''
    def feed(s, data):
        s.buf += data
        while s.buf:
            m = re.match(r'\x1b\[([0-9;?]*)([A-Za-z])', s.buf)
            if m:
                a = [int(x or 0) for x in m.group(1).replace('?', '').split(';')]; k = m.group(2); s.buf = s.buf[m.end():]
                if k == 'H': s.r = max(a[0], 1) - 1; s.c = max(a[1] if len(a) > 1 else 1, 1) - 1
                elif k == 'J': s.t = [[' '] * 80 for _ in range(24)]; s.a = [[''] * 80 for _ in range(24)]
                elif k == 'K': s.t[s.r][s.c:] = [' '] * (80 - s.c); s.a[s.r][s.c:] = [''] * (80 - s.c)
                elif k == 'm': s.at = '' if a == [0] else ';'.join(str(x) for x in a if x)
                continue
            if s.buf[0] == '\x1b' and len(s.buf) < 12: return
            ch = s.buf[0]; s.buf = s.buf[1:]
            if ch == '\r': s.c = 0
            elif ch == '\n': s.r = min(23, s.r + 1)
            elif ch == '\x08': s.c = max(0, s.c - 1)
            elif ch >= ' ':
                if s.c >= 79: s.over.append((s.r + 1, ''.join(s.t[s.r])))
                s.t[s.r][min(s.c, 79)] = ch; s.a[s.r][min(s.c, 79)] = s.at; s.c = min(s.c + 1, 80)
    def row(s, n): return ''.join(s.t[n - 1]).rstrip()
    def text(s): return '\n'.join(s.row(i) for i in range(1, 25))


def qlight(): return open(os.path.join(HERE, 'lessons', 'XRAY', 'QLIGHT.LSN'), 'rb').read().replace(b'\r\n', b'\n').replace(b'\n', b'\r\n')


def manlesson():
    """The example lesson in MAN XRAY, part 8, as someone would type it in."""
    t = open(os.path.join(HERE, 'man', 'XRAY.MAN')).read(); i = t.index('  N:Turn Q on'); j = t.index('\nTYPE ', i)
    return ''.join(l[2:] + '\r\n' for l in t[i:j].rstrip().split('\n')).encode()


def card(prg, extra=()):
    kimg, ksyms = build.kernel()
    mem, syms, boot = build.build(kimg)
    cf, e2k, st = P1.installed(mem, 16384)
    def put(m):
        os.makedirs(os.path.join(m, 'BIN'), exist_ok=True)
        open(os.path.join(m, 'BIN', 'XRAY.PRG'), 'wb').write(prg)
        os.makedirs(os.path.join(m, 'LIB'), exist_ok=True); open(os.path.join(m, 'LIB', 'XRAY.OVL'), 'wb').write(build.xray_ovl())
        for n, d in (('XRAYG', build.xray_part('xrayg')), ('XRAYL', build.xray_part('xrayl')), ('XRAYH', build.xray_part('xrayh')), ('XRAYS', build.xray_part('xrays'))): open(os.path.join(m, 'LIB', n + '.OVL'), 'wb').write(d)
        os.makedirs(os.path.join(m, 'LESSONS', 'XRAY'), exist_ok=True); os.makedirs(os.path.join(m, 'BIN', 'RAW'), exist_ok=True); open(os.path.join(m, 'LESSONS', 'XRAY', 'QLIGHT.LSN'), 'wb').write(qlight())
        for n, d in extra: open(os.path.join(m, n), 'wb').write(d)
        if os.path.exists(os.path.join(m, 'BIN', 'RAW', 'LOCK.BIN')): os.chflags(os.path.join(m, 'BIN', 'RAW', 'LOCK.BIN'), 2); os.mkdir(os.path.join(m, 'BIN', 'RAW', 'DIR.BIN'))
    img, _ = P2.mac(V.image(cf, 16384), put)
    P1.load_image(cf, img)
    return cf


def length(op):
    if op >> 4 == 3: return 1 if op == 0x38 else 2
    if op >> 4 == 12: return 3 if not op & 4 and op != 0xC8 else 1
    if op in (0x7C, 0x7D, 0x7F) or 0xF8 <= op and op != 0xFE: return 2
    return 1


def model(m, st):
    """One instruction on cpu1802.py -> the state after (st: the dict as below), and its memory; None: outside the sandbox."""
    class Mem(bytearray): pass
    class Guard:
        def __init__(s): s.m = bytearray(m); s.bad = False
        def __getitem__(s, a):
            if a > 0x7FF: s.bad = True; return 0
            return s.m[a]
        def __setitem__(s, a, v):
            if a > 0x7FF: s.bad = True
            else: s.m[a] = v
    g = Guard(); c = CPU(g)
    c.R = list(st['R']); c.D, c.DF, c.P, c.X, c.T, c.Q, c.IE = (st[k] for k in ('D', 'DF', 'P', 'X', 'T', 'Q', 'IE'))
    c.EF = [st['EF'] >> i & 1 for i in range(4)]; c.io_in = {p: [st['SW']] for p in range(1, 8)}
    c.step()
    if g.bad: return None
    n = dict(st, R=c.R, D=c.D, DF=c.DF, P=c.P, X=c.X, T=c.T, Q=c.Q, IE=c.IE, HALT=1 if c.halted else 0)
    for p, l in c.io_out.items(): n['OUT'], n['PORT'] = l[-1], p
    return n, bytes(g.m)


def booted(cf):
    """The card started: the Elf2K at its LTOS> prompt."""
    b = V.Elf2K(cf); b.rtc = P3.clock(); c = b.c
    c.R[2] = 0x7EF0; c.X = 2; c.R[0xE] = 0x0100; c.R[3] = 0xFF00; c.P = 3
    for k in range(40_000_000):
        c.step(); b.steps += 1
        if k & 0xFFF == 0 and b.text().endswith('LTOS> '): b.u.out.clear(); return b
    raise SystemExit('LTOS did not start: %r' % b.text()[-300:])


class Lab:
    """XRAY on the simulated Elf2K, stopped at its key wait; one instruction at a time from states given."""
    def __init__(s, b, S):
        s.S = S; s.b = b; b.u.q += list(b'XRAY 1\r'); c = b.c
        for _ in range(4_000_000):
            if c.R[c.P] == S['KEYW'] and c.P == 3: break
            c.step(); b.steps += 1
        else: raise SystemExit('XRAY 1 did not come to its key wait: %r' % b.text()[-300:])
        s.scr = Screen(); s.scr.feed(b.text()); b.u.out.clear()
    V = dict(D=0x20, DF=0x21, P=0x22, X=0x23, T=0x24, IE=0x25, Q=0x26, OUT=0x27, PORT=0x28, HALT=0x2E)
    def put(s, st, m):
        M = s.b.c.M
        for i, r in enumerate(st['R']): M[0x7B00 + 2 * i] = r >> 8; M[0x7B01 + 2 * i] = r & 255
        for k, a in s.V.items(): M[0x7B00 + a] = st[k]
        M[0x7B00 + s.S['VLA']] = 0xFF                # (other bytes there: the listing made again)
        M[0x7B00 + s.S['VEF']] = st['EF']; M[0x7B00 + s.S['VSW']] = st['SW']
        M[s.S['SBOX']:s.S['SBOX'] + 2048] = m
    def get(s):
        M = s.b.c.M
        st = {k: M[0x7B00 + a] for k, a in s.V.items()}
        st['R'] = [M[0x7B00 + 2 * i] << 8 | M[0x7B01 + 2 * i] for i in range(16)]
        st['EF'] = M[0x7B00 + s.S['VEF']]; st['SW'] = M[0x7B00 + s.S['VSW']]
        return st, bytes(M[s.S['SBOX']:s.S['SBOX'] + 2048])
    def run(s, at, to, cap=3_000_000):
        c = s.b.c; c.P = 3; c.X = 2; c.R[3] = s.S[at]; end = s.S[to]
        c.R[2] = c.M[0x7B00 + s.S['VSTK']] << 8 | c.M[0x7B01 + s.S['VSTK']]
        n = len(s.b.u.out)
        for k in range(cap):
            c.step(); s.b.steps += 1
            if c.P == 3 and c.R[3] == end: break
        else: raise SystemExit('%s did not come to %s' % (at, to))
        s.scr.feed(bytes(s.b.u.out[n:]).decode('latin1')); return k


def chip(b, S, ops, states):
    lab = Lab(b, S); e = []; rnd = random.Random(1802 + ops[0]); M = lab.b.c.M
    var = lambda n: 0x7B00 + S[n]
    M[var('VFE')] = 1
    lines = {}; beats = [0, 0, 0]
    for op in ops:
        for k in range(states):
            mem = bytearray(rnd.randrange(256) for _ in range(2048))
            st = dict(R=[rnd.randrange(8, 0x7F8) for _ in range(16)], D=rnd.choice([0, 0, 1, 0xFF, 0x80, rnd.randrange(256)]), DF=rnd.randrange(2),
                      P=rnd.randrange(16), X=rnd.randrange(16), T=rnd.randrange(256), Q=rnd.randrange(2), IE=rnd.randrange(2),
                      OUT=rnd.randrange(256), PORT=rnd.randrange(1, 8), HALT=0, EF=rnd.randrange(16), SW=rnd.randrange(256))
            if k == states - 1: st['R'][rnd.choice([op & 15, st['X']])] = rnd.choice([0x800, 0xFFFF, 0x7FF, 0, 0x1234])
            pc = st['R'][st['P']]
            if pc < 0x800: mem[pc] = op
            lab.put(st, mem)
            out0 = bytes(M[0:0x6400]) + bytes(M[0x6C00:0x7700]) + bytes(M[0x7E00:])
            for a in ('VRUN', 'VPH', 'VHALT', 'VHN', 'VMS', 'VSIL'): M[var(a)] = 0
            lab.run('BEAT', 'LOOP')
            trapped = M[var('VMS')] != 0
            if not trapped:
                beats[0] += lab.run('LOOP', 'KEYW'); beats[1] += 1
                if M[var('VPH')] != 1: e.append('%02X: no fetch beat' % op)
                M[var('VMS')] = 0
                lab.run('BEAT', 'LOOP'); trapped = M[var('VMS')] != 0 and M[var('VHN')] == 0
            got, gm = lab.get()
            want = None if op == 0x68 or pc > 0x7FF else model(bytes(mem), st)
            what = '%02X P%X X%X' % (op, st['P'], st['X'])
            if want is None:
                if not trapped: e.append('%s: not stopped' % what)
                if (got, gm) != (st, bytes(mem)): e.append('%s: stopped, but the chip or memory changed' % what)
            else:
                if trapped: e.append('%s: stopped, for nothing' % what)
                elif got != want[0]: e.append('%s: %s' % (what, {x: (got[x], want[0][x]) for x in got if got[x] != want[0][x]}))
                elif gm != want[1]: e.append('%s: memory' % what)
            out1 = bytes(M[0:0x6400]) + bytes(M[0x6C00:0x7700]) + bytes(M[0x7E00:])
            d = [i for i in range(len(out0)) if out0[i] != out1[i] and not (0x3000 <= i < 0x6400)]
            if d: e.append('%s: LTOS\'s memory changed at %s' % (what, [hex(x) for x in d[:4]]))
            lab.scr.over.clear()
            beats[0] += lab.run('LOOP', 'KEYW'); beats[1] += 1
            beats[2] = max(beats[2], len(lab.b.u.out)); lab.b.u.out.clear()
            sc = lab.scr
            if sc.over: e.append('%s: past column 79: row %d: %s' % (what, sc.over[0][0], sc.over[0][1]))
            for r in range(16):
                w = 'R%X %04X %s%s > %s' % (r, got['R'][r], 'P' if got['P'] == r else ' ', 'X' if got['X'] == r else ' ',
                                            '%02X' % gm[got['R'][r]] if got['R'][r] < 0x800 else '--')
                if sc.row(3 + r)[1:16] != w: e.append('%s: the screen has %r, not %r' % (what, sc.row(3 + r)[1:16], w)); break
            f = lambda r, c, n: sc.t[r - 1][c - 1:c - 1 + n]
            bn = lambda x: format(x, '08b')[:4] + ' ' + format(x, '08b')[4:]
            for nm, r, c, w in [('D', 10, 28, bn(got['D']) + '  %02X' % got['D']), ('DF', 11, 28, str(got['DF'])), ('P', 11, 34, '%X' % got['P']),
                                ('X', 11, 40, '%X' % got['X']), ('IE', 11, 46, str(got['IE'])), ('Q', 16, 24, '1 (*)' if got['Q'] else '0 ( )'),
                                ('T', 16, 34, '%02X' % got['T']), ('EF', 16, 41, ' '.join(str(got['EF'] >> i & 1) for i in range(4))),
                                ('OUT', 17, 26, '%X' % got['PORT']), ('lights', 17, 29, bn(got['OUT']).replace('0', '.').replace('1', '*') + '  %02X' % got['OUT']),
                                ('switches', 18, 29, bn(got['SW']) + '  %02X' % got['SW'])]:
                if ''.join(f(r, c, len(w))) != w: e.append('%s: %s on the screen: %r, not %r' % (what, nm, ''.join(f(r, c, len(w))), w))
            wb = M[var('VWB')] << 8 | M[var('VWB') + 1]
            for i in range(8):
                w = '%04X ' % (wb + 8 * i) + ' '.join('%02X' % x for x in gm[wb + 8 * i:wb + 8 * i + 8])
                if ''.join(f(11 + i, 52, 28)) != w: e.append('%s: memory row %r, not %r' % (what, ''.join(f(11 + i, 52, 28)), w)); break
            if want is not None:
                cur = [r for r in range(3, 10) if f(r, 52, 1) == ['>']]
                a = '%04X ' % pc + ''.join('%02X ' % gm[x] if x < 0x800 else '00 ' for x in range(pc, pc + length(op)))
                if len(cur) != 1 or not sc.row(cur[0])[52:].startswith(a): e.append('%s: the listing: %r, not %r' % (what, [sc.row(r)[51:] for r in cur], a))
                if op not in lines and k == 0: lines[op] = (sc.row(21), sc.row(22))
                if not sc.row(21).startswith(' 2 EXECUTE ') or len(sc.row(21)) < 30: e.append('%s: no words: %r' % (what, sc.row(21)))
                # one step back
                M[var('VHN')] = 1; lab.run('KBACK', 'LOOP')
                b4, bm = lab.get()
                if (b4, bm) != (st, bytes(mem)): e.append('%s: a step back: %s' % (what, {x: (b4[x], st[x]) for x in b4 if b4[x] != st[x]} or 'memory'))
            if len(e) > 25: return e, lines, beats
    return e, lines, beats


def session(b, part):
    """A part of the session with keys, from LTOS> -> (what is wrong, the screens)"""
    c = b.c; e = []; shots = []
    sc = Screen(); shown = [0]
    def until(cond, cap=8_000_000):
        for k in range(cap):
            c.step(); b.steps += 1
            if k & 0x3FF == 0:
                sc.feed(bytes(b.u.out[shown[0]:]).decode('latin1')); shown[0] = len(b.u.out)
                if cond(): return True
        return False
    def quiet(cap=3_000_000):                        # nothing sent for a while, the keys taken
        last = [len(b.u.out), 0]
        def f():
            if len(b.u.out) != last[0] or b.u.q: last[:] = [len(b.u.out), 0]
            else: last[1] += 1
            return last[1] > 60
        return until(f, cap)
    def key(k, wait=True):
        b.u.q += list(k)
        if wait: quiet()
    def want(what, *texts):
        t = sc.text()
        for x in texts:
            if x not in t: e.append('%s: no %r on the screen:\n%s' % (what, x, t))
    reg = lambda n: sc.row(3 + n)[4:8]
    def leave():
        key(b'\x1b', False)
        if not until(lambda: 'LTOS>' in sc.text() and 'THE CHIP' not in sc.text(), 8_000_000): e.append('Esc: no LTOS>')
    return e, shots, PARTS[part](b, sc, e, shots, key, until, quiet, want, reg, leave)


def s_lesson3(b, sc, e, shots, key, until, quiet, want, reg, leave):
    key(b'XRAY\r', False); until(lambda: 'or Esc.' in sc.text()); quiet()
    want('the menu', '1  Loading: every byte goes through D', '9  Multiplying: 6 x 7')
    key(b'3'); want('lesson 3', 'PROGRAM (hex)', 'MEMORY (hex)', 'Lesson 3', 'STOPPED', 'R7 counts 5 times round', 'LDI  05', 'BNZ  0003')
    shots.append(sc.text())
    key(b' '); want('a fetch', 'goes into I and N', 'I F  N 8', '0000 -> MEMORY'); assert sc.row(3)[4:8] == '0001'
    key(b' '); want('an execute', 'LDI puts the byte after the opcode into D', 'D   <---- 05')
    key(b'\x1b[D'); want('back', 'One instruction back.')
    if reg(0) != '0000': e.append('back: R0 = ' + reg(0))
    for _ in range(9): b.u.q += b'+'
    quiet(); key(b'r', False)
    if not until(lambda: 'the program has finished' in sc.text(), 12_000_000): e.append('lesson 3 run: no end\n' + sc.text())
    quiet(); want('the end', 'STOPPED', '00023')
    if reg(8) != '0005' or reg(7) != '0000': e.append('lesson 3: R7 %s R8 %s' % (reg(7), reg(8)))
    shots.append(sc.text())
    key(b'0'); want('RESET', 'The rest is as it was')
    if reg(8) != '0005' or reg(0) != '0000': e.append('RESET: R8 %s R0 %s' % (reg(8), reg(0)))
    key(b'e'); key(b'1 9\r'); want('E goes on', '0002 the next bytes'); key(b'\r'); key(b'g'); key(b'8\r'); until(lambda: 'Esc quit' in sc.text()); quiet()
    if reg(7) != '0000' or reg(8) != '000E': e.append('9 put at 0001, then G 8: R7 %s R8 %s\n%s' % (reg(7), reg(8), sc.text()))
    want('the words after G', 'The byte at 0006, 3A')
    key(b'?'); want('the keys', 'XRAY - the keys', 'Any key goes back.'); key(b'x'); want('after the keys', 'THE CHIP', 'Lesson 3', 'The byte at 0006, 3A')
    key(b'l'); want('L', 'Loaded again', 'LDI  05')
    key(b'i'); want('an interrupt', 'P = 1, X = 2, IE = 0'); key(b'b')
    if sc.row(3)[9:11] != 'PX': e.append('the interrupt taken back: %r' % sc.row(3))
    leave()


def s_lesson6(b, sc, e, shots, key, until, quiet, want, reg, leave):
    key(b'XRAY 6\r', False); until(lambda: 'Esc quit' in sc.text() and 'Lesson 6' in sc.text()); quiet()
    for _ in range(9): b.u.q += b'+'
    key(b's'); key(b'a5\r'); key(b'r', False); until(lambda: False, 1_500_000); key(b'4', False)
    if not until(lambda: '*.*. .*.*  A5' in sc.text(), 8_000_000): e.append('lesson 6: no A5 on the lights\n' + sc.text())
    shots.append(sc.text())
    leave()


def s_files(b, sc, e, shots, key, until, quiet, want, reg, leave):
    key(b'XRAY MINE\r', False); until(lambda: 'MINE.BIN' in sc.text() and 'Esc quit' in sc.text()); quiet()
    want('a file', 'MINE.BIN', 'LDI  7B', 'SEQ')
    key(b'f'); key(b'  '); want('two steps, one beat each', '1 (*)', 'SEQ sets Q')
    leave(); quiet()
    for line, w in [(b'XRAY NONE\r', 'NONE.BIN'), (b'XRAY ANLTOS.PRG\r', 'That is an LTOS program'), (b'XRAY BIG\r', 'does not fit'), (b'XRAY -?\r', 'a raw 1802 program')]:
        n = len(b.u.out); key(line); until(lambda: bytes(b.u.out[n + 5:]).endswith(b'LTOS> '))
        o = bytes(b.u.out[n:]).decode('latin1')
        if w not in o.split('\n', 1)[-1] or 'THE CHIP' in o: e.append('%r: %r' % (line, o))


def s_real(b, sc, e, shots, key, until, quiet, want, reg, leave):
    c = b.c; lights = lambda: (c.io_out.get(4) or [None])[-1]
    c.io_in[4] = V.Const(0x3C)                       # the real switches
    key(b'XRAY 6\r', False); until(lambda: 'Esc quit' in sc.text() and 'Lesson 6' in sc.text()); quiet()
    for _ in range(9): b.u.q += b'+'
    key(b'r', False); until(lambda: False, 1_500_000)
    if c.io_out.get(4): e.append('the real LEDs written with O off')
    def tap(n):                                      # pressed for n instructions, then let go
        c.EF[3] = 1; until(lambda: False, n); c.EF[3] = 0
    tap(60_000)                                      # (shorter than a beat's drawing)
    if not until(lambda: '..** **..  3C' in sc.text(), 8_000_000): e.append('a tap on IN: no 3C on the lights\n' + sc.text())
    if not until(lambda: sc.row(4)[51:52] != '>' and any('>' in sc.row(r)[50:53] and 'BN4' in sc.row(r) for r in range(3, 10)), 8_000_000): e.append('a tap: not back at BN4\n' + sc.text())
    if c.io_out.get(4): e.append('the real LEDs written with O off')
    key(b'o', False)
    if not until(lambda: lights() == 0x3C, 4_000_000): e.append('O: 3C not on the real LEDs: %r' % lights())
    c.io_in[4] = V.Const(0x81); c.EF[3] = 1          # a switch moved; the button held
    if not until(lambda: lights() == 0x81, 8_000_000): e.append('held: 81 not on the real LEDs: %r\n%s' % (lights(), sc.text()))
    until(lambda: False, 6_000_000)
    if not any('B4' in sc.row(r) and 'BN4' not in sc.row(r) and '>' in sc.row(r)[50:53] for r in range(3, 10)): e.append('held: not waiting at B4\n' + sc.text())
    c.EF[3] = 0; until(lambda: False, 3_000_000)
    key(b's', False); until(lambda: 'in hex' in sc.text(), 4_000_000); key(b'42\r', False); until(lambda: False, 1_500_000); tap(60_000)   # typed: until a switch moves
    if not until(lambda: lights() == 0x42, 12_000_000): e.append('S 42: %r on the real LEDs\n%s' % (lights(), sc.text()))
    key(b' ', False); until(lambda: 'STOPPED' in sc.text(), 4_000_000); quiet()
    c.EF[3] = 1; until(lambda: False, 2_000_000)     # stopped: the button shows at once
    shots.append(sc.text())
    if 'EF 0 0 0 1' not in sc.row(16): e.append('stopped: EF4 not shown: %r' % sc.row(16))
    c.EF[3] = 0; key(b'o', False)
    if not until(lambda: lights() == 0, 4_000_000): e.append('O again: the LEDs not dark: %r' % lights())
    quiet(); leave(); quiet()
    n4 = len(c.io_out[4]); key(b'XRAY -o MINE\r', False)       # 7B, SEQ: Q at address 2
    until(lambda: 'MINE.BIN' in sc.text() and 'Esc quit' in sc.text()); quiet()
    if c.Q: e.append('-o: Q on before SEQ')
    key(b'f'); key(b'  ')
    if not c.Q: e.append('-o: SEQ, and the real Q is off\n' + sc.text())
    if set(c.io_out[4][n4:]) != {0}: e.append('-o: no OUT done, but the real LEDs got %r' % sorted(set(c.io_out[4][n4:])))
    key(b'b')
    if c.Q: e.append('-o: a step back, and the real Q is still on')
    key(b' '); leave(); quiet()
    if c.Q or lights(): e.append('after Esc: Q %r, LEDs %r' % (c.Q, lights()))
    key(b'XRAY -O 6\r', False)                       # an OUT done, then Q on: the LEDs keep the byte, Q its light
    if not until(lambda: 'Esc quit' in sc.text() and 'Lesson 6' in sc.text(), 8_000_000): e.append('-O 6: no lesson 6')
    quiet(); key(b'e', False); until(lambda: 'Put in memory' in sc.text(), 4_000_000); key(b'0 F8 10 A2 E2 64 7B 7A 30 05\r'); key(b'\r'); key(b'e', False)
    until(lambda: 'Put in memory' in sc.text(), 4_000_000); key(b'10 5A\r'); key(b'\x1b')
    key(b'0'); [key(b'+') for _ in range(5)]; key(b'r', False)
    if not until(lambda: lights() == 0x5A, 8_000_000): e.append('OUT, then a Q loop: %r on the real LEDs' % lights())
    n4 = len(c.io_out[4]); qs = set()
    until(lambda: qs.add(c.Q), 6_000_000)
    if len(set(map(bool, qs))) != 2 or set(c.io_out[4][n4:]) != {0x5A}: e.append('a Q loop after OUT 5A: Q %r, LEDs %r' % (qs, set(c.io_out[4][n4:])))


def s_guide(b, sc, e, shots, key, until, quiet, want, reg, leave):
    c = b.c; M = c.M; mid = lambda r: ''.join(sc.t[r - 1][20:49]).strip()
    prog = lambda n: bytes(M[0x6400:0x6400 + n])
    def see(what, *w):
        t = '\n'.join(mid(r) for r in range(2, 19))
        for x in w:
            if x not in t: e.append('%s: %r is not in the centre\n%s' % (what, x, sc.text()))
        if sc.over: e.append('%s: past column 79: %r' % (what, sc.over[0])); sc.over.clear()
        for r in range(2, 19):
            if sc.t[r - 1][18] != '|' or sc.t[r - 1][49] != '|': e.append('%s: row %d of the frame: %r' % (what, r, sc.row(r)))
    key(b'XRAY\r', False)
    if not until(lambda: 'or Esc.' in sc.text(), 12_000_000): e.append('the menu\n' + sc.text())
    shots.append(sc.text()); quiet()
    a = [r for r in range(15, 21) if 'Blink the Q light' in sc.row(r)]
    if len(a) != 1: e.append('the Q lesson is not in the menu\n' + sc.text()); return
    key(sc.row(a[0])[4:5].lower().encode(), False)
    if not until(lambda: 'Space: go on' in sc.text(), 20_000_000): e.append('Q: no lesson\n' + sc.text()); return
    quiet(); shots.append(sc.text()); see('page 1', 'THE LESSON', 'Q is an output of the 1802:', '7B  SEQ  turns Q on')
    if 'Lesson Q' not in sc.row(1): e.append('the title: %r' % sc.row(1))
    key(b'x'); see('a key that is not one', 'Q is an output')
    key(b' '); see('page 2', 'The 1802 starts at 0000 and'); 
    if 'output' in sc.text(): e.append('page 2: page 1 is still there')
    key(b'R'); until(lambda: 'Q is an output' in sc.text() and 'Space: go on' in sc.text(), 20_000_000); quiet(); see('R on a page', 'Q is an output of the 1802:')
    key(b' '); key(b' '); see('typing', 'Address 0000: type 7B', 'SEQ: turn Q on', '>'); shots.append(sc.text())
    key(b'z'); key(b'7'); see('one digit', '> 7'); key(b'\x08')
    if mid(15) != '>': e.append('Backspace: %r' % mid(15))
    key(b'7a'); see('7A for 7B', 'You typed 7A, which is REQ.', 'This step needs 7B, SEQ.', 'Address 0000: type 7B'); shots.append(sc.text())
    if prog(1) != b'\0': e.append('a wrong byte is in memory')
    key(b'7B'); see('7B', 'Right.', 'Address 0001: type 7A', 'REQ: turn Q off')
    if 'This step' in sc.text(): e.append('7B: the old mistake is still shown')
    if '0000 7B' not in sc.row(3) or 'SEQ' not in sc.row(3) or '0000 7B 00' not in sc.row(11): e.append('7B: not in PROGRAM and MEMORY\n' + sc.text())
    key(b'7a'); see('7A', 'Address 0002: type 30'); key(b'30'); see('30', 'Address 0003: type 00')
    key(b'05'); see('05 for the address', 'You typed 05.', 'This step needs 00.')
    if 'which' in sc.text(): e.append('an address named as an instruction')
    key(b'r'); until(lambda: 'Q is an output' in sc.text() and 'Space: go on' in sc.text(), 20_000_000); quiet()
    if prog(4) != bytes(4): e.append('R while typing: memory is not empty: %s' % prog(4).hex())
    def do():
        key(b' '); key(b' '); key(b'7b7a3000'); see('all typed', 'Right.', 'Address 0003: type 00', 'Space: go on')
        if prog(4) != bytes([0x7B, 0x7A, 0x30, 0]): e.append('memory: %s' % prog(4).hex())
        shots.append(sc.text()); key(b' '); see('the last page', 'Four bytes: a whole program.', 'Space: go on'); key(b' ', False); until(lambda: 'THE CHIP' in sc.text() and 'Esc quit' in sc.text() and 'Watch Q' in sc.text(), 20_000_000); quiet()
        if prog(2048) != bytes([0x7B, 0x7A, 0x30]) + bytes(2045): e.append('the sandbox before the run is not the 4 bytes and 0')
    do(); shots.append(sc.text()); want('the chip', 'Lesson Q', 'Press R to run it', '0002 30 00    BR   0000')
    key(b'  '); want('SEQ done', 'Q 1 (*)'); key(b'  '); want('REQ done', 'Q 0 ( )'); key(b'  '); want('BR done', 'STOPPED')
    key(b'b'); want('B', 'One instruction back')
    key(b'l'); want('L', 'Loaded again', '0000 7B')
    key(b'?', False); until(lambda: 'Any key goes back' in sc.text(), 12_000_000); quiet(); want('?', 'XRAY - the keys', 'a guided lesson: type it again', 'save the program in /BIN/RAW', 'Any key goes back'); shots.append(sc.text())
    key(b' ', False); until(lambda: 'Esc quit' in sc.text(), 12_000_000); quiet(); want('after ?', 'THE CHIP', 'Lesson Q'); key(b'b'); want('B after ?', 'No more steps back')
    key(b'+++++'); key(b'r', False); qs = set(); until(lambda: qs.add('Q 1 (*)' in sc.row(16)), 8_000_000)
    if len(qs) != 2: e.append('running: Q does not blink')
    key(b't', False)                                 # in the middle of the run
    if not until(lambda: 'Q is an output' in sc.text() and 'Space: go on' in sc.text(), 30_000_000): e.append('T: not back in the lesson\n' + sc.text())
    quiet(); see('T', 'THE LESSON'); do(); want('the second time', 'THE CHIP')
    leave(); quiet()
    key(b'XRAY 1\r', False); until(lambda: 'Esc quit' in sc.text() and 'Lesson 1' in sc.text()); quiet(); key(b't'); want('T in lesson 1', 'T is for a lesson where you type'); leave(); quiet()
    key(b'xray my.lsn\r', False)                     # one's own: no hints, an odd line, no empty line at the end, more than one byte on a C:
    if not until(lambda: 'Address 0010: type F8' in sc.text(), 20_000_000): e.append('MY.LSN\n' + sc.text()); return
    quiet(); key(b'f8557b'); see('MY.LSN', 'Right.', 'Space: go on'); key(b' ', False); until(lambda: 'THE CHIP' in sc.text() and 'Esc quit' in sc.text(), 20_000_000); quiet()
    if prog(0x14) != bytes(0x10) + bytes([0xF8, 0x55, 0x7B, 0]): e.append('MY.LSN: memory %s' % prog(0x14).hex())
    want('MY.LSN run', 'Lesson M'); leave(); quiet()
    key(b'XRAY /MINE2.LSN\r', False)                  # with a / in it: as it is
    if not until(lambda: 'Address 0000: type 7A' in sc.text() and 'Lesson M' in sc.text(), 20_000_000): e.append('/MINE2.LSN\n' + sc.text())
    quiet(); leave(); quiet()
    key(b'XRAY NONE.LSN\r', False)
    if not until(lambda: 'not found' in sc.text().lower() or 'no file' in sc.text().lower() or 'no such' in sc.text().lower(), 12_000_000): e.append('a .LSN that is not there: ' + sc.text())


def s_menu(b, sc, e, shots, key, until, quiet, want, reg, leave):
    M = b.c.M; prog = lambda n: bytes(M[0x6400:0x6400 + n]); L = lambda t: next((sc.row(r)[c - 1:c] for r in range(4, 22) for c in (5, 42) if sc.row(r)[c + 2:c + 2 + len(t)] == t), '')
    key(b'XRAY\r', False); until(lambda: 'or Esc.' in sc.text(), 20_000_000); quiet(); shots.append(sc.text())
    want('the menu', '1  Loading: every byte goes through D', '9  Multiplying', '(/LESSONS/XRAY)', 'An empty 1802', 'Programs in /BIN/RAW')
    got = [(L(t), t) for t in ('Blink the Q light', 'Mine', 'NONAME.LSN')]
    if [g for g, _ in got] != ['C', 'A', 'B']: e.append('the lessons in the menu: %r\n%s' % (got, sc.text()))     # MY, NONAME, QLIGHT: in order of the files' names
    if 'HIDDEN' in sc.text() or 'NOTES' in sc.text(): e.append('a file that is no lesson is listed')
    if sc.over: e.append('the menu: past column 79 %r' % sc.over[0]); sc.over.clear()
    key(b'z'); key(b'd'); want('a letter that is none', 'An empty 1802')
    key(b'a', False)
    if not until(lambda: 'Address 0010: type F8' in sc.text(), 20_000_000): e.append('A: not MY.LSN\n' + sc.text())
    quiet(); leave(); quiet()
    key(b'XRAY\r', False); until(lambda: 'or Esc.' in sc.text(), 20_000_000); quiet(); key(b'n', False)
    until(lambda: 'Esc quit' in sc.text(), 20_000_000); quiet(); want('N', 'your own code', 'Empty. E: an address', 'THE CHIP'); shots.append(sc.text())
    if prog(2048) != bytes(2048): e.append('N: not empty')
    key(b'e'); key(b'0 7b 7a\r'); want('E: the first line', '0002 the next bytes', 'SEQ', 'REQ'); key(b'30 00\r'); want('E: the second', '0004 the next bytes', 'BR   0000'); shots.append(sc.text()); key(b'\r')
    want('E: the end', 'Esc quit')
    if prog(5) != bytes([0x7B, 0x7A, 0x30, 0, 0]): e.append('typed: %s' % prog(5).hex())
    key(b'  '); want('it runs', 'Q 1 (*)'); key(b't'); want('T in it', 'T is for a lesson')
    leave(); quiet()
    key(b'XRAY\r', False); until(lambda: 'or Esc.' in sc.text(), 20_000_000); quiet(); key(b'p', False)
    if not until(lambda: 'Esc to go back' in sc.text() and 'UPDOWN' in sc.text(), 12_000_000): e.append('P\n' + sc.text())
    quiet(); shots.append(sc.text()); want('P', 'A  COUNTDN', 'B  COUNTUP', 'C  LOCK', 'D  SINE', 'E  UPDOWN')
    if sc.over: e.append('P: past column 79 %r' % sc.over[0]); sc.over.clear()
    key(b'\x1b', False); until(lambda: 'An empty 1802' in sc.text() and 'or Esc.' in sc.text(), 20_000_000); quiet(); want('Esc from P', '1  Loading', 'Blink the Q light')
    key(b'p', False); until(lambda: 'Esc to go back' in sc.text() and 'UPDOWN' in sc.text(), 12_000_000); quiet(); key(b'b', False)
    until(lambda: 'Esc quit' in sc.text(), 20_000_000); quiet(); want('COUNTUP', 'an 1802    COUNTUP.BIN  ', 'THE CHIP'); shots.append(sc.text())
    d = open(os.path.join(HERE, 'raw', 'COUNTUP.BIN'), 'rb').read()
    if prog(2048) != d + bytes(2048 - len(d)): e.append('COUNTUP.BIN is not in the sandbox')
    key(b'l'); want('L', 'Loaded again'); leave(); quiet()
    key(b'XRAY MINE\r', False)                       # LTOS as it was: a file in the folder one is in
    if not until(lambda: 'MINE.BIN' in sc.text() and 'Esc quit' in sc.text(), 20_000_000): e.append('after the lists: XRAY MINE\n' + sc.text())


def s_save(b, sc, e, shots, key, until, quiet, want, reg, leave):
    M = b.c.M; prog = lambda n: bytes(M[0x6400:0x6400 + n])
    def menu(k):
        key(b'XRAY\r', False); until(lambda: 'or Esc.' in sc.text(), 20_000_000); quiet(); key(k, False)
        until(lambda: 'Esc quit' in sc.text() and 'THE CHIP' in sc.text(), 20_000_000); quiet()
    def save(name, *w):
        key(b'w', False); until(lambda: 'Save it in /BIN/RAW as:' in sc.row(24)); quiet(); want('W', 'Save it in /BIN/RAW as:'); key(name, False); until(lambda: 'Save it' not in sc.row(24) and all(x in sc.text() for x in w), 6_000_000); quiet(); want('W ' + repr(name), *w)
    menu(b'n'); key(b'w'); want('W with nothing typed', 'Nothing to save yet')
    key(b'e'); key(b'0 7b 7a 30 00\r'); key(b'\r'); key(b'w'); want('W', '0003 is its last byte. Save it in /BIN/RAW as:'); shots.append(sc.text())
    key(b'\r'); want('W, Enter alone', 'Esc quit'); key(b'w'); key(b'\x1b'); want('W, Esc', 'Esc quit', 'your own code')
    save(b'toolongname\r', 'Not saved: not a name'); save(b'/nodir/x\r', 'Not saved: not a name'); save(b'lock\r', 'protected'); save(b'dir.bin\r', 'a folder')
    save(b'blink\r', 'Saved.', 'an 1802    BLINK.BIN  ', 'THE CHIP'); shots.append(sc.text())
    if prog(5) != bytes([0x7B, 0x7A, 0x30, 0, 0]): e.append('saving changed the program: %s' % prog(5).hex())
    key(b'b'); want('B', 'No more steps back')
    key(b'e'); key(b'0 ff\r'); key(b'\r'); key(b'l'); want('L', 'Loaded again')
    if prog(2048) != bytes([0x7B, 0x7A, 0x30]) + bytes(2045): e.append('L after saving: %s' % prog(8).hex())
    key(b'  '); want('it runs', 'Q 1 (*)'); key(b'e'); key(b'2 30 02\r'); key(b'\r')
    save(b'blink\r', 'That file is there already'); key(b'n\r'); want('no', 'Not saved.')
    key(b'l'); want('not replaced', '0002 30 00    BR   0000'); key(b'e'); key(b'2 30 02 00 00 38\r'); key(b'\r')
    save(b'BLINK.BIN\r', 'That file is there already'); key(b'y\r', False); until(lambda: 'Saved.' in sc.text()); quiet(); want('yes', 'Saved.'); key(b'l')
    if prog(8) != bytes.fromhex('7b7a300200003800'): e.append('replaced: %s' % prog(8).hex())
    leave(); quiet()
    menu(b'3'); save(b'/les3.xyz\r', 'Saved.', 'Lesson 3'); leave(); quiet()     # a lesson stays one; a path as it is
    key(b'XRAY /LES3.XYZ\r', False); until(lambda: 'LES3.XYZ' in sc.text() and 'Esc quit' in sc.text(), 20_000_000); quiet()
    if prog(11) != bytes.fromhex('f805a7182787 3a033008'.replace(' ', '')) + b'\0': e.append('LES3.XYZ: %s' % prog(11).hex())
    leave(); quiet()
    key(b'XRAY\r', False); until(lambda: 'or Esc.' in sc.text(), 20_000_000); quiet(); key(b'p', False); until(lambda: 'Esc to go back' in sc.text() and 'UPDOWN' in sc.text(), 12_000_000); quiet()
    want('/BIN/RAW after it', 'A  BLINK.BIN'); key(b'a', False); until(lambda: 'Esc quit' in sc.text(), 20_000_000); quiet(); want('BLINK from P', 'BLINK.BIN', 'SEQ'); shots.append(sc.text()); leave()
    img = V.image(b.cf, 16384) if hasattr(b, 'cf') else None
    if img:
        o = P2.mac(img, lambda m: tuple(open(f, 'rb').read() if os.path.exists(f) else None for f in (os.path.join(m, 'BIN', 'RAW', 'BLINK.BIN'), os.path.join(m, 'LES3.XYZ'))))[1]
        if o != (bytes.fromhex('7b7a3002000038'), bytes.fromhex('f805a71827873a033008')): e.append('the Mac reads %r' % (o,))
    else: e.append('(no card to look at)')


def s_manex(b, sc, e, shots, key, until, quiet, want, reg, leave):
    key(b'XRAY /MANEX.LSN\r', False); until(lambda: 'Space: go on' in sc.text(), 20_000_000); quiet(); want('page 1', '7B is SEQ: it turns on Q.', '30 01 jumps to itself: stop.')
    key(b' '); want('page 2', 'Now you.', 'Address 0000: type 7B', 'SEQ: turn Q on'); key(b'7b3001'); want('typed', 'Address 0002: type 01', 'BR 01: stay here')
    key(b' ', False); until(lambda: 'THE CHIP' in sc.text() and 'Esc quit' in sc.text(), 20_000_000); quiet(); want('the chip', 'Press R. Q comes on and stays on.', '0001 30 01    BR   0001'); shots.append(sc.text())
    key(b'+++++'); key(b'r', False); until(lambda: 'It jumps to itself' in sc.text(), 12_000_000); quiet(); want('run', 'It jumps to itself', 'Q 1 (*)'); leave()


PARTS = {"the manual's example lesson": s_manex, 'W: the program saved in /BIN/RAW': s_save, 'the menu: lessons, an empty 1802, /BIN/RAW': s_menu, 'a guided lesson: QLIGHT.LSN, mistakes and all': s_guide, 'lesson 3 from the menu, every key': s_lesson3, 'lesson 6: the switches and EF4': s_lesson6, 'files, good and bad': s_files, 'the real IN button, switches, LEDs and Q light': s_real}


def lessons(e):
    """Each lesson run on cpu1802.py: the answers its text promises."""
    L = {n[1:]: b for n, _, _, b in xray_gen.lessons()}
    def run(n, steps=2000):
        c = CPU(bytearray(L[n] + bytes(0x800 - len(L[n])) + bytes(0xF800)))
        for _ in range(steps): c.step()
        return c
    c = run('LOAD'); chk = [('LOAD', c.M[0x30:0x32] == b'AB' and c.D == 0x41 and c.R[5] == 0x30)]
    c = run('ADD'); chk.append(('ADD', c.M[0x32:0x34] == b'\x2c\x01'))
    c = run('LOOP'); chk.append(('LOOP', c.R[8] == 5))
    c = run('TABLE'); chk.append(('TABLE', c.M[0x36] == 0x9A))
    c = run('LIGHTS'); chk.append(('LIGHTS', c.io_out[4][:9] == [1, 2, 4, 8, 16, 32, 64, 128, 1]))
    c = run('CALL'); chk.append(('CALL', c.R[7] & 255 == 20))
    c = run('STACK'); chk.append(('STACK', c.R[7] == 0x1234 and c.R[2] == 0x3F))
    c = run('TIMES'); chk.append(('TIMES', c.R[7] == 42))
    e += ['lesson %s: wrong answer' % n for n, ok in chk if not ok]


JOB = {}


def work(j):
    b = JOB['b']                                     # (its own copy: the process is a fork)
    return session(b, j)[:2] if isinstance(j, str) else chip(b, JOB['S'], j, JOB['n'])


def main():
    v = '-v' in sys.argv; states = int(sys.argv[sys.argv.index('-n') + 1]) if '-n' in sys.argv else 6
    PRG = build.prg('xray'); _, S = build.assemble('xray')
    ok = True
    def report(label, e):
        nonlocal ok
        print('%s: %s' % (label, 'OK' if not e else 'FAIL')); [print('    ' + x) for x in e[:25]]; ok &= not e; sys.stdout.flush()
    e = []; lessons(e); report('the lessons\' own answers', e)
    raw = bytes([0xF8, 0x7B, 0x7B, 0x30, 0x03])
    JOB.update(S=S, n=states, b=booted(card(PRG, [('MINE.BIN', raw), ('LESSONS/XRAY/MY.LSN', b'N:Mine\n# a note\nT:Three bytes.\nA:0010\nC:F8 55 7B'), ('MANEX.LSN', manlesson()), ('MINE2.LSN', b'N:Two\nT:One byte.\nC:7A\n'), ('BIG.BIN', bytes(2049)), ('LESSONS/XRAY/NONAME.LSN', b'T:No name.\n'), ('LESSONS/XRAY/NOTES.TXT', b'N:Notes\n')] + [('BIN/RAW/' + n, open(os.path.join(HERE, 'raw', n), 'rb').read()) for n in ('UPDOWN.BIN', 'SINE.BIN', 'COUNTUP.BIN', 'COUNTDN.BIN')] + [('BIN/RAW/README.TXT', b'x'), ('BIN/RAW/LOCK.BIN', b'x'),
                                                  ('ANLTOS.PRG', bytes([0x30, 0, 0, 9, 0x30, 0]) + b'\xD5')])))
    if '--sessions' in sys.argv:                     # only these: no opcodes
        with multiprocessing.get_context('fork').Pool(6, maxtasksperchild=1) as pool:
            for p, (se, shots) in [(p, x.get()) for p, x in [(p, pool.apply_async(work, (p,))) for p in PARTS if sys.argv[-1] in p or sys.argv[-1][0] == '-']]:
                report('a session - ' + p, se)
                if v: print('\n=====\n'.join(shots))
        return ok
    jobs = list(PARTS) + [list(range(256))[i::32] for i in range(32)]
    with multiprocessing.get_context('fork').Pool(max(2, min(8, (os.cpu_count() or 4) // 2)), maxtasksperchild=1) as pool:
        ops = pool.map_async(work, jobs[len(PARTS):], chunksize=1)
        ses = [(p, pool.apply_async(work, (p,))) for p in PARTS]
        e, lines, n, k = [], {}, 0, 0
        for a, l, bt in ops.get(): e += a; lines.update(l); n += bt[0]; k += bt[1]
        SES = [(p, x.get()) for p, x in ses]
    report('256 opcodes x %d states against cpu1802.py: the chip, its memory, LTOS untouched, the screen, one step back' % states, e)
    for p, (se, shots) in SES:
        report('a session - ' + p, se)
        if v: print('\n'.join(shots))
    print('    (%d instructions of the Elf2K to draw a beat)' % (n // max(k, 1)))
    if v:
        for op in sorted(lines): print('%02X %s\n   %s' % (op, *lines[op]))
    print('\nXRAY: %s' % ('ALL PASS' if ok else 'FAIL'))
    return ok


if __name__ == '__main__':
    sys.exit(0 if main() else 1)
