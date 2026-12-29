# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""tsn -> ASM: LTOS's ASM.PRG (in the simulated Elf2K) against a18 on tsn's output: MEMVERSE.C, TIMER.C, SPLASH.C, the /SRC examples,
tsc_verify's tests (python3 SC/tsn_asm_verify.py [notests] [name ...]). Each .ASM put on a card, ASM run on it, the .PRG compared byte for byte; the time for each."""
import os, re, sys, glob, tempfile
R = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')
sys.path.insert(0, os.path.join(R, 'LTOS')); sys.path.insert(0, os.path.join(R, 'SC'))
import verify_phase0 as V, verify_phase1 as P1, verify_phase2 as P2, verify_phase3 as P3, build
import tsc, tsn, tsc_verify as TV

only = [a for a in sys.argv[1:] if a != 'notests']
srcs = {} if 'notests' in sys.argv else {n: open(os.path.join(R, 'SC/native/%s.C' % n), encoding='latin-1').read() for n in ('MEMVERSE',)}
for f in sorted(glob.glob(os.path.join(R, 'LTOS/src/*.SC'))):
    srcs[os.path.basename(f)[:-3].upper()] = open(f, encoding='latin-1').read()
for n in ('SPLASH', 'TIMER', 'CAT', 'CLS', 'DATE', 'ECHO', 'POS', 'SLEEP', 'TIME', 'TYPE'):
    srcs[n] = open(os.path.join(R, 'LTOS/src/%s.C' % n), encoding='latin-1').read()
for k, (src, _, _) in ({} if 'notests' in sys.argv else TV.TESTS).items():
    srcs['T' + k.upper()[:7]] = src
if only: srcs = {k: v for k, v in srcs.items() if k in only}
tmp = tempfile.mkdtemp()
asm, want = {}, {}
for k, src in srcs.items():
    try: text = tsn.compile_text(src)
    except tsc.Error as e: print('%-9s skip (%s)' % (k, e.msg)); continue
    want[k], _ = tsn.assemble(text, os.path.join(tmp, k)); asm[k] = text
kimg, _ = build.kernel()
mem, _, _ = build.build(kimg)
n = 32768
cf, e2k, st = P1.installed(mem, n)
def put(m):
    b = os.path.join(m, 'BIN'); os.makedirs(b, exist_ok=True)
    for p in ('ASM', 'CD'): open(os.path.join(b, p + '.PRG'), 'wb').write(build.prg(p.lower()))
    d = os.path.join(m, 'SRC'); os.mkdir(d)
    for k, t in asm.items(): open(os.path.join(d, k + '.ASM'), 'w').write(t)
img, _ = P2.mac(V.image(cf, n), put)
P1.load_image(cf, img)
cmds = ['ASM ' + k for k in asm]
later = [('LTOS> ', b'CD SRC\r')] + [('/SRC> ', x.encode() + b'\r') for x in cmds + ['MON']]
b = V.Elf2K(cf, keys=b'', later=later)
b.rtc = P3.clock()
at = []
f0 = b.u.feed
def feed():
    k = len(b.u.later); f0()
    if len(b.u.later) < k: at.append(b.steps)
b.u.feed = feed
s = b.boot_rom(3_000_000_000_000)
t = re.sub(r'\x1b\[[0-9;?]*[A-Za-z]', '', b.text().replace('\r', ''))
parts = re.split(r'(?m)^LTOS /SRC> ', t)[1:]
got = {}
def rd(m):
    for k in asm:
        p = os.path.join(m, 'SRC', k + '.PRG'); got[k] = open(p, 'rb').read() if os.path.exists(p) else None
P2.mac(V.image(cf, n), rd)
ok = s == 'stop'
print('%-9s %6s %6s %5s %8s %8s' % ('program', 'lines', 'bytes', '', '1.79MHz', '3MHz'))
for i, k in enumerate(asm):
    dt = (at[i + 2] - at[i + 1]) if i + 2 < len(at) else None
    same = got[k] == want[k]; ok &= same
    print('%-9s %6d %6d %5s %7.0fs %7.0fs' % (k, asm[k].count('\n'), len(want[k]) - 6, 'SAME' if same else 'DIFF',
          dt / 112000 if dt else -1, dt / 187500 if dt else -1))
    if not same:
        g = got[k] or b''; j = next((x for x in range(min(len(g), len(want[k]))) if g[x] != want[k][x]), None)
        print('    %s bytes, first difference at %s; %r' % (len(g) if got[k] else None, j, parts[i][:300] if i < len(parts) else ''))
print('STEP2: ALL SAME' if ok else 'STEP2: DIFFERENCES (%s)' % s)
