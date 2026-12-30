# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""XRAY -m STELLAR's machine (xraystl.asm) against the real STELLAR firmware (V0061.39 in cpu1802.py): random programs made of
its 67 opcodes run on both (RAND apart, whose numbers are its own); every register, Acc, MA, remainder, DA, Test, Carry, the memory, what is printed and where the program ends must be
the same, and after every step B must put all of it back as it was. Then the program itself on LTOS: the menu, every lesson typed and run, a step back, a .STL, the messages.
    python3 LTOS/verify_xraystl.py [-n programs] [-m: the machine only] [-s: the screens only]
"""
import os, random, sys
from concurrent.futures import ProcessPoolExecutor
HERE = os.path.dirname(os.path.abspath(__file__))
for d in (HERE, os.path.join(HERE, '..', 'Firmware-Math'), os.path.join(HERE, '..', 'SC')):
    if d not in sys.path: sys.path.insert(0, d)
from cpu1802 import CPU
SBOX, VARS = 0x6000, 0x7700
END = 0x480                                     # F0 00 00; the data from $500 to $6FF
SPC, STF, SCF, SCSN, SHALT, VERR = 0x2E, 0x2C, 0x2D, 0x30, 0x31, 0x8C


class Mine:
    """STEP, called as XRAYSTL.PRG calls it."""
    def __init__(s, mem, syms):
        from tsn_verify import SCRT
        s.m = bytearray(65536); s.y = syms
        for a, v in mem.items(): s.m[a] = v
        s.m[0x0100:0x0100 + len(SCRT)] = SCRT
        s.call('RESET')

    def call(s, name):
        c = CPU(s.m); m = c.M if hasattr(c, 'M') else s.m
        m[0x0200:0x0204] = bytes([0xD4, s.y[name] >> 8, s.y[name] & 255, 0x00])
        c.R[2], c.R[3], c.R[4], c.R[5], c.P, c.X = 0x7DFF, 0x0200, 0x0101, 0x0113, 3, 2
        c.R[10] = VARS
        for _ in range(900000):
            if not c.step(): break
        else: raise SystemExit('%s does not end' % name)
        assert c.R[2] == 0x7DFF, '%s: the stack' % name
        s.m = m

    def back(s):
        """B's own code, up to where it draws: the memory and the machine as they were before the last step (None: it cannot)."""
        c = CPU(bytearray(s.m)); m = c.M           # (a copy: the run goes on from where it was)
        c.R[2], c.R[3], c.R[4], c.R[5], c.P, c.X = 0x7DFF, s.y['KBACK'], 0x0101, 0x0113, 3, 2
        c.R[10] = VARS
        for _ in range(900000):
            if c.P == 3 and c.R[3] == s.y['ROW23']: return None
            if c.P == 3 and c.R[3] == s.y['SAVEO']: return bytes(m)
            c.step()
        raise SystemExit('KBACK does not end')

    def w(s, a, n=2): return int.from_bytes(s.m[VARS + a:VARS + a + n], 'big')
    def put(s, a, b): s.m[SBOX + a:SBOX + a + len(b)] = bytes(b)

    def state(s):
        o = s.m[s.y['OUTB']:s.y['OUTB'] + 84]
        return dict(R=[s.w(2 * i) for i in range(16)], Acc=s.w(0x20), MA=s.w(0x22, 4), rem=s.w(0x26), DA=s.w(0x28, 4),
                    T=s.m[VARS + STF], C=s.m[VARS + SCF], PC=s.w(SPC), mem=bytes(s.m[SBOX + 0x500:SBOX + 0x700]))


OPS = {}                                        # opcode -> how to make its operands
def op(*codes):
    def f(g):
        for c in codes: OPS[c] = g
        return g
    return f
