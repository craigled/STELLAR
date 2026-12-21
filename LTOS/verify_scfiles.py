# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""LTOS + a Stellar C program that reads a file (fopen fgets fgetc fname), in the full simulator: the real kernel,
STELLAR.PRG, ATTACH.PRG and MON's stub (SC/files_verify.py tests the reading itself, fast, on a model card).

  * SHOWF X.TXT: ATTACH moves X.TXT into its run of sectors, the program shows its name, every line and the
    sum of its bytes - all as Python works them out; the card is clean (fsck) and X.TXT is as it was;
  * then, LTOS booted again, SHOWF with no file: "no file" - BACK spoiled the note when the first run ended, so
    it is not taken for this run's.

    python3 LTOS/verify_scfiles.py [-v]
"""
import os, re, sys, subprocess, tempfile
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, '..', 'Firmware-Math'))
sys.path.insert(0, os.path.join(HERE, '..', 'SC'))
import verify_phase0 as V
import verify_phase1 as P1
import verify_phase2 as P2
import verify_phase3 as P3
import verify_phase4 as P4
import verify_phase5 as P5
import build
import files_verify as FV


def main():
    ok = True
    lst, msg = FV.compile_prog(FV.PROG)
    if lst is None: print('compile: FAIL\n' + msg); return False
    stl = build.stl_of(lst)
    kimg, ksyms = build.kernel()
    mem, syms, boot = build.build(kimg)
    X = b''.join(b'Line %03d: the quick brown fox.\r\n' % i for i in range(1, 101)) + b'\r\n' + b'z' * 90 + b'\n'
    n = 16 * 2048
    cf, e2k, st = P1.installed_full(mem, n)
    def put(m):
        os.makedirs(os.path.join(m, 'BIN'), exist_ok=True)
        open(os.path.join(m, 'BIN', 'SHOWF.STL'), 'wb').write(stl)
        open(os.path.join(m, 'X.TXT'), 'wb').write(X)
    img, _ = P2.mac(V.image(cf, n), put)
    P1.load_image(cf, img)
    b = V.Elf2K(cf, keys=b'SHOWF X.TXT\r', later=[('LiteOS', b''), ('LiteOS', b'SHOWF\r')])
    b.rtc = P3.clock(); c = b.c
    c.R[2] = 0x7EF0; c.X = 2; c.R[0xE] = 0x0100; c.R[3] = 0xFF00; c.P = 3
    st1 = P4.run_to_back(b, 4_000_000_000)
    t1 = b.text()
    c.step()
    st2 = P4.run_to_back(b, 4_000_000_000)
    t = re.sub(r'\x1b\[[0-9;?]*[A-Za-z]', ' ', b.text())
    img = V.image(cf, n)
    rc, _ = P2.fsck_free(img)
    _, fl = P2.mac(img, P5.walk)
    if '-v' in sys.argv: print(t[-4000:])
    first = t1.split('SHOWF X.TXT', 1)[-1]
    want1 = FV.expect('X.TXT', X)
    e = []
    if st1 != 'stop': e.append('the first run did not end: %s' % st1)
    if want1 not in first: e.append('SHOWF X.TXT printed %r' % first[-300:])
    if rc: e.append('fsck %d' % rc)
    if fl.get('X.TXT') != X: e.append('X.TXT changed')
    print('SHOWF X.TXT (%d bytes): every line, fgetc\'s sum, the name; fsck clean, the file as it was: %s'
          % (len(X), 'OK' if not e else 'FAIL'))
    [print('    ' + x) for x in e]; ok &= not e
    second = t.split('SHOWF\r', 1)[-1] if 'SHOWF\r' in t else t.rsplit('SHOWF', 1)[-1]
    e = []
    if st2 != 'stop': e.append('the second run did not end: %s' % st2)
    if FV.expect('', b'', False) not in second: e.append('SHOWF (no file) printed %r' % second[-300:])
    print('then SHOWF with no file: "no file" (BACK spoiled the old note): %s' % ('OK' if not e else 'FAIL'))
    [print('    ' + x) for x in e]; ok &= not e
    print('ALL PASS' if ok else 'SOME FAILED')
    return ok


if __name__ == '__main__':
    sys.exit(0 if main() else 1)
