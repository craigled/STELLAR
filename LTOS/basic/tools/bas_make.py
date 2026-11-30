# Each game typed into RCBASIC on the simulated Elf2K, line by line (each after the prompt), then PRINT FRE() and
# SAVE "NAME.BAS"; the .BAS files taken off the card into out/. Lines RCBASIC refused are reported.
#   bas_make.py FILE.txt [FILE.txt ...]
import os, re, sys
L = os.path.expanduser('~/Projects/stellar-1802/LTOS'); sys.path.insert(0, L); os.chdir(L)
import build, verify_phase0 as V, verify_phase1 as P1, verify_phase2 as P2, verify_phase3 as P3, verify_rcbasic as R
G = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'work')   # (the work, made here)
OUTD = os.path.join(G, 'out'); os.makedirs(OUTD, exist_ok=True)
kimg, _ = build.kernel(); mem, _, _ = build.build(kimg)
cf0, e2k, st = P1.installed_full(mem, 16384)
img0, _ = P2.mac(V.image(cf0, 16384), lambda m: open(os.path.join(m, 'RCBASIC.PRG'), 'wb').write(R.prg()))
for path in sys.argv[1:]:
    name = re.sub(r'^RC-|\.txt$', '', os.path.basename(path))[:8].upper()
    src = [l.rstrip('\r\n') for l in open(path, encoding='latin-1')]
    lines = [l for l in src if l.strip()]
    cf = __import__('cftest_verify').CF(sectors=16384); P1.load_image(cf, img0)
    P = '>'
    later = [('LTOS> ', b'RCBASIC\r'), ('Riley', b''.join(l.encode('latin-1') + b'\r' for l in lines))]   # (typed ahead: safe while
                                                                                                         #  lines are only stored)
    later += [(P, b'PRINT FRE();CHR$(64);CHR$(35)\r'), ('@#', b''), ('\r>', ('SAVE "%s.BAS"\r' % name).encode()),
              ('\r>', b'BYE\r'), ('LTOS> ', b'MON\r')]     # (each waits for a mark the last one printed:
                                                         #  keys typed while a command runs are eaten by its Esc poll)
    b = V.Elf2K(cf, keys=b'', later=later); b.rtc = P3.clock()
    s = b.boot_rom(int(os.environ.get("CAP", "2000000000")))
    raw = b.text(); open(os.path.join(OUTD, name + '.raw'), 'w').write(repr(raw[-400:]))
    t = raw.replace('\r', '')
    errs = []
    for l in lines:                                     # a line, then (before the next prompt) an error?
        i = t.find(l + '\n')
        if i < 0: errs.append(('not echoed', l)); continue
        j = t.find('\n>', i)
        reply = t[i + len(l) + 1:j]
        if reply.strip(): errs.append((reply.strip()[:40], l[:70]))
    fre = re.findall(r'(-?\d+)@#', t)
    got = {}
    P2.mac(V.image(cf, 16384), lambda m: got.update(b=open(os.path.join(m, name + '.BAS'), 'rb').read() if os.path.exists(os.path.join(m, name + '.BAS')) else None))
    if got['b']: open(os.path.join(OUTD, name + '.BAS'), 'wb').write(got['b'])
    open(os.path.join(OUTD, name + ".log"), "w").write(t)
    print('%-9s %3d lines, %5d chars; .BAS %s bytes; FRE() %s; %s; refused: %d' % (name, len(lines), sum(len(l) for l in lines), len(got['b']) if got['b'] else None, fre[-1] if fre else '?', s, len(errs)))
    for e in errs[:12]: print('      %-40s  %s' % e)