w2 = lambda v: [v >> 8 & 255, v & 255]
rn = lambda r: r.randrange(16)
def val(r): return r.choice([0, 1, 2, 255, 256, 0x7FFF, 0x8000, 0xFFFF, r.randrange(65536), r.randrange(300)])
@op(0x11, 0x86)
def _(r, m): return [r.choice([0, 0, 1, 2]) << 4 | rn(r)] + w2(r.choice([val(r), m.w(2 * rn(r)), r.randrange(0x500, 0x6F0)]))
@op(0x8C, 0x21, 0x22)
def _(r, m): return [r.choice([0, 0, 1, 2]) << 4 | rn(r)]
@op(0x10, 0x4E, 0x4F)
def _(r, m): return w2(val(r))
@op(0x81)
def _(r, m): return w2(r.choice([m.w(0x20), val(r)]))
@op(0x23)
def _(r, m): return [r.choice([0, 0, 1, 2]), r.randrange(256)]
@op(0x25, 0x27, 0xC4, 0xC9, 0xCB, 0xCC, 0x24, 0x6E)
def _(r, m): return []
@op(0x20)
def _(r, m): return [1]
@op(0x42, 0x43, 0x46, 0x49, 0x72, 0x72, 0x73)
def _(r, m): return [rn(r)]
@op(0x52, 0x53)
def _(r, m): return [rn(r)] + w2(val(r))
@op(0x50, 0x51)
def _(r, m): return [r.randrange(256), rn(r)]
@op(0x4D, 0x87, 0x88, 0x89, 0x44, 0x45, 0x4A)
def _(r, m): return [r.randrange(256)]
@op(0x2E, 0x2F)
def _(r, m): x = rn(r); return [x] + w2(r.randrange(0x500, 0x700) - m.w(2 * x))
def ptr(r, m):                                  # a register that points to the data, if there is one
    l = [i for i in range(16) if 0x500 <= m.w(2 * i) < 0x6FC]
    return r.choice(l) if l else rn(r)
@op(0x39)
def _(r, m): return [r.choice([1, 2]), ptr(r, m) << 4 | rn(r)]
@op(0x3A)
def _(r, m): return [r.choice([1, 2]), rn(r) << 4 | ptr(r, m)]
@op(0x35)
def _(r, m): z = r.randrange(3); return [r.randrange(1, 3 if z == 0 else 5), z << 4 | ptr(r, m)]
@op(0x36)
def _(r, m): z = r.randrange(3); return [r.randrange(1, 3 if z == 0 else 5), z << 4 | ptr(r, m)]
@op(0x32)
def _(r, m): return [ptr(r, m)] + w2(val(r))
@op(0x63, 0x64, 0x65)
def _(r, m): z = r.randrange(2); return [z << 4 | rn(r)] + (w2(val(r)) if z else [])
@op(0x60)
def _(r, m): return [r.choice([0, 0, 1, 2]) << 4 | r.randrange(4)]
@op(0x6B)
def _(r, m): return [r.randrange(3) << 4 | rn(r)]
@op(0xC0, 0xC7, 0xF2)
def _(r, m): return [1]
@op(0x3B)
def _(r, m): return [ptr(r, m) << 4 | ptr(r, m), r.choice([0, 1, 2, 3, 8, r.randrange(256)])]
@op(0xFB)
def _(r, m): return [ptr(r, m) << 4 | ptr(r, m), r.randrange(256)]
@op(0xCA)
def _(r, m): return [r.randrange(32, 127)]
@op(0xC1)
def _(r, m): return [ptr(r, m)]


def see(m, keys, c):
    """SERST looks if a key waits; it does not take it."""
    m.m[m.y['KIN']] = keys[0] if keys and c == 0xCC else 0


