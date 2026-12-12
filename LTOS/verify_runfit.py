# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""RUNFIT (runfit.inc) in XFER and SYSRX on the simulated Elf2K: a card whose first free clusters are lone gaps (every
other one of its first 40 free clusters marked bad in the FAT). The kernel alone would split a 2-cluster file across a used
cluster; with RUNFIT each file sent lands in one run of clusters, byte for byte, fsck clean.

  1. XFER -R /LIB/TWO.OVL (1,022 bytes, 2 clusters) and /LIB/THREE.OVL (1,400 bytes, 3 clusters);
  2. SYSRX with a bundle of FOUR.OVL (1,500 bytes) and FIVE.OVL (900 bytes) (to the root: this card has no /BIN);
  3. a card with no run long enough (every other free cluster marked bad): the file is still saved, in pieces.

    python3 LTOS/verify_runfit.py
"""
import os, struct, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import verify_phase0 as V
import verify_phase1 as P1
import verify_phase2 as P2
import verify_xfer as X
import elfser as E
import build

NSEC = 16384                                            # an 8 MB card: 1-sector clusters


def fat(img):
    """-> (FAT entries, {path: its cluster chain})"""
    off = struct.unpack_from('<I', img, 0x1BE + 8)[0] * 512
    bps, spc, res, nf, rootn = struct.unpack('<HBHBH', img[off + 11:off + 19]); spf = struct.unpack_from('<H', img, off + 22)[0]
    f0 = off + res * bps; root = f0 + nf * spf * bps; data = root + rootn * 32
    ent = list(struct.unpack_from('<%dH' % (spf * bps // 2), img, f0))
    def chain(c):
        out = []
        while 2 <= c < 0xFFF8 and len(out) < 70000: out.append(c); c = ent[c]
        return out
    chains = {}
    def walk(raw, pre):
        for i in range(0, len(raw), 32):
            e = raw[i:i + 32]
            if e[0] == 0: break
            if e[0] == 0xE5 or e[11] == 0x0F or e[11] & 8: continue
            n = e[:8].decode('latin1').strip(); x = e[8:11].decode('latin1').strip(); nm = n + ('.' + x if x else '')
            if nm in ('.', '..'): continue
            c = struct.unpack_from('<H', e, 26)[0]
            if e[11] & 0x10: walk(b''.join(img[data + (k - 2) * spc * bps:data + (k - 1) * spc * bps] for k in chain(c)), pre + nm + '/')
            else: chains[pre + nm] = chain(c)
    walk(img[root:data], '')
    return ent, chains


def lone_gaps(img, n):
    """every other one of the first n free clusters (None: all) marked bad ($FFF7) in both FATs: lone gaps"""
    img = bytearray(img)
    off = struct.unpack_from('<I', img, 0x1BE + 8)[0] * 512
    bps, spc, res, nf = struct.unpack('<HBHB', img[off + 11:off + 17]); spf = struct.unpack_from('<H', img, off + 22)[0]
    f0 = off + res * bps
    ent, _ = fat(bytes(img))
    free = [c for c in range(2, len(ent)) if ent[c] == 0][:n]
    for c in free[1::2]:
        for k in range(nf): struct.pack_into('<H', img, f0 + k * spf * bps + 2 * c, 0xFFF7)
    return bytes(img)


def one_run(ch): return all(b == a + 1 for a, b in zip(ch, ch[1:]))


def main():
    ok = True
    def report(label, e):
        nonlocal ok
        print('%s: %s' % (label, 'OK' if not e else 'FAIL')); [print('    ' + str(x)[:200]) for x in e]; ok &= not e
    kimg, _ = build.kernel()
    mem, _, _ = build.build(kimg)
    cf0, e2k, st = P1.installed_full(mem, NSEC)
    img0 = V.image(cf0, NSEC)

    gapped, _ = P2.mac(img0, lambda m: os.mkdir(os.path.join(m, 'LIB')))
    gapped = lone_gaps(gapped, 40)                      # the first 40 free clusters: 20 lone gaps
    ent, _ = fat(gapped)
    free = [c for c in range(2, len(ent)) if ent[c] == 0]
    lone = free[0] + 1 not in free
    report('the test card: its first free cluster (%d) is a lone gap, so the kernel alone would split a 2-cluster file' % free[0],
           [] if lone else ['first free clusters %r: no lone gap to test with' % free[:8]])

    def card(img):
        cf = P1.CV.CF(sectors=NSEC); P1.load_image(cf, img); return cf
    def put(img, name, data):
        cf = card(img)
        u, st, t = X.run(cf, b'XFER -R %s\r' % name.encode(), E.xput(data, lambda *a: None), later=[('LTOS> ', b'MON\r')])
        return V.image(cf, NSEC), u, t
    def check(img, e, want, runs=True):
        fl = X.files(img); _, ch = fat(img)
        for p, d in want.items():
            if fl.get(p) != d: e.append('%s: %s' % (p, 'missing' if p not in fl else 'different'))
            elif runs and not one_run(ch.get(p, [])): e.append('%s in pieces: clusters %r' % (p, ch.get(p)))
        rc, _ = P2.fsck_free(img)
        if rc: e.append('fsck_msdos %d' % rc)
        return ch

    # 1. XFER
    two, three = bytes(range(256)) * 3 + bytes(254), bytes((7 * k) & 0xFF for k in range(1400))
    e = []
    img, u, t = put(gapped, '/LIB/TWO.OVL', two)
    if u.result is not True: e.append('xput %r: %r' % (u.result, t[-200:]))
    img, u, t = put(img, '/LIB/THREE.OVL', three)
    if u.result is not True: e.append('xput %r: %r' % (u.result, t[-200:]))
    ch = check(img, e, {'LIB/TWO.OVL': two, 'LIB/THREE.OVL': three})
    report('XFER: TWO.OVL in one run %r, THREE.OVL in one run %r; exact, fsck clean' % (ch.get('LIB/TWO.OVL'), ch.get('LIB/THREE.OVL')), e)

    # 2. SYSRX with a bundle of two .OVL files
    four, five = bytes((3 * k + 1) & 0xFF for k in range(1500)), bytes((5 * k + 2) & 0xFF for k in range(900))
    p = build.pak([(b'FOUR    OVL', four), (b'FIVE    OVL', five)])
    p = p.ljust((len(p) + 511) // 512 * 512, b'\0')
    data = (len(p).to_bytes(4, 'little') + bytes([1, len(p) // 512])).ljust(512, b'\0') + p
    E.xsys.t0 = 0
    E.time = type('T', (), {'time': staticmethod(lambda: 0), 'sleep': staticmethod(lambda x: None)})
    cf = card(gapped)
    u, st, t = X.run(cf, b'SYSRX\r', E.xsys(data, lambda *a: None), later=[('LTOS> ', b'MON\r')], cap=1_500_000_000)
    img = V.image(cf, NSEC)
    e = []
    if u.result is not True or ' files saved.' not in t or 'NOT saved' in t: e.append('%r %r' % (u.result, t[-300:]))
    ch = check(img, e, {'FOUR.OVL': four, 'FIVE.OVL': five})          # (this card has no /BIN: SYSRX puts them in the root)
    report('SYSRX: FOUR.OVL in one run %r, FIVE.OVL in one run %r; exact, fsck clean' % (ch.get('FOUR.OVL'), ch.get('FIVE.OVL')), e)

    # 3. no run long enough: every other free cluster marked bad ($FFF7) in both FATs, so all are lone gaps
    full = lone_gaps(gapped, None)
    ent, _ = fat(full)
    free = [c for c in range(2, len(ent)) if ent[c] == 0]
    e = []
    if any(b == a + 1 for a, b in zip(free, free[1:])): e.append('the test card still has a run of 2 free clusters')
    img, u, t = put(full, '/LIB/TWO.OVL', two)
    if u.result is not True: e.append('xput %r: %r' % (u.result, t[-200:]))
    check(img, e, {'LIB/TWO.OVL': two}, runs=False)
    report('No run of 2 free clusters anywhere (%d lone gaps): TWO.OVL still saved, exact, fsck clean' % len(free), e)

    print('\nRUNFIT: %s' % ('ALL PASS' if ok else 'FAIL'))
    return ok


if __name__ == '__main__':
    sys.exit(0 if main() else 1)
