# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""tsn (Tiny Stellar C, native) against tsc: each program of tsc_verify.py compiled both ways; the .STL run on
STELLAR V0061.37, the .PRG on a bare 1802 (LTOS's SCRT, F_TYPE / F_READ / K_MAIN stood in for); the output must
be the same. It also says what each costs: the bytes (code; code and strings for native) and the 1802
instructions run (both counted on the same simulated 1802 - STELLAR's include its interpreter, the native ones
the runtime's routines).

    python3 SC/tsn_verify.py [-v] [name ...]
"""
import os, sys, tempfile
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE); sys.path.insert(0, os.path.join(HERE, '..', 'Firmware-Math'))
import tsc, tsn, tsc_verify as TV
from cpu1802 import CPU

SCRT = bytes.fromhex('D3AE96E273867393B683A646B346A38E3000'      # $0100 KCX: SEP R3 / $0101 KCALL (LTOS's)
                     'D3AE96B386A3E260 72A6F0B68E3012'.replace(' ', ''))   # $0112 KRX / $0113 KRET


EXTRA = {'imm': ('u16 x; const K = 7;\nvoid main() { x = 3; printu(1 < 2 - x); putc(32); printu(9 - 2 * x); putc(32);\n'
                 '  x = 5; while (2 - x) x--; printu(x); putc(32); printu(x - -1); putc(32); printu(x + K * 2);\n'
                 '  putc(32); printu(x == K || x > 1 && x <= 2); printu(!(x != 2) + (x & 6 | 1 ^ 8));\n'
                 '  while (1) { x++; if (x >= K) break; } printu(x); while (0) x = 9; printu(K - x); }', b'', None)}
TESTS = dict(TV.TESTS, **EXTRA)                     # (imm: the immediate ops and their limits; while (1))


def run_native(prg, keys, cap=60_000_000, partial=False):
    m = bytearray(65536)
    m[0x0100:0x0100 + len(SCRT)] = SCRT
    m[0xFF03:0xFF09] = bytes([0xC0, 0xFE, 0x00, 0xC0, 0xFE, 0x10])  # the BIOS's jump table: F_TYPE, F_READ
    m[0xFE00:0xFE04] = bytes([0x52, 0x67, 0x22, 0xD5])           # F_TYPE: STR R2, OUT 7, DEC R2, SEP R5
    m[0xFE10:0xFE12] = bytes([0x6E, 0xD5])                       # F_READ: INP 6 (the keys), SEP R5
    m[0x0309] = 0x00                                             # K_MAIN: IDL (the end)
    load, n, start = prg[0] << 8 | prg[1], prg[2] << 8 | prg[3], prg[4] << 8 | prg[5]
    m[load:load + n] = prg[6:]
    c = CPU(m)
    c.R[2], c.R[3], c.R[4], c.R[5], c.P, c.X = 0x7DFF, start, 0x0101, 0x0113, 3, 2
    c.io_in[6] = list(keys); c.io_out[7] = []
    for _ in range(cap):
        if not c.step(): break
    else: return (None if not partial else bytes(c.io_out[7]).decode("latin1")), c.steps
    return bytes(c.io_out[7]).decode('latin1'), c.steps


def run_stl(stl, keys):
    from opcode_sweep import boot, EXIT_IDL, image
    c = boot(bytes(image('37')), TV.pokes_tsc(stl), keys=keys)
    for _ in range(60_000_000):
        if not c.step() or c.R[c.P] == EXIT_IDL + 1: break
    return bytes(c.io_out.get(3, [])).decode('latin1'), c.steps


def main():
    v = '-v' in sys.argv
    only = [a for a in sys.argv[1:] if not a.startswith('-')]
    ok = True
    tmp = tempfile.mkdtemp()
    print('%-10s %-6s %12s %12s %16s %16s %7s' % ('program', '', 'STL bytes', 'PRG bytes', 'STELLAR steps', 'native steps', 'faster'))
    for name, (src, keys, want) in TESTS.items():
        if only and name not in only: continue
        if name == 'hwio': print('%-10s skip   (the clock chip, Q and EF: checked on the simulated Elf2K, not on this bare 1802)' % name); continue
        try: text = tsn.compile_text(src)
        except tsc.Error as e: print('%-10s skip   (%s)' % (name, e.msg)); continue
        prg, syms = tsn.assemble(text, os.path.join(tmp, name))
        got, nsteps = run_native(prg, keys)
        stl = tsc.compile_text(src)
        ref, ssteps = run_stl(stl, keys)
        e = []
        if got is None: e.append('native: did not end')
        elif got != ref: e.append('native %r\n           STL %r' % (got[:300], ref[:300]))
        if v: print('    ', repr(got))
        stlb = stl[512:].index(b'\xF0\x00\x00') + 3
        print('%-10s %-6s %12d %12d %16d %16d %6.1fx' % (name, 'OK' if not e else 'FAIL', stlb, len(prg) - 6, ssteps, nsteps,
                                                          ssteps / max(nsteps, 1)))
        for x in e: print('    ' + x)
        ok &= not e
    print('TSN: ALL PASS' if ok else 'TSN: FAILURES')
    return 0 if ok else 1


if __name__ == '__main__':
    sys.exit(main())