def program(seed, mem, syms):
    """A random program, made step by step on our machine -> (its bytes, the keys)."""
    r = random.Random(seed); m = Mine(mem, syms)
    data = bytearray(r.randrange(256) if r.random() < .6 else 0 for _ in range(0x200)); m.put(0x500, data)
    prog = bytearray(0x480); used = set(); labels = {}
    keys = [r.randrange(33, 127) for _ in range(r.choice([0, 1, 2, 3, 600]))]; left = list(keys)
    code = [0xCD]
    for i in range(16):
        code += [0x11, i] + w2(r.randrange(0x500, 0x6F0) if i in (1, 2, 3, 4) else val(r))
    code += [0x10] + w2(val(r))
    def put(a, b): prog[a:a + len(b)] = bytes(b); used.update(range(a, a + len(b))); m.put(a, b)
    put(0, code); m.put(END, [0xF0, 0, 0]); n = 0
    lab = m.y['LAB']
    while 1:
        n += 1; pc = m.w(SPC)
        if pc not in used:
            if n > 90 or pc > END - 40 or any(a in used for a in range(pc, pc + 12)): break         # (0 there: HALT)
            snap = bytes(m.m)
            c = r.choice(list(OPS) * 2 + [0xA0, 0xA1, 0xA2, 0xA3, 0xB0, 0xB4, 0xB3, 0xBD, 0xBE, 0xBE])
            if c in OPS: b = [c] + OPS[c](r, m)
            else:
                to = pc + r.randrange(3, 25) if c != 0xBD else pc + r.randrange(60, 100)
                if to > END - 40 or any(a in used for a in range(to, to + 12)): continue
                if c in (0xA2, 0xA3, 0xB4):
                    k = r.randrange(1, 256)
                    if k in labels: continue
                    b = [c, k]
                    if to < pc + 2: continue
                    labels[k] = to; put(to, [0xB3, k]); m.m[lab + 2 * k:lab + 2 * k + 2] = bytes(w2(to))
                elif c == 0xB3:
                    k = r.randrange(1, 256)
                    if k in labels: continue
                    labels[k] = pc; b = [c, k]
                elif c == 0xBE: b = [c, 0]
                else: b = [c] + w2(to)
            m.put(pc, b); see(m, left, c)
            m.call('STEP')
            if m.m[VARS + SHALT] == 2 and not left: m.m = bytearray(snap); continue      # (no key would ever come)
            e = m.m[VARS + VERR]
            if e in (20, 23, 24, 25, 26, 12) or (e and r.random() < .9):     # one the firmware is not asked about
                m.m = bytearray(snap); continue
            put(pc, b)
        else:
            c = prog[pc]; see(m, left, c); m.call('STEP'); e = m.m[VARS + VERR]
            if m.m[VARS + SHALT] == 2 and not left: return program(seed + 1000000, mem, syms)
        if e or n > 400: break
        if m.m[VARS + SHALT] == 2:
            m.m[m.y['KIN']] = left.pop(0); m.call('STEP')
    return bytes(prog) + bytes([0xF0, 0, 0]) + bytes(0x500 - END - 3) + bytes(data), bytes(keys)


def replay(prog, keys, mem, syms):
    """The whole program from its START -> (the state at its end, what it printed, the error)."""
    m = Mine(mem, syms); m.put(0, prog); keys = list(keys); out = bytearray(); undo = ''
    CS = syms['CS']; same = lambda b: (bytes(b[VARS:VARS + 0x40]), bytes(b[SBOX:SBOX + 0xC00]), b[CS:CS + 2 * b[VARS + SCSN]], b[syms['PSTK']:syms['PSTK'] + b[VARS + syms['SSP']]])
    for _ in range(500):
        pc = m.w(SPC); c = prog[pc]
        if c == 0xC9: out.append(m.m[VARS + 0x21])
        if c == 0xCA: out.append(m.m[SBOX + pc + 1])
        if c == 0xC1:
            a = m.w(2 * (m.m[SBOX + pc + 1] & 15))
            while m.m[SBOX + a]: out.append(m.m[SBOX + a]); a += 1
        if c == 0x6E:
            da = '%08X' % m.w(0x28, 4); out += bytes(0x30 + int(d, 16) for d in da.lstrip('0') or '0')
        see(m, keys, c); was = same(m.m)
        m.call('ONE')
        if m.m[VARS + SHALT] == 2: m.m[m.y['KIN']] = keys.pop(0); was = same(m.m); m.call('ONE')
        if m.m[VARS + VERR]: break
        b = m.back()
        if b is None:
            if c != 0xFB: undo = undo or '%02X at %04X' % (c, pc)
        elif same(b) != was: undo = undo or '%02X at %04X: %s' % (c, pc, [i for i, (x, y) in enumerate(zip(same(b)[0], was[0])) if x != y])
        if m.m[VARS + SHALT] == 1: break
    if undo: print('    B does not take back', undo)
    assert not undo
    return m.state(), bytes(out), m.m[VARS + VERR]


