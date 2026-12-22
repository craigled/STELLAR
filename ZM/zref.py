# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""zref.py - a reference Z-machine (version 3) in Python, for LTOS's Z interpreter: what a story must show, and what
it costs (instructions a turn; sectors read from the card with so many 512-byte pages in memory).

    python3 ZM/zref.py STORY.z3 [-c COMMANDS.TXT] [-p PAGES] [-q]

-c: a file of commands, one a line (else the keyboard)   -p: simulate that many pages, least recently used goes
-q: only the figures at the end
"""
import random, sys

A0 = 'abcdefghijklmnopqrstuvwxyz'
A2 = ' \n0123456789.,!?_#\'"/\\-:()'            # (A2[0]: the 10-bit escape, A2[1]: new line)
VAR, OMIT = 2, 3


class Quit(Exception): pass
class NeedInput(Exception): pass
class ZError(Exception): pass


def s16(v): return v - 65536 if v & 0x8000 else v


class Pager:
    """Counts the sectors a 1802 with n pages would read (and write back: dynamic memory is paged too)."""
    def __init__(s, n): s.n, s.lru, s.dirty, s.reads, s.writes = n, [], set(), 0, 0
    def touch(s, page, write=False):
        if s.lru and s.lru[-1] == page: pass
        elif page in s.lru: s.lru.remove(page); s.lru.append(page)
        else:
            if len(s.lru) >= s.n:
                old = s.lru.pop(0)
                if old in s.dirty: s.dirty.discard(old); s.writes += 1
            s.lru.append(page); s.reads += 1
        if write: s.dirty.add(page)


class Z:
    def __init__(s, story, commands=None, echo=True, pages=0, seed=1, dice=None):
        if story[0] != 3: raise ZError('version %d: only version 3 is played' % story[0])
        s.orig = bytes(story); s.m = bytearray(story)
        s.commands = commands; s.echo = echo
        s.pager = Pager(pages) if pages else None
        s.dice = dice                                    # (a number: random numbers as ZPLAY makes them)
        s.rnd = random.Random(seed); s.out = []; s.count = 0; s.turns = []; s.saved = None; s.status_all = []
        s.savename = None                                # (a name: SAVE and RESTORE ask for a file as ZPLAY does)
        s.maxstack = s.maxdepth = 0; s.used = {}
        s.restart()

    def restart(s):
        s.m[:] = s.orig; s.m[1] &= ~0x30                 # the status line is there, no split screen
        w = s.w
        s.high, s.pc, s.dict, s.obj, s.glob, s.static, s.abbr = (w(a) for a in (4, 6, 8, 10, 12, 14, 24))
        s.stack = []; s.frames = [[0, None, [], 0]]      # [return pc, result to, locals, stack base]

    # memory
    def b(s, a):
        if s.pager: s.pager.touch(a >> 9)
        return s.m[a]
    def w(s, a): return s.b(a) << 8 | s.b(a + 1)
    def sb(s, a, v):
        if a >= s.static: raise ZError('a write to $%04X: past the dynamic memory' % a)
        if s.pager: s.pager.touch(a >> 9, True)
        s.m[a] = v & 255
    def sw(s, a, v): s.sb(a, v >> 8); s.sb(a + 1, v)

    # variables
    def push(s, v): s.stack.append(v & 0xFFFF); s.maxstack = max(s.maxstack, len(s.stack))
    def pop(s):
        if len(s.stack) <= s.frames[-1][3]: raise ZError('the stack is empty')
        return s.stack.pop()
    def get(s, v):
        if v == 0: return s.pop()
        if v < 16: return s.frames[-1][2][v - 1]
        return s.w(s.glob + 2 * (v - 16))
    def put(s, v, x):
        x &= 0xFFFF
        if v == 0: s.push(x)
        elif v < 16: s.frames[-1][2][v - 1] = x
        else: s.sw(s.glob + 2 * (v - 16), x)
    def peekvar(s, v): return s.stack[-1] if v == 0 else s.get(v)      # (inc, dec, load: in place)
    def pokevar(s, v, x):
        if v == 0: s.stack[-1] = x & 0xFFFF
        else: s.put(v, x)

    # text
    def zchars(s, a):
        while True:
            x = s.w(a); a += 2
            yield x >> 10 & 31, a; yield x >> 5 & 31, a; yield x & 31, a
            if x & 0x8000: return
    def text(s, a, inabbr=False):
        """-> (the text, the address after it)."""
        o, al, it, end = [], 0, s.zchars(a), a
        for c, end in it:
            if c == 0: o.append(' ')
            elif c < 4:
                n = next(it, None)
                if n is None: break
                if inabbr: raise ZError('an abbreviation in an abbreviation')
                o.append(s.text(2 * s.w(s.abbr + 2 * (32 * (c - 1) + n[0])), True)[0])
            elif c < 6: al = c - 3; continue
            elif al == 2 and c == 6:
                h, l = next(it, None), next(it, None)
                if l is None: break
                o.append(s.chr(h[0] << 5 | l[0]))
            else: o.append((A0, A0.upper(), A2)[al][c - 6])
            al = 0
        for _, end in it: pass
        return ''.join(o), end
    def chr(s, c): return '' if c == 0 else '\n' if c == 13 else chr(c)
    def encode(s, word):
        """A dictionary word: 6 z-characters -> 4 bytes."""
        z = []
        for ch in word:
            if ch in A0: z.append(A0.index(ch) + 6)
            elif ch in A2[2:]: z += [5, A2.index(ch) + 6]
            else: z += [5, 6, ord(ch) >> 5, ord(ch) & 31]
        z = (z + [5] * 6)[:6]
        a, b = (z[i] << 10 | z[i + 1] << 5 | z[i + 2] for i in (0, 3))
        return bytes([a >> 8, a & 255, b >> 8 | 0x80, b & 255])
    def show(s, t): s.out.append(t); s.echo and (sys.stdout.write(t), sys.stdout.flush())

    # objects
    def o(s, n): return s.obj + 62 + 9 * (n - 1)
    def proptab(s, n): a = s.w(s.o(n) + 7); return a + 1 + 2 * s.b(a)
    def findprop(s, n, p):
        a = s.proptab(n)
        while True:
            z = s.b(a)
            if z == 0 or z & 31 < p: return 0
            if z & 31 == p: return a + 1
            a += (z >> 5) + 2
    def remove(s, n):
        a = s.o(n); p = s.b(a + 4)
        if not p: return
        q, c = s.o(p) + 6, s.b(s.o(p) + 6)
        while c != n: q = s.o(c) + 5; c = s.b(q)
        s.sb(q, s.b(a + 5)); s.sb(a + 4, 0); s.sb(a + 5, 0)

    # status line, input
    def status(s):
        name = s.text(s.w(s.o(s.get(16)) + 7) + 1)[0] if s.get(16) else ''
        x, y = s.get(17), s.get(18)
        return (name, '%d:%02d' % (x, y) if s.orig[1] & 2 else 'Score: %d  Moves: %d' % (s16(x), y))
    def sread(s, tb, pb):
        s.laststatus = s.status(); s.status_all.append(s.laststatus)
        s.turns.append((s.count, s.pager.reads if s.pager else 0, s.pager.writes if s.pager else 0))
        if s.commands is None: line = input()
        elif not s.commands: raise NeedInput
        else:
            line = s.commands.pop(0); s.show(line + '\n')
        line = line.lower()[:s.b(tb) - 1]
        for i, ch in enumerate(line): s.sb(tb + 1 + i, ord(ch))
        s.sb(tb + 1 + len(line), 0)
        s.tokens(line, pb)
    def tokens(s, line, pb):
        n = s.b(s.dict); seps = [chr(s.b(s.dict + 1 + i)) for i in range(n)]
        esz, cnt, base = s.b(s.dict + 1 + n), s.w(s.dict + 2 + n), s.dict + 4 + n
        ws, i = [], 0
        while i < len(line):
            if line[i] == ' ': i += 1; continue
            j = i + 1
            if line[i] not in seps:
                while j < len(line) and line[j] != ' ' and line[j] not in seps: j += 1
            ws.append((i, line[i:j])); i = j
        ws = ws[:s.b(pb)]; s.sb(pb + 1, len(ws))
        for k, (i, wd) in enumerate(ws):
            e, lo, hi, a = s.encode(wd), 0, cnt, 0
            while lo < hi:                               # (the dictionary is in order)
                mid = (lo + hi) // 2; x = bytes(s.b(base + mid * esz + q) for q in range(4))
                if x == e: a = base + mid * esz; break
                lo, hi = (mid + 1, hi) if x < e else (lo, mid)
            q = pb + 2 + 4 * k; s.sw(q, a); s.sb(q + 2, len(wd)); s.sb(q + 3, i + 1)

    # running
    def fetch(s): v = s.b(s.pc); s.pc += 1; return v
    def operand(s, t): return s.fetch() << 8 | s.fetch() if t == 0 else s.fetch() if t == 1 else s.get(s.fetch())
    def store(s, v): s.put(s.fetch(), v)
    def branch(s, cond):
        x = s.fetch(); off = x & 63
        if not x & 0x40:
            off = off << 8 | s.fetch()
            if off & 0x2000: off -= 0x4000
        if bool(cond) == bool(x & 0x80):
            if off in (0, 1): s.ret(off)
            else: s.pc += off - 2
    def call(s, r, args, res):
        if r == 0: return s.put(res, 0)
        a = 2 * r; n = s.b(a)
        if n > 15: raise ZError('no routine at $%05X' % a)
        loc = [s.w(a + 1 + 2 * i) for i in range(n)]
        for i, x in enumerate(args[:n]): loc[i] = x
        s.frames.append([s.pc, res, loc, len(s.stack)]); s.pc = a + 1 + 2 * n
        s.maxdepth = max(s.maxdepth, len(s.frames))
    def ret(s, v):
        pc, res, _, base = s.frames.pop()
        del s.stack[base:]; s.pc = pc; s.put(res, v)

    def step(s):
        s.count += 1; at = s.pc; op = s.fetch()
        if op < 0x80:
            k, n = '2', op & 31; a = [s.operand(VAR if op & 0x40 else 1), s.operand(VAR if op & 0x20 else 1)]
        elif op < 0xB0: k, n = '1', op & 15; a = [s.operand(op >> 4 & 3)]
        elif op < 0xC0: k, n, a = '0', op & 15, []
        else:
            k, n = ('V' if op & 0x20 else '2'), op & 31; t = s.fetch(); a = []
            for sh in (6, 4, 2, 0):
                if t >> sh & 3 == OMIT: break
                a.append(s.operand(t >> sh & 3))
        name = k + '%02X' % n; s.used[name] = s.used.get(name, 0) + 1
        f = getattr(s, 'op' + name, None)
        if f is None: raise ZError('no such instruction: $%02X at $%05X' % (op, at))
        f(*a)

    def run(s, limit=50_000_000):
        try:
            while s.count < limit: s.step()
            raise ZError('still going after %d instructions' % limit)
        except Quit: return 'quit'
        except NeedInput: return 'input'

    # two operands
    def op201(s, a, *r): s.branch(a in r)
    def op202(s, a, b): s.branch(s16(a) < s16(b))
    def op203(s, a, b): s.branch(s16(a) > s16(b))
    def op204(s, v, b): x = s.peekvar(v) - 1 & 0xFFFF; s.pokevar(v, x); s.branch(s16(x) < s16(b))
    def op205(s, v, b): x = s.peekvar(v) + 1 & 0xFFFF; s.pokevar(v, x); s.branch(s16(x) > s16(b))
    def op206(s, a, b): s.branch(s.b(s.o(a) + 4) == b)
    def op207(s, a, b): s.branch(a & b == b)
    def op208(s, a, b): s.store(a | b)
    def op209(s, a, b): s.store(a & b)
    def op20A(s, o, t): s.branch(s.b(s.o(o) + t // 8) & 0x80 >> t % 8)
    def op20B(s, o, t): q = s.o(o) + t // 8; s.sb(q, s.b(q) | 0x80 >> t % 8)
    def op20C(s, o, t): q = s.o(o) + t // 8; s.sb(q, s.b(q) & ~(0x80 >> t % 8))
    def op20D(s, v, x): s.pokevar(v, x)
    def op20E(s, o, d):
        s.remove(o); a = s.o(o); s.sb(a + 4, d); s.sb(a + 5, s.b(s.o(d) + 6)); s.sb(s.o(d) + 6, o)
    def op20F(s, a, i): s.store(s.w(a + 2 * i & 0xFFFF))
    def op210(s, a, i): s.store(s.b(a + i & 0xFFFF))
    def op211(s, o, p):
        a = s.findprop(o, p)
        s.store(s.w(s.obj + 2 * (p - 1)) if not a else s.b(a) if s.b(a - 1) < 32 else s.w(a))
    def op212(s, o, p): s.store(s.findprop(o, p))
    def op213(s, o, p):
        if p:
            a = s.findprop(o, p)
            if not a: raise ZError('get_next_prop: object %d has no property %d' % (o, p))
            a += (s.b(a - 1) >> 5) + 1
        else: a = s.proptab(o)
        s.store(s.b(a) & 31)
    def op214(s, a, b): s.store(a + b)
    def op215(s, a, b): s.store(a - b)
    def op216(s, a, b): s.store(s16(a) * s16(b))
    def divmod(s, a, b):
        a, b = s16(a), s16(b)
        if b == 0: raise ZError('divided by 0')
        q = abs(a) // abs(b); q = -q if (a < 0) != (b < 0) else q
        return q, a - q * b
    def op217(s, a, b): s.store(s.divmod(a, b)[0])
    def op218(s, a, b): s.store(s.divmod(a, b)[1])
    # one operand
    def op100(s, a): s.branch(a == 0)
    def op101(s, o): x = s.b(s.o(o) + 5); s.store(x); s.branch(x)
    def op102(s, o): x = s.b(s.o(o) + 6); s.store(x); s.branch(x)
    def op103(s, o): s.store(s.b(s.o(o) + 4))
    def op104(s, a): s.store((s.b(a - 1) >> 5) + 1 if a else 0)
    def op105(s, v): s.pokevar(v, s.peekvar(v) + 1)
    def op106(s, v): s.pokevar(v, s.peekvar(v) - 1)
    def op107(s, a): s.show(s.text(a)[0])
    def op109(s, o): s.remove(o)
    def op10A(s, o): s.show(s.text(s.w(s.o(o) + 7) + 1)[0])
    def op10B(s, v): s.ret(v)
    def op10C(s, d): s.pc += s16(d) - 2
    def op10D(s, a): s.show(s.text(2 * a)[0])
    def op10E(s, v): s.store(s.peekvar(v))
    def op10F(s, v): s.store(~v)
    # none
    def op000(s): s.ret(1)
    def op001(s): s.ret(0)
    def op002(s): t, s.pc = s.text(s.pc); s.show(t)
    def op003(s): t, s.pc = s.text(s.pc); s.show(t + '\n'); s.ret(1)
    def op004(s): pass
    def askfile(s, what):
        if s.savename is None: return
        o = ''.join(s.out[-3:])
        s.show(('' if o.endswith('\n') else '\n') + '%s [%s]: ' % (what, s.savename)); s.show(s.commands.pop(0) + '\n')
    def op005(s):                                        # save: branches if saved
        s.askfile('Save to file')
        s.saved = (bytes(s.m[:s.static]), list(s.stack), [[p, r, list(l), b] for p, r, l, b in s.frames], s.pc)
        s.branch(True)
    def op006(s):                                        # restore: goes on after the save's own branch
        s.askfile('Restore from file')
        if not s.saved: return s.branch(False)
        m, st, fr, pc = s.saved
        s.m[:s.static] = m; s.stack = list(st); s.frames = [[p, r, list(l), b] for p, r, l, b in fr]; s.pc = pc
        s.branch(True)
    def op007(s): s.restart()
    def op008(s): s.ret(s.pop())
    def op009(s): s.pop()
    def op00A(s): raise Quit
    def op00B(s): s.show('\n')
    def op00C(s): s.laststatus = s.status()
    def op00D(s): n = 2 * s.w(26); s.branch(sum(s.orig[64:n]) & 0xFFFF == s.w(28))
    # any number
    def opV00(s, r, *a): s.call(r, a, s.fetch())
    def opV01(s, a, i, v): s.sw(a + 2 * i & 0xFFFF, v)
    def opV02(s, a, i, v): s.sb(a + i & 0xFFFF, v)
    def opV03(s, o, p, v):
        a = s.findprop(o, p)
        if not a: raise ZError('put_prop: object %d has no property %d' % (o, p))
        if s.b(a - 1) < 32: s.sb(a, v)
        else: s.sw(a, v)
    def opV04(s, t, p): s.sread(t, p)
    def opV05(s, c): s.show(s.chr(c))
    def opV06(s, n): s.show(str(s16(n)))
    def opV07(s, n):
        n = s16(n)
        if s.dice is not None:                           # ZPLAY's own (zplay.asm, ORAND)
            if n <= 0: s.dice = n & 0xFFFF or s.dice; s.store(0); return
            x = s.dice = (s.dice * 25173 + 13849) & 0xFFFF
            s.store(((x & 255) << 8 | x >> 8) % n + 1)
        elif n <= 0: s.rnd.seed(-n or 1); s.store(0)
        else: s.store(s.rnd.randint(1, n))
    def opV08(s, v): s.push(v)
    def opV09(s, v): s.pokevar(v, s.pop()) if v else s.put(0, s.pop())
    def opV0A(s, *a): pass                               # split_window, set_window, streams, sound: not done
    opV0B = opV13 = opV14 = opV15 = opV0A


def main(argv):
    pages, cmds, quiet = 0, None, '-q' in argv
    argv = [a for a in argv if a != '-q']
    if '-p' in argv: i = argv.index('-p'); pages = int(argv[i + 1]); del argv[i:i + 2]
    if '-c' in argv: i = argv.index('-c'); cmds = open(argv[i + 1]).read().split('\n')[:-1]; del argv[i:i + 2]
    if len(argv) != 1: raise SystemExit(__doc__)
    z = Z(open(argv[0], 'rb').read(), cmds, echo=not quiet, pages=pages)
    how = z.run()
    d = [tuple(y - x for x, y in zip(a, b)) for a, b in zip([(0, 0, 0)] + z.turns, z.turns)]
    print('\n[%s after %d instructions; dynamic memory %d bytes, story %d; stack %d words, %d calls deep]'
          % (how, z.count, z.static, len(z.orig), z.maxstack, z.maxdepth))
    if len(d) > 1:
        t = sorted(x[0] for x in d[1:])
        print('[the start: %d instructions, %d sectors; a turn: %d in the middle, %d at most%s]' % (
            d[0][0], d[0][1], t[len(t) // 2], t[-1],
            '; %.0f sectors read and %.0f written on average' % tuple(sum(x[k] for x in d[1:]) / (len(d) - 1) for k in (1, 2)) if pages else ''))


if __name__ == '__main__':
    main(sys.argv[1:])
