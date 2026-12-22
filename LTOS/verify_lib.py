# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""/LIB: the programs' parts (NANO.OVL, LC0-4.OVL, LTPLAN0-3.OVL) and CC.LIB in /LIB, and nowhere else; the programs in
/BIN. NANO opens and ^X leaves; LC's Help (LC2.OVL) shows; LTPLAN's overview (LTPLAN0.OVL) shows; CC compiles with
/LIB/CC.LIB, ASM makes the .PRG and it runs. (A card without /LIB: the other tests, the parts in /BIN or the root.)

    python3 LTOS/verify_lib.py [-v]
"""
import os, re, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import verify_phase0 as V
import verify_phase1 as P1
import verify_phase2 as P2
import verify_phase3 as P3
import build

N = 32768


def main():
    v = '-v' in sys.argv
    ok = True
    def report(label, e):
        nonlocal ok
        print('%s: %s' % (label, 'OK' if not e else 'FAIL')); [print('    ' + x) for x in e[:12]]; ok &= not e
    kimg, _ = build.kernel()
    mem, _, _ = build.build(kimg)
    cf, e2k, st = P1.installed(mem, N)
    sysf = dict(build.samples())
    lib = {n: d for n, d in sysf.items() if n[8:] in (b'OVL', b'LIB')}
    want = {b'NANO    OVL', b'LC0     OVL', b'LC4     OVL', b'LTPLAN0 OVL', b'LTPLAN3 OVL', b'CC      LIB', b'STD     LIB', b'FILE    LIB', b'OVL     LIB'}
    e = ['not in the bundle: %r' % sorted(want - set(lib))] if want - set(lib) else []
    nm = lambda n: n[:8].decode().strip() + '.' + n[8:].decode().strip()

    def put(m):
        b = os.path.join(m, 'BIN'); L = os.path.join(m, 'LIB'); s = os.path.join(m, 'SRC')
        for d in (b, L, s): os.makedirs(d, exist_ok=True)
        for p in ('NANO', 'ATTACH', 'LC', 'LTPLAN', 'CC', 'ASM', 'CD'):
            f = os.path.join(m, p + '.PRG')
            if os.path.exists(f): os.remove(f)
            open(os.path.join(b, p + '.PRG'), 'wb').write(sysf[(p.ljust(8) + 'PRG').encode()])
        for n, d in lib.items():
            f = os.path.join(m, nm(n))
            if os.path.exists(f): os.remove(f)
            open(os.path.join(L, nm(n)), 'wb').write(d)
        open(os.path.join(s, 'HI.C'), 'w').write('void main() { print("hi from /LIB"); }\n')
    img, _ = P2.mac(V.image(cf, N), put)
    P1.load_image(cf, img)
    seen = {}
    P2.mac(img, lambda m: seen.update({os.path.relpath(os.path.join(d, f), m).upper() for d, _, fs in os.walk(m) for f in fs}
                                      and {} or {os.path.relpath(os.path.join(d, f), m).upper(): 1 for d, _, fs in os.walk(m) for f in fs}))
    stray = [p for p in seen if p.endswith(('.OVL', '.LIB')) and not p.startswith('LIB/')]
    if stray: e.append('parts outside /LIB: %r' % stray)

    P = 'LTOS> '
    later = [(P, b'NANO NOTE.TXT\r'), ('NANO 1.1', b'\x18'),
             (P, b'LTPLAN\r'), ('Esc quit', b'\x1b'),
             (P, b'CD SRC\r')] + [('/SRC> ', c + b'\r') for c in (b'CC HI', b'ASM HI', b'HI', b'CD /')] + \
            [(P, b'LC\r'), ('Esc quit', b'1'), ('the keys', b' ')]     # (last: a lone Esc wants a pause this feeder has not)
    if os.environ.get('LIBSTEPS'):                        # (to try one part alone: LIBSTEPS=nano,ltplan,cc,lc)
        part = {'nano': later[0:2], 'ltplan': later[2:4], 'cc': later[4:9], 'lc': later[9:]}
        later = sum((part[k] for k in os.environ['LIBSTEPS'].split(',')), []) + [(P, b'MON\r')]
    b = V.Elf2K(cf, keys=b'', later=later); b.rtc = P3.clock()
    s = b.boot_rom(30_000_000_000)
    t = re.sub(r'\x1b\[[0-9;?]*[A-Za-z]', '', b.text().replace('\r', ''))
    if v: print(t[-4000:])
    if s not in ('stop', 'stuck') or not t.rstrip().endswith('Esc quit') and 'Esc quit' not in t[-3000:]:
        e.append('the end: %s %r' % (s, t[-400:]))
    if 'Esc quit' not in t.split('LTPLAN', 1)[-1]: e.append('LTPLAN: no overview (LTPLAN0.OVL)')
    if 'missing' in t or 'not on the card' in t or 'no CC.LIB' in t: e.append('a part not found: %r' % t[-600:])
    if 'NANO 1.1' not in t: e.append('NANO did not open')
    if 'LTOS Commander - the keys' not in t: e.append('LC: no Help (LC2.OVL)')
    if 'hi from /LIB' not in t: e.append('CC HI / ASM HI / HI: %r' % t[-500:])
    report('/LIB only: NANO (NANO.OVL), LC Help (LC2.OVL), LTPLAN (LTPLAN0.OVL), CC with /LIB/CC.LIB - ASM - run', e)
    if os.environ.get('LIBIMG'): open(os.environ['LIBIMG'], 'wb').write(V.image(cf, N))
    rc, _ = P2.fsck_free(V.image(cf, N))
    report('fsck_msdos: the card clean', ['fsck_msdos: %d' % rc] if rc else [])
    print('\nLIB: %s' % ('ALL PASS' if ok else 'FAIL'))
    return ok


if __name__ == '__main__':
    sys.exit(0 if main() else 1)