FW = {}
def one(a):
    seeds, mem, syms = a
    import opcode_sweep as S
    if not FW: FW['i'] = S.image('39')
    bad = []; ran = {}
    for seed in seeds:
        prog, keys = program(seed, mem, syms); me, out, err = replay(prog, keys, mem, syms)
        c = S.boot(FW['i'], [(0x4000 + i, b) for i, b in enumerate(prog + bytes(0x100))] + [(0x5000, 0), (0x6000, 0), (0x7000, 0)], keys=keys)
        for _ in range(3_000_000):
            if not c.step() or c.R[c.P] == S.EXIT_IDL + 1: break
        M = c.M; g = lambda a, n=2: int.from_bytes(M[0x3000 + a:0x3000 + a + n], 'big')
        it = dict(R=[g(2 * i) for i in range(16)], Acc=g(0x20), MA=g(0x68, 4), rem=g(0x6C), DA=g(0x28, 4), T=M[0x3045], C=M[0x3048],
                  PC=g(0x31) - 0x4000, mem=bytes(M[0x4500:0x4700]))
        ser = bytes(c.io_out.get(3, []))
        if bool(err) != bool(M[0x304F]) or err and err != M[0x304F]: bad.append('%d: error %d, the firmware %d (at %04X)' % (seed, err, M[0x304F], me['PC']))
        d = [k for k in it if it[k] != me[k] and not (err and k in ('PC', 'MA', 'rem'))]
        if out != ser: bad.append('%d: printed %r, the firmware %r' % (seed, out[:40], ser[:40]))
        if d: bad.append('%d (at %04X, %s): %s' % (seed, me['PC'], prog[max(0, me['PC'] - 8):me['PC'] + 3].hex(), '; '.join(
            '%s %s, the firmware %s' % (k, me[k] if k not in ('R', 'mem') else [(i, hex(x)) for i, x in enumerate(me[k]) if x != it[k][i]][:4],
                                        it[k] if k not in ('R', 'mem') else [(i, hex(x)) for i, x in enumerate(it[k]) if x != me[k][i]][:4]) for k in d)))
    return bad


def machine(n):
    import build
    mem, syms = build.assemble('xraystl')
    jobs = 8
    with ProcessPoolExecutor(jobs) as p:
        bad = sum(p.map(one, [(list(range(i, n, jobs * 4)), mem, syms) for i in range(jobs * 4)]), [])
    for b in bad[:12]: print('   ', b)
    print('the machine against the firmware: %s (%d random programs)' % ('OK' if not bad else '%d DIFFER' % len(bad), n))
    return not bad


