# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""STD.LIB (std.lib), the 1802 routines for CC programs: a program that uses each one, compiled by tsn (CC's
reference) and run as 1802 code; random() against the same sum done here.      python3 LTOS/verify_std.py
"""
import collections, os, sys, tempfile
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [os.path.join(HERE, '..', 'SC'), os.path.join(HERE, '..', 'Firmware-Math')]
import tsn, tsn_verify as TV

DECL = '''extern "STD.LIB";
extern u16 peek(u16 a); extern void poke(u16 a, u16 v); extern u16 len(u16 t); extern void copy(u16 to, u16 from);
extern u16 same(u16 a, u16 b); extern u16 lshift(u16 x, u16 n); extern u16 rshift(u16 x, u16 n);
extern u16 random(u16 n); extern void seed(u16 n); extern void exit(u16 n);
'''

CHECKS = '''u8 a[300], b[20]; u16 bad;
void is(u16 got, u16 want) { if (got != want) { bad++; printu(got); print(" not "); printu(want); print("\\n"); } }
void main() { u16 i, j;
 is(len(a),0); copy(a,"LTOS"); is(len(a),4); is(same(a,"LTOS"),1); is(same(a,"LTOs"),0); is(same(a,"LTO"),0); is(same("LTO",a),0); is(same("",""),1); is(same("",a),0);
 copy(a + len(a), " 0.5"); print(a); is(len(a),8); copy(b,a); is(same(a,b),1); copy(b,""); is(len(b),0); is(peek(b+1),'T');
 poke(a+1,0x1FF); is(a[1],255); is(peek(a+1),255); is(peek(a),'L'); is(peek(a+2),'O');
 for (i = 0; i < 299; i++) a[i] = 'x'; a[299] = 0; is(len(a),299);
 j = 0xA5C3; for (i = 0; i < 16; i++) { is(lshift(0xA5C3,i),j); j += j; } is(lshift(1,16),0); is(lshift(1,256),0); is(rshift(1,65535),0);
 j = 0xA5C3; for (i = 0; i < 16; i++) { is(rshift(0xA5C3,i),j); j = j >> 1; } is(rshift(0xA5C3,16),0);
 is(1 + lshift(3,2) * (2 + rshift(16, len("ab"))), 73);
 is(random(0),0); is(random(1),0); printu(bad); }'''


def run(name, body):
    prg, _ = tsn.assemble(tsn.compile_text(DECL + body), os.path.join(tempfile.mkdtemp(), name))
    return TV.run_native(prg, b'', cap=400_000_000)[0]


def main():
    ok = True
    def report(label, good, got=''):
        nonlocal ok
        print('%s: %s%s' % (label, 'OK' if good else 'FAIL', '' if good else ' %r' % got)); ok &= good
    got = run('CHK', CHECKS)                                        # (its text, then how many checks were wrong)
    report('peek poke len copy same lshift rshift', got == 'LTOS 0.50', got)
    got = run('RND', 'void main() { u16 i; seed(0); for (i = 0; i < 3000; i++) { printu(random(6)); putc(32); } }')
    v, w, x = [int(n) for n in got.split()], [], 1802
    for _ in range(3000):
        x ^= x << 7 & 0xFFFF; x ^= x >> 9; x ^= x << 8 & 0xFFFF; w.append(x * 6 >> 16)
    n = collections.Counter(v)
    report('random(6), 3,000 times: as worked out, each 0-5 about 500', v == w and set(n) == set(range(6)) and min(n.values()) > 430, n)
    for n in (0, 3, 255):                                           # exit(n): from a function, nothing after it; $? = n
        cpu = []
        prg, _ = tsn.assemble(tsn.compile_text(DECL + 'void f(u16 n) { putc(97); exit(n); putc(98); } void main() { f(%d); putc(99); }' % n),
                              os.path.join(tempfile.mkdtemp(), 'EX'))
        got = TV.run_native(prg, b'', cap=400_000, grab=cpu.append, pokes=[(0x033F, b'\x55')])[0], cpu[0].M[0x033F]
        report('exit(%d)' % n, got == ('a', n), got)
    print('\nSTD.LIB: %s' % ('ALL PASS' if ok else 'FAIL'))
    return ok


if __name__ == '__main__':
    sys.exit(0 if main() else 1)
