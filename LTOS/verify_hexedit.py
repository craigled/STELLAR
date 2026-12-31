# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""HEXEDIT in the simulator: a file's bytes changed in hex and as characters, ^S, ^G (go to), ^B / PgDn (the end),
Esc asking to save (Y) - the file read back from the card; then Esc with N (unchanged), a 600-byte file scrolled
(PgDn draws the rows from $0140), a missing file, an empty one, one too big, HEXEDIT alone.

    python3 LTOS/verify_hexedit.py [-v]
"""
import os, re, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import verify_phase0 as V
import verify_phase1 as P1
import verify_phase2 as P2
import verify_phase3 as P3
import build


def main():
    kimg, ksyms = build.kernel()
    mem, syms, boot = build.build(kimg)
    PRG = build.prg('hexedit')
    H = bytes(range(40))
    L = bytes((i * 7) & 255 for i in range(600))
    cf, e2k, st = P1.installed_full(mem, 16384)
    def put(m):
        os.makedirs(os.path.join(m, 'BIN'), exist_ok=True); os.makedirs(os.path.join(m, 'DOCS'), exist_ok=True)
        open(os.path.join(m, 'BIN', 'HEXEDIT.PRG'), 'wb').write(PRG)
        open(os.path.join(m, 'DOCS', 'H.BIN'), 'wb').write(H)
        open(os.path.join(m, 'L.BIN'), 'wb').write(L)
        open(os.path.join(m, 'E.TXT'), 'wb').write(b'')
        open(os.path.join(m, 'BIG.TXT'), 'wb').write(b'x' * 12289)
    img, _ = P2.mac(V.image(cf, 16384), put)
    P1.load_image(cf, img)
    steps = [('LTOS> ', b'HEXEDIT /DOCS/H.BIN\r'), ('^Q quit', b'4'), ('(changed)', b'1'), ('Offset 0001', b'42'),
             ('Offset 0002', b'\x1b[C'), ('Offset 0003', b'\t'), ('Offset 0003', b'Z'), ('Offset 0004', b'\x13'),
             ('Saved.', b'\x07'), ('Go to (hex)', b'21\r'), ('Offset 0021 (33)', b'\tFf'),
             ('Offset 0022', b'\x14'), ('Offset 0000', b'\x0b'), ('Any key: back', b' '), ('Offset 0000', b'\x14'), ('Offset 0027 (39)', b'\x1b[H'), ('Offset 0000', b'\x1b[6~'),
             ('Offset 0027', b'\x11'), ('Save the changes?', b'y'),
             ('LTOS> ', b'HEXEDIT L.BIN\r'), ('^Q quit', b'\x1b[6~'), ('Offset 0140', b'00'), ('(changed)', b'\x11'),
             ('Save the changes?', b'n'),
             ('LTOS> ', b'HEXEDIT NONE.BIN\r'), ('LTOS> ', b'HEXEDIT E.TXT\r'), ('LTOS> ', b'HEXEDIT BIG.TXT\r'),
             ('LTOS> ', b'HEXEDIT\r'), ('LTOS> ', b'MON\r')]
    b = V.Elf2K(cf, keys=b'', later=steps); b.rtc = P3.clock()
    st = b.boot_rom(12_000_000_000)
    t = b.text()
    if '-v' in sys.argv: print(re.sub(r'\x1b\[[0-9;?]*[A-Za-z]', ' ', t)[-5000:])
    _, fl = P2.mac(V.image(cf, 16384), lambda m: {'H': open(os.path.join(m, 'DOCS', 'H.BIN'), 'rb').read(),
                                                   'L': open(os.path.join(m, 'L.BIN'), 'rb').read()})
    e = []
    if st != 'stop': e.append('the session did not end: %s' % st)
    want = bytearray(H); want[0] = 0x41; want[1] = 0x42; want[3] = ord('Z'); want[0x21] = 0xFF
    if fl['H'] != bytes(want): e.append('H.BIN: %r' % fl['H'])
    if fl['L'] != L: e.append('L.BIN changed though N was answered')
    if 'byte F1 = 241 = 11110001' not in t: e.append('no "byte F1 = 241 = 11110001" (the high digit typed) on the status line')
    if '0140: ' not in t: e.append('PgDn on L.BIN: no row 0140')
    for c, w in [('HEXEDIT NONE.BIN\r', 'There is no file NONE.BIN'), ('HEXEDIT E.TXT\r', 'The file is empty'),
                 ('HEXEDIT BIG.TXT\r', 'Too big for HEXEDIT'), ('HEXEDIT\r', 'HEXEDIT name - ')]:
        if w not in P2.session_out(t, c): e.append('%s: %r' % (c.strip(), P2.session_out(t, c)))
    [print('    ' + x) for x in e]
    print('\nHEXEDIT (hex and text typed, ^S, ^G, ^T ^T, ^K, Home, PgDn, ^Q Y / N, bad names): %s' % ('ALL PASS' if not e else 'FAIL'))
    return not e


if __name__ == '__main__':
    sys.exit(0 if main() else 1)