def screens():
    """XRAY -m STELLAR on LTOS, in the web Elf2K."""
    import re, webcard as W
    from concurrent.futures import ThreadPoolExecutor
    rep = W.Report('XRAY -m STELLAR'); W.base()
    last = lambda t: W.Screen(t[t.rindex('\x1b[2J'):]).text()
    G = ('LTOS> ', '')
    def go(n, more=(), files={}): return W.steps(files, [('LTOS> ', 'XRAY -m STELLAR %s\r' % n)] + list(more))[0]
    les = [open(os.path.join(HERE, 'lessons', 'STELLAR', '%d.LSN' % i)).read() for i in range(1, 10)]
    def typed(n):                               # lesson n's pages gone through, its bytes put in with Enter
        t = les[n - 1]; pages = len(re.findall(r'\n\n', t))
        return [('go on', '\r')] * pages + [('32m%04X' % a, '\r') for a in addrs(t)] + [('go on', '\r'), ('Ready', '')]
    def addrs(t):
        a = 0; o = []
        for l in t.split('\n'):
            if l[:2] == 'A:': a = int(l[2:], 16)
            if l[:2] in ('C:', 'D:'):
                if l[0] == 'C': o.append(a)
                a += len(bytes.fromhex(l[2:].replace(' ', '')))
        return o
    fast = [('@0.1', '++++'), ('Speed 9', '')]
    jobs = []
    def job(name, f): jobs.append((name, f))
    end = {1: ['R1 0020', 'HELLO'], 2: ['R1 1234', 'R2 1234', 'R3 1234', '03E8 (1000)'], 3: ['R1 0005', 'TRUE'], 4: ['R1 0000', 'TRUE'],
           5: ['R3 006B', 'R4 FFA3', '00000E', 'rem   0002', '0002 (2)'], 6: ['0040 06 0B 10 15'] , 7: ['R1 000C'], 8: [' <a>'], 9: ['HIGHER LOWER YES!']}
    for n in range(1, 10):
        def f(n=n):
            st = typed(n) + fast + [('@0.2', 'R')] + {8: [('waits', 'a'), ('waits', 'Q')], 9: [('waits', 'A'), ('waits', 'Z'), ('waits', 'K')]}.get(n, [])
            t = go(n, st + [('has ended', ''), ('@0.3', '')]); s = last(t)
            return [x for x in end[n] if x not in '\n'.join(s)] or len([l for l in s if len(l) > 79]) or (n == 4 and 'GTL 01>0005' not in t), '\n'.join(s)
        job('lesson %d: typed, run' % n, f)
    regs = lambda s: [l[34:] for l in s[3:12]] + [l[:55] for l in s[13:21]]
    for n, a, b in ((7, 3, 1), (6, 7, 1), (1, 1, 1), (5, 2, 1), (5, 7, 1)):
        def f(n=n, a=a, b=b):
            x = regs(last(go(n, typed(n) + [('@0.7', ' ')] * a + [('@0.8', '')])))
            y = regs(last(go(n, typed(n) + [('@0.7', ' ')] * (a + b) + [('@0.7', 'b')] * b + [('step back', ''), ('@0.8', '')])))
            return x != y, '\n'.join(x) + '\n--\n' + '\n'.join(y)
        job('lesson %d: step %d, and a step back' % (n, a + b), f)
    def f():                                    # a space between the bytes: as they are typed, and in PROGRAM (the longest instruction fits too)
        t = go(1, typed(1)); x = last(go('X.STL', [('Ready', '')], {'/X.STL': bytes.fromhex('CD35010135022386210005110FFFFF2F01004000F00000')}))
        rows = [l[:36] for l in x[3:11]]; s = '\n'.join([l.rstrip() for l in rows])
        return '11 01 00 20\r' not in re.sub(r'\x1b\[[\d;]*[A-Za-z]', '', t).replace('\n', '\r') or any(w not in s for w in (
            ' 0001 35 01 01    COPYIMXA 1 Acc R1', '86 21 00 05', '11 0F FF FF LOADXI RF FFFF', '2F 01 00 40 WRITEIDX R1 0040')) or 'MACHINE' not in x[2][36:], s
    job('a space between the bytes', f)
    def f():                                    # by hand: a wrong digit is not taken (a beep)
        t = go('1', [('go on', '\r'), ('0000', 'x'), ('@0.2', 'c'), ('@0.2', 'c'), ('@0.2', 'd'), ('LOADXI:', '1101'), ('@0.2', '0020'), ('PRINTSTR:', 'c101'), ('HALT', '00'), ('end mark', 'f00000'), ('go on', ' '), ('Ready', ' '), ('look through', ''), ('@0.3', '')])
        s = '\n'.join(last(t)); return t.count('\x07') != 2 or '0000 CD 11 01 00 20 C1 01 00\n' not in re.sub(' +\n', '\n', s) or 'START : look' not in s, s
    job('bytes typed by hand', f)
    def f():
        t = go('', [('NAME.STL', '4'), ('32m0000', '\x1b'), ('NAME.STL', '\x1b'), G]); u = [l for l in t.split('\r\n')]
        return not all(any(('  %d  ' % (i + 1)) + les[i][2:].split('\n')[0] in l for l in u) for i in range(9)) or 'Labels \x1b' not in t, t[-1500:]
    job('the menu, Esc', f)
    def f():
        s = last(go('6', typed(6) + [('@0.1', 'm'), ('hex digits', '0123'), ('@0.6', '?'), ('A key goes on', ' '), ('@1.5', '')])); s = '\n'.join(s)
        return '\n 0120 00' not in s or 'Ready' not in s, s
    job('M, ?', f)
    def f():                                    # one's own lesson, and T (the lesson again), 0 (from the start)
        own = b'N:Mine\r\nT:Two.\r\nA:0000\r\nC:CD\r\nC:42 05\r\nH:add\r\nC:00\r\nC:F0 00 00\r\n'
        t = go('/DOCS/MY.LSN', [('0000', '\r'), ('0001', '\r'), ('0003', '\r'), ('0004', '\r'), ('go on', '\r'), ('Ready', ' '), ('look', ' '), ('was 0000', '0'), ('Ready', 't'), ('Two.', ''), ('0000', '\x1b'), ('@1', '')], {'/DOCS/MY.LSN': own})
        return 'STELLAR  Mine' not in t or 'R5 was 0000, now 0001' not in t, t[-900:]
    job('NAME.LSN, 0, T', f)
    def f():                                    # the new ones on the screen: the stack, a decimal number printed, B twice, K and SERST
        p = bytes.fromhex('CD 11011234 7201 FB2341 2201 6B00 6E CC 00 F00000')
        st = [('Ready', '')] + [('@0.7', ' ')] * 7 + [('@0.7', 'b'), ('step back', ''), ('@0.7', 'b'), ('no more', '')]
        x = go('N.STL', st + [('@0.5', '')], {'/N.STL': p}); y = go('N.STL', st + [('@0.5', ' '), ('@0.7', 'k'), ('for the program', 'q'), ('@0.7', ' '), ('@0.9', '')], {'/N.STL': p})
        a, b = ['\n'.join(last(t)) for t in (x, y)]; n = lambda s: s.count('4660')
        return 'A step back, to 000E: OUTDEC' not in a or 'TRUE' not in b or 'Stack 1234' not in ' '.join(b.split()) or n(b) != n(a) + 1, a + "\n--\n" + b
    job('new opcodes, B twice, K', f)
    def f():
        import tsc
        p = tsc.compile_text('void main() { print("Hi"); }'); p = p if isinstance(p, bytes) else bytes(p)
        t = go('H.STL', [('Ready', '')] + fast + [('@0.2', 'R'), ('@6', '')], {'/H.STL': p}); s = '\n'.join(last(t))
        return 'has ended' not in s or ' Hi' not in s or 'H.STL' not in s, s
    job('a .STL made by SC', f)
    def f():                                    # XRAY's program is not left in STELLAR's machine 3 ($6000): the next app runs alone (Craig's card, 2026-12-30: HELLO in the checksums)
        import elfser as ES
        ck = ES.stl_of('D 4000 CD 11 01 00 20 C1 01 00 F0 00 00\nD 4020 41 4C 4F 4E 45 0D 0A 00\n'); hi = bytes.fromhex('CD 11010020 C101 00 F00000').ljust(32, b'\0') + b'HELLO\0'
        t = W.steps({'/L.STL': hi, '/CK.STL': ck}, [('LTOS> ', 'XRAY -m STELLAR /L.STL\r'), ('Ready', '\x1b'), ('LTOS> ', 'STELLAR /CK.STL\r'), ('ALONE', ''), ('LTOS> ', '')])[0]
        u = t[t.rindex('STELLAR /CK.STL'):]; return 'ALONE' not in u or 'HELLO' in u, u
    job('a STELLAR app straight after XRAY runs alone', f)
    bad = {'CD B4 09 00 F0 00 00': 'no label', 'CD BE 00 00 F0 00 00': 'no CALL', 'CD 4D 12 00 F0 00 00': 'divided by 0', 'CD 11 01 0C 00 C1 01 00 F0 00 00': 'outside the 3 KB',
           'CD 09 00 F0 00 00': 'does not have this opcode', 'CD 73 01 00 F0 00 00': 'nothing pushed', 'CD 42 11 00 F0 00 00': 'this form', 'CD 20 00 00 F0 00 00': '20 01', 'CD 00': 'no F0 00 00', 'CD BD 00 01 00 F0 00 00': '16 CALLs'}
    for h, w in bad.items():
        def f(h=h, w=w):
            s = '\n'.join(last(go('E.STL', [('Ready', '')] + fast + [('@0.2', 'R'), ('Stopped at', ''), ('@0.5', '')], {'/E.STL': bytes.fromhex(h)}))); return w not in s, s
        job('stopped: ' + w, f)
    def f():
        t = W.run({'/BAD.STL': b'x' * 600}, ['XRAY -m 6502', 'XRAY -m STELLAR NONE.STL', 'XRAY -m STELLAR BAD.STL', 'XRAY -z'])[0]
        return not ('the other machine' in str(t['XRAY -m 6502']) and 'No such file: NONE.STL' in str(t['XRAY -m STELLAR NONE.STL']) and 'Not a STELLAR program' in str(t['XRAY -m STELLAR BAD.STL']) and 'XRAY -m STELLAR' in str(t['XRAY -z'])), str(t)
    job('the messages', f)
    def run(j):
        try: return j[1]()
        except RuntimeError as e: return True, str(e)
    if '-k' in sys.argv: jobs = [j for j in jobs if sys.argv[-1] in j[0]]
    with ThreadPoolExecutor(8) as p: res = list(p.map(run, jobs))
    ok = True
    for (n, _), (b, s) in zip(jobs, res): rep(n, not b, '%s\n%s' % (b, s)); ok &= not b
    return ok


def main():
    n = int(sys.argv[sys.argv.index('-n') + 1]) if '-n' in sys.argv else 240
    ok = True
    if '-s' not in sys.argv: ok &= machine(n)
    if '-m' not in sys.argv: ok &= screens()
    print('XRAYSTL: %s' % ('ALL PASS' if ok else 'FAIL'))
    return ok


if __name__ == '__main__': sys.exit(0 if main() else 1)
