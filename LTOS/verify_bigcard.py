# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""A card as big as Craig's 512 MB Transcend (996,912 sectors, 62,268 clusters of 8 KB), its first 36 MB full (a
FILL.BIN from the Mac takes the low clusters, as Craig's files did): the editors' documents lie past sector 65,535.
ATTACH's note carries each sector number's third byte (+62 the document's, +63 its directory sector's, 2026-12-17);
NANO, LTWRITER and STWRITER use them. (It used to keep every document below sector 65,536, and on Craig's card -
the low 2 MB stretches each holding a file - said "The card has no free 128 KB stretch for the document.")

  * MKDIR SRC (its cluster past the full part: its directory sector is past 65,535 too), NANO MENU.C written; NANO
    MENU.C again (laid out already: only the note) and a line added; LTWRITER L.TXT; TYPE each; FSCK clean;
  * STWRITER S.TXT in /SRC (20 KB from the Mac: ATTACH copies it into its run, past 65,535), a line added, ^W;
  * the files as the Mac reads them, each document's first sector and /SRC's directory sector past 65,535,
    the Mac's fsck_msdos clean.

    python3 LTOS/verify_bigcard.py [-v]
"""
import os, re, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, '..', 'Firmware-Math'))
import verify_phase0 as V
import verify_phase1 as P1
import verify_phase2 as P2
import verify_phase3 as P3
import verify_phase4 as P4
import verify_phase5 as P5
import build

N = 996912
LST = os.path.join(HERE, '..', 'APPLICATIONS', 'Lite-Writer-3', 'Lite-Writer-3.lst')
le = lambda x, o, n: int.from_bytes(x[o:o + n], 'little')


def where(img, path):
    """(the file's first data sector, its directory entry's sector) - FAT16, path like 'SRC/MENU.C'."""
    sec = lambda i: img[i * 512:i * 512 + 512]
    ps = le(sec(0), 0x1C6, 4); bs = sec(ps)
    spc, res, nf, nroot, fsz = bs[13], le(bs, 14, 2), bs[16], le(bs, 17, 2), le(bs, 22, 2)
    fat = ps + res; root = fat + nf * fsz; data = root + nroot * 32 // 512
    c2s = lambda c: data + (c - 2) * spc
    def chain(c):
        while 2 <= c < 0xFFF8:
            yield c
            c = le(sec(fat + c * 2 // 512), c * 2 % 512, 2)
    secs = list(range(root, data))
    parts = path.split('/')
    for k, p in enumerate(parts):
        n, _, x = p.partition('.'); want = (n.ljust(8) + x.ljust(3)).encode()
        hit = None
        for s in secs:
            x = sec(s)
            for o in range(0, 512, 32):
                if x[o:o + 11] == want: hit = (le(x, o + 26, 2), s)
            if hit: break
        if not hit: return None
        if k == len(parts) - 1: return c2s(hit[0]), hit[1]
        secs = [c2s(c) + i for c in chain(hit[0]) for i in range(spc)]


def main():
    v = '-v' in sys.argv
    ok = True
    def report(label, e):
        nonlocal ok
        print('%s: %s' % (label, 'OK' if not e else 'FAIL')); [print('    ' + x) for x in e[:12]]; ok &= not e
    kimg, _ = build.kernel()
    mem, _, _ = build.build(kimg)
    cf, e2k, st = P1.installed_full(mem, N)
    lines = [b'Line %04d of the long document.\n' % i for i in range(1, 641)]
    BIG = b''.join(lines)                                             # 20,480 bytes
    lw3 = build.stl_of(open(LST, encoding='latin1').read())
    def fill(m):                                                      # (STWRITER.STL first: STELLAR loads an app below
        os.makedirs(os.path.join(m, 'BIN'), exist_ok=True)            #  sector 65,536 only - as on Craig's card)
        open(os.path.join(m, 'BIN', 'STWRITER.STL'), 'wb').write(lw3)
        with open(os.path.join(m, 'FILL.BIN'), 'wb') as f: f.write(bytes(36 << 20))
    img, _ = P2.mac(V.image(cf, N), fill)
    P1.load_image(cf, img)
    lowest = where(img, 'FILL.BIN')
    clean = lambda t: re.sub(r'\x1b\[[0-9;?]*[A-Za-z]', ' ', t.replace('\r', ''))
    c = lambda x: ('> ', x.encode() + b'\r')
    b = V.Elf2K(cf, keys=b'', later=[
        ('LTOS> ', b'MKDIR SRC\r'), c('CD SRC'),
        c('NANO MENU.C'), ('NANO 1.1', b'int main() {\r}\r\x0f'), ('Wrote ', b'\x18'),
        c('NANO MENU.C'), ('NANO 1.1', b'// the menu\r\x0f'), ('Wrote ', b'\x18'),
        c('LTWRITER L.TXT'), (' LTWRITER ', b'Written past sector 65,535.\r\x0f'), ('bytes to L.TXT', b'\x18'),
        c('TYPE MENU.C'), c('TYPE L.TXT'), c('FSCK'), c('MON')]); b.rtc = P3.clock()
    s = b.boot_rom(16_000_000_000)
    t = clean(b.text())
    if v: print(t[-2500:])
    e = []
    if s != 'stop': e.append('the end: %s %r' % (s, t[-400:]))
    if 'stretch' in t or 'too far' in t: e.append('ATTACH refused: %r' % t[-300:])
    if 'No problems found' not in t.split('/SRC> FSCK')[-1]: e.append('FSCK: %r' % t.split('/SRC> FSCK')[-1][-300:])
    img = V.image(cf, N)
    _, fl = P2.mac(img, P5.walk)
    want = {'SRC/MENU.C': b'// the menu\nint main() {\n}\n', 'SRC/L.TXT': b'Written past sector 65,535.\n'}
    for k, w in want.items():
        if fl.get(k) != w: e.append('%s on the Mac: %r' % (k, fl.get(k)))
    m, l = where(img, 'SRC/MENU.C'), where(img, 'SRC/L.TXT')
    print('    (FILL.BIN from sector %s; MENU.C at sector %s, its entry in sector %s; L.TXT at %s, entry %s)'
          % (lowest and lowest[0], m and m[0], m and m[1], l and l[0], l and l[1]))
    for nm, x in (('MENU.C', m), ('L.TXT', l)):
        if not x: e.append('%s not found' % nm)
        elif x[0] < 65536 or x[1] < 65536: e.append('%s: sectors %d / %d - not past 65,535' % ((nm,) + x))
    rc, _ = P2.fsck_free(img)
    if rc: e.append('fsck_msdos: %d' % rc)
    report('486 MB card, its first 36 MB full: MKDIR SRC, NANO MENU.C, NANO MENU.C again, LTWRITER L.TXT - '
           'written past sector 65,535 (the folder too), read back by TYPE and the Mac; FSCK and fsck_msdos clean', e)

    # STWRITER: a 20 KB document from the Mac, copied into its run by ATTACH, a line added, ^W
    def put(m):
        open(os.path.join(m, 'SRC', 'S.TXT'), 'wb').write(BIG)
    img, _ = P2.mac(img, put)
    P1.load_image(cf, img)
    b = V.Elf2K(cf, keys=b'CD SRC\r', later=[('/SRC> ', b'STWRITER S.TXT\r'), ('press any key', b' '), ('^W writes it back', b'ZZZ\x17'),
                                              ('bytes to S.TXT', b'\x18')]); b.rtc = P3.clock(); cc = b.c
    cc.R[2] = 0x7EF0; cc.X = 2; cc.R[0xE] = 0x0100; cc.R[3] = 0xFF00; cc.P = 3
    st = P4.run_to_back(b, 12_000_000_000)
    t = clean(b.text())
    if v: print(t[-1500:])
    e = []
    if 'bytes to S.TXT' not in t: e.append('not written: %s %r' % (st, t[-500:]))
    img = V.image(cf, N)
    _, fl = P2.mac(img, P5.walk)
    if fl.get('SRC/S.TXT') != b'ZZZ' + BIG: e.append('S.TXT on the Mac: %r' % (fl.get('SRC/S.TXT') or b'')[:80])
    x = where(img, 'SRC/S.TXT')
    print('    (S.TXT at sector %s, its entry in sector %s)' % (x and x[0], x and x[1]))
    if not x or x[0] < 65536 or x[1] < 65536: e.append('S.TXT: %r - not past 65,535' % (x,))
    rc, _ = P2.fsck_free(img)
    if rc: e.append('fsck_msdos: %d' % rc)
    report('STWRITER S.TXT (20,480 bytes, copied by ATTACH): ZZZ typed, ^W - written past sector 65,535, '
           'read back by the Mac; fsck_msdos clean', e)
    print('\nBig card: %s' % ('ALL PASS' if ok else 'FAIL'))
    return ok


if __name__ == '__main__':
    sys.exit(0 if main() else 1)
