# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""ztest.py - makes ZTEST.Z3, a small story that tries every version 3 instruction, and says what it must show.

    python3 ZM/ztest.py            the story made and played by zref.py, its text compared
    python3 ZM/ztest.py FILE.Z3    ... and saved

Each test prints its name and what it found: "add 5 -5 ..."; WANT is worked out by hand from the Z-Machine Standards
Document 1.1, not from zref.py.
"""
import sys
import zref

ABBR = ['the ', 'and ', 'lantern']
G = lambda n: 16 + n                     # global n's variable number (G0 the room, G1 the score, G2 the moves)


def enc(t, pad=0, abbr=False):
    """Text -> z-characters in words, the last with its top bit set."""
    z, i = [], 0
    while i < len(t):
        k = next((k for k, x in enumerate(ABBR) if abbr and t.startswith(x, i)), None)
        if k is not None: z += [1, k]; i += len(ABBR[k]); continue
        c = t[i]; i += 1
        if c == ' ': z.append(0)
        elif c in zref.A0: z.append(zref.A0.index(c) + 6)
        elif c.lower() in zref.A0: z += [4, zref.A0.index(c.lower()) + 6]
        elif c in zref.A2[1:]: z += [5, zref.A2.index(c) + 6]
        else: z += [5, 6, ord(c) >> 5, ord(c) & 31]
    while len(z) % 3 or len(z) < pad: z.append(5)
    if pad: z = z[:pad]
    w = [z[k] << 10 | z[k + 1] << 5 | z[k + 2] for k in range(0, len(z), 3)] or [5 << 10 | 5 << 5 | 5]
    w[-1] |= 0x8000
    return b''.join(bytes([x >> 8, x & 255]) for x in w)


class V(int): pass                       # an operand that is a variable
SP = V(0)
L = lambda n: V(n)                       # local n


class Asm:
    def __init__(s, org): s.b = bytearray(); s.org = org; s.lab = {}; s.fix = []; s.n = 0
    def here(s): return s.org + len(s.b)
    def label(s, n): s.lab[n] = s.here()
    def ref(s, n, kind): s.fix.append((len(s.b), n, kind)); s.b += b'\0\0'
    def arg(s, a):
        """-> (type, how it is written)"""
        if isinstance(a, str): return 0, a
        if isinstance(a, V): return 2, bytes([a])
        a &= 0xFFFF
        return (1, bytes([a])) if a < 256 else (0, bytes([a >> 8, a & 255]))
    def ops(s, args):
        for _, x in args:
            if isinstance(x, str): s.ref(x[1:] if x[0] == '@' else x, 'packed' if x[0] == '@' else 'addr')
            else: s.b += x
    def tail(s, st, br):
        if st is not None: s.b.append(st)
        if br:
            on = br[0] != '~'; n = br.lstrip('~')
            if n in ('rtrue', 'rfalse'): s.b.append((0x80 if on else 0) | 0x40 | (n == 'rtrue'))
            else: s.ref(n, 'br+' if on else 'br-')
    def two(s, n, *a, st=None, br=None, var=False):
        a = [s.arg(x) for x in a]
        if not var and len(a) == 2 and a[0][0] and a[1][0]:
            s.b.append(n | (0x40 if a[0][0] == 2 else 0) | (0x20 if a[1][0] == 2 else 0))
        else: s.b.append(0xC0 | n); s.types(a)
        s.ops(a); s.tail(st, br)
    def types(s, a):
        t = 0
        for k in range(4): t = t << 2 | (a[k][0] if k < len(a) else 3)
        s.b.append(t)
    def one(s, n, a, st=None, br=None): a = s.arg(a); s.b.append(0x80 | a[0] << 4 | n); s.ops([a]); s.tail(st, br)
    def none(s, n, br=None, text=None):
        s.b.append(0xB0 | n)
        if text is not None: s.b += enc(text, abbr=True)
        s.tail(None, br)
    def var(s, n, *a, st=None, br=None): a = [s.arg(x) for x in a]; s.b.append(0xE0 | n); s.types(a); s.ops(a); s.tail(st, br)
    def routine(s, name, *locs):
        if len(s.b) & 1: s.b.append(0)
        s.label(name); s.b.append(len(locs))
        for x in locs: s.b += bytes([x >> 8 & 255, x & 255])
    # what the tests use all the time
    def p(s, t): s.none(2, text=t)
    def num(s, v): s.var(6, v); s.p(' ')
    def nl(s): s.none(11)
    def yes(s, f, *a, **k):
        """A branch instruction: prints y if it branches, n if not."""
        s.n += 1; q = 'y%d' % s.n; f(*a, br=q, **k); s.p('n'); s.one(12, 'e' + q); s.label(q); s.p('y'); s.label('e' + q)
    def kin(s, f, o):
        """get_sibling, get_child: they store and branch."""
        s.n += 1; s.one(f, o, st=SP, br='k%d' % s.n); s.label('k%d' % s.n); s.num(SP)
    def link(s, lab):
        lab = dict(lab, **s.lab)
        for at, n, k in s.fix:
            a = lab[n]
            if k == 'packed': assert a % 2 == 0; v = a // 2
            elif k == 'addr': v = (a - (s.org + at)) & 0xFFFF if s.b[at - 1] == 0x8C else a      # (jump: an offset)
            else:
                v = (a - (s.org + at)) & 0x3FFF
                if k == 'br+': v |= 0x8000
            s.b[at] = v >> 8; s.b[at + 1] = v & 255
        return lab


def story():
    d = bytearray(64); lab = {}
    lab['abbrs'] = []
    for t in ABBR: lab['abbrs'].append(len(d)); d += enc(t)
    abbr = len(d)
    for a in lab['abbrs']: d += bytes([a >> 9, a >> 1 & 255])
    d += bytes(2 * (96 - len(ABBR)))
    glob = len(d); d += bytes(480)
    lab['arr'] = len(d); d += bytes([0, 1, 0, 2, 0x12, 0x34, 0xFF, 0xFE])
    lab['tbuf'] = len(d); d += bytes([40]) + bytes(41)
    lab['pbuf'] = len(d); d += bytes([5]) + bytes(21)
    # objects: 1 a cave holds 2 a lamp, 3 a Sword (attributes 0 and 31), 4 a box in 3's place nowhere
    obj = len(d); d += b''.join(bytes([0, (p == 7) * 77]) for p in range(1, 32))
    names = ['Dark Cave', 'brass lantern', 'Sword', 'box']; tree = [(0, 0, 2), (1, 3, 0), (1, 0, 0), (0, 0, 0)]
    at = len(d); d += bytes(9 * 4)
    props = [[(9, b'\x01\x02\x03'), (5, b'\x11\x22')], [(5, b'\x00\x07'), (3, b'\x09')], [], [(1, b'\x42')]]
    for i in range(4):
        a = at + 9 * i; d[a:a + 4] = b'\x80\0\0\x01' if i == 2 else bytes(4); d[a + 4:a + 7] = bytes(tree[i])
        d[a + 7] = len(d) >> 8; d[a + 8] = len(d) & 255
        n = enc(names[i], abbr=True); d += bytes([len(n) // 2]) + n
        for p, v in props[i]: d += bytes([len(v) - 1 << 5 | p]) + v
        d += b'\0'
    d[glob:glob + 6] = bytes([0, 1, 0xFF, 0xFB, 0, 12])                # the cave, score -5, 12 moves
    if len(d) & 1: d += b'\0'
    static = len(d)
    lab['dict'] = len(d); ws = sorted(enc(w, 6) for w in ('lamp', 'take', 'lantern', 'north', ',', "o'clock", 'i'))
    d += bytes([2]) + b',.' + bytes([7, 0, len(ws)]) + b''.join(w + b'\1\2\3' for w in ws)
    lab['msg'] = len(d); d += enc('static text')
    while len(d) & 1: d += b'\0'
    a = Asm(len(d)); lab.pop('abbrs')

    # the program: starts at 'main', not a routine
    a.label('main')
    a.p('ZTEST 1'); a.nl()
    a.p('add'); a.p(' ')
    for f, x, y in ((20, 5, -5), (20, 32767, 1), (21, 3, 10), (22, -7, 6), (22, 300, 300), (23, -11, 2), (23, -11, -2),
                    (23, 11, -2), (24, -13, 5), (24, 13, -5), (24, -13, -5)): a.two(f, x, y, st=SP); a.num(SP)
    a.nl(); a.p('bits '); a.two(8, 0x1234, 0x00FF, st=SP); a.num(SP); a.two(9, 0x1234, 0xFF, st=SP); a.num(SP)
    a.one(15, 0x00FF, st=SP); a.num(SP); a.yes(a.two, 7, 0x0F, 5); a.yes(a.two, 7, 0x0F, 0x15); a.nl()
    a.p('compare '); a.yes(a.two, 1, 5, 5); a.yes(a.two, 1, 5, 6); a.yes(a.two, 1, 5, 6, 7, 5, var=True)
    a.yes(a.two, 2, -1, 1); a.yes(a.two, 2, 1, -1); a.yes(a.two, 3, 1, -1); a.yes(a.two, 3, -32768, 32767)
    a.yes(a.one, 0, 0); a.yes(a.one, 0, 256); a.nl()
    a.p('variables '); a.two(13, G(5), 1000); a.one(5, G(5)); a.num(V(G(5))); a.one(6, G(5)); a.one(6, G(5)); a.num(V(G(5)))
    a.var(8, 7); a.var(8, 8); a.one(14, 0, st=G(6)); a.num(V(G(6))); a.one(5, 0); a.var(9, G(7)); a.num(V(G(7))); a.num(SP)
    a.two(13, G(5), -1); a.yes(a.two, 5, G(5), 0); a.yes(a.two, 5, G(5), 0); a.num(V(G(5)))
    a.yes(a.two, 4, G(5), 1); a.yes(a.two, 4, G(5), 0); a.num(V(G(5))); a.nl()
    a.p('memory '); a.two(15, 'arr', 2, st=SP); a.num(SP); a.two(16, 'arr', 5, st=SP); a.num(SP); a.var(1, 'arr', 1, -3)
    a.two(15, 'arr', 1, st=SP); a.num(SP); a.var(2, 'arr', 0, 0x1FF); a.two(15, 'arr', 0, st=SP); a.num(SP); a.nl()
    a.p('call '); a.var(0, '@sum', 1, 2, 3, st=SP); a.num(SP); a.var(0, '@sum', 1, st=SP); a.num(SP)
    a.var(0, 0, st=SP); a.num(SP); a.var(0, '@fact', 7, st=SP); a.num(SP); a.var(0, '@says', st=SP); a.num(SP)
    a.var(0, '@popped', st=SP); a.num(SP); a.var(0, '@bt', 0, st=SP); a.num(SP); a.var(0, '@bt', 9, st=SP); a.num(SP); a.nl()
    a.p('objects ')
    a.one(10, 2); a.p(' '); a.one(10, 3); a.p(' '); a.one(3, 2, st=SP); a.num(SP)
    a.yes(a.one, 2, 1, st=SP); a.num(SP); a.yes(a.one, 1, 2, st=SP); a.num(SP); a.yes(a.one, 1, 3, st=SP); a.num(SP)
    a.yes(a.two, 6, 2, 1); a.yes(a.two, 6, 1, 2)
    a.two(14, 4, 1); a.kin(2, 1); a.kin(1, 4)          # box, lantern, Sword
    a.one(9, 2); a.kin(1, 4); a.one(3, 2, st=SP); a.num(SP); a.two(14, 3, 4); a.kin(1, 4)
    a.one(3, 3, st=SP); a.num(SP); a.nl()
    a.p('attributes '); a.yes(a.two, 10, 3, 0); a.yes(a.two, 10, 3, 31); a.yes(a.two, 10, 3, 7); a.two(11, 3, 7)
    a.yes(a.two, 10, 3, 7); a.two(12, 3, 0); a.yes(a.two, 10, 3, 0); a.yes(a.two, 10, 3, 31); a.nl()
    a.p('properties '); a.two(17, 1, 5, st=SP); a.num(SP); a.two(17, 2, 3, st=SP); a.num(SP); a.two(17, 3, 7, st=SP); a.num(SP)
    a.two(18, 1, 9, st=G(8)); a.one(4, V(G(8)), st=SP); a.num(SP); a.two(16, V(G(8)), 2, st=SP); a.num(SP)
    a.two(18, 1, 3, st=SP); a.num(SP); a.two(19, 1, 0, st=SP); a.num(SP); a.two(19, 1, 9, st=SP); a.num(SP); a.two(19, 1, 5, st=SP)
    a.num(SP); a.var(3, 2, 5, -9); a.two(17, 2, 5, st=SP); a.num(SP); a.var(3, 2, 3, 0x105); a.two(17, 2, 3, st=SP); a.num(SP); a.nl()
    a.p('text '); a.p('Take the lantern and go, 50% @ "HOME"! '); a.one(7, 'msg'); a.p(' '); a.one(13, '@pk'); a.p(' ')
    a.var(5, 90); a.var(5, 13)
    a.p('random '); a.var(7, 1, st=SP); a.num(SP); a.two(13, G(9), 200); a.label('rl'); a.var(7, 6, st=G(10))
    a.two(3, V(G(10)), 6, br='bad'); a.two(2, V(G(10)), 1, br='bad'); a.two(4, G(9), 1, br='~rl'); a.p('1-6 ok'); a.one(12, 'rd')
    a.label('bad'); a.p('BAD'); a.label('rd'); a.nl()
    a.p('verify '); a.yes(a.none, 13); a.nl()
    a.p('save '); a.two(13, G(11), 1); a.none(5, br='saved'); a.p('no'); a.one(12, 'after'); a.label('saved'); a.num(V(G(11)))
    a.p('>'); a.var(4, 'tbuf', 'pbuf'); a.two(16, 'pbuf', 1, st=SP); a.two(1, SP, 1, br='~after'); a.two(13, G(11), 2)
    a.num(V(G(11)))                                     # (one word typed: back to the save; two: on)
    a.none(6, br='after'); a.p('no'); a.label('after'); a.nl()
    a.label('ask'); a.p('>'); a.var(4, 'tbuf', 'pbuf'); a.two(16, 'pbuf', 1, st=G(9)); a.num(V(G(9))); a.two(13, G(10), 0)
    a.one(0, V(G(9)), br='bye'); a.label('wl')
    a.two(22, V(G(10)), 2, st=SP); a.two(20, SP, 1, st=G(12)); a.two(15, 'pbuf', V(G(12)), st=SP); a.one(0, SP, br='unk')
    a.two(15, 'pbuf', V(G(12)), st=SP); a.one(7, SP); a.one(12, 'pos'); a.label('unk'); a.p('?'); a.label('pos'); a.p('/')
    a.one(5, G(12)); a.two(15, 'pbuf', V(G(12)), st=G(12)); a.two(23, V(G(12)), 256, st=SP); a.var(6, SP); a.p('@')
    a.two(24, V(G(12)), 256, st=SP); a.num(SP); a.two(5, G(10), 99, br='wl2'); a.label('wl2')
    a.two(2, V(G(10)), V(G(9)), br='wl'); a.nl(); a.one(12, 'ask')
    a.label('bye'); a.p('bye'); a.nl(); a.none(10)

    a.routine('sum', 10, 20, 30); a.two(20, L(1), L(2), st=SP); a.two(20, SP, L(3), st=SP); a.none(8)                 # ret_popped
    a.routine('fact', 0); a.two(3, L(1), 1, br='more'); a.none(0); a.label('more'); a.two(21, L(1), 1, st=SP)
    a.var(0, '@fact', SP, st=SP); a.two(22, L(1), SP, st=SP); a.one(11, SP)
    a.routine('says'); a.none(3, text='says')                                                                        # print_ret
    a.routine('popped'); a.var(8, 11); a.var(8, 12); a.none(9); a.none(4); a.none(1)                   # pop, nop, rfalse
    a.routine('bt', 0); a.one(0, L(1), br='rtrue'); a.one(11, 44)                                      # a branch that returns
    if len(a.b) & 1: a.b.append(0)
    a.label('pk'); a.b += enc('packed text')
    lab = a.link(lab)
    d += a.b
    while len(d) % 512: d += b'\0'
    def w(o, v): d[o] = v >> 8; d[o + 1] = v & 255
    d[0] = 3; w(2, 1); w(4, static); w(6, lab['main']); w(8, lab['dict']); w(10, obj); w(12, glob); w(14, static)
    d[18:24] = b'261222'; w(24, abbr); w(26, len(d) // 2); w(28, sum(d[64:]) & 0xFFFF)
    return bytes(d)


KEYS = ['again', 'go on', 'Take lamp', "north,i  o'clock zzz", '']
WANT = """ZTEST 1
add 0 -32768 -7 -42 24464 -5 5 -5 -3 3 -3 
bits 4863 52 -256 yn
compare ynyynynyn
variables 1001 999 8 9 7 ny1 yy-1 
memory 4660 52 -3 -255 
call 6 51 0 5040 says
1 0 1 44 
objects brass lantern Sword 1 y2 y3 n0 yn4 2 3 0 0 4 
attributes yynyny
properties 4386 9 77 3 3 0 9 5 0 -9 5 
text Take the lantern and go, 50% @ "HOME"! static text packed text Z
random 1 1-6 ok
verify y
save 1 >again
2 1 >go on

>Take lamp
2 take/4@1 lamp/4@6 
>north,i  o'clock zzz
5 north/5@1 ,/1@6 i/1@7 o'clo/7@10 ?/3@18 
>
0 bye
"""


def main(argv):
    st = story()
    if argv: open(argv[0], 'wb').write(st)
    z = zref.Z(st, list(KEYS), echo=False, pages=6)
    how = z.run(100_000); got = ''.join(z.out)
    if got != WANT:
        for g, w in zip(got.split('\n'), WANT.split('\n')):
            if g != w: print('got  %r\nwant %r' % (g, w))
    allops = {n[2:] for n in dir(z) if n.startswith('op') and len(n) == 5}
    left = sorted(allops - set(z.used))
    ok = got == WANT and how == 'quit' and z.laststatus == ('Dark Cave', 'Score: -5  Moves: 12')
    print('%d bytes, %d instructions, status line %r; not tried: %s' % (len(st), z.count, z.laststatus, ' '.join(left)))
    print('ZTEST: %s' % ('PASS' if ok else 'FAIL'))
    return ok


if __name__ == '__main__': sys.exit(0 if main(sys.argv[1:]) else 1)
