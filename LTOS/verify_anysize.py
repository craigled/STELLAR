# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""COPY and SORT of files too big for memory, in the simulator, against the files themselves and Python's sort.

  copy    a 70 KB file to a new name, over another (N, then Y), onto itself, into a folder by its name, by a wildcard; its messages in
          a log with >> while it copies; a copy of 0 bytes, of 512, of 513
  sort    30 KB: each option; a _SORT1.TMP left by a power cut
  sort2   > the file itself; >> a file whose last sector is part full; a pipe; from a script; on the screen; 0 bytes
          dropped, long lines cut at 255; no such file
  passes  170 KB: more runs than are merged at a time, so two passes
  full    a card with too little room: COPY and SORT say so, no file changed, nothing left behind

    python3 LTOS/verify_anysize.py [part ...] [-v]        (all of them, side by side, if none is named)
"""
import os, random, subprocess, sys
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE)
import verify_phase0 as V, verify_phase1 as P1, verify_phase2 as P2, verify_phase3 as P3, build
from verify_uniqsort import sort
N, CAP = 16384, 30_000_000_000
PARTS = ('copy', 'sort', 'sort2', 'passes', 'full')


def text(n, seed):
    r = random.Random(seed); d = b''
    while len(d) < n:
        d += (b'%d ' % r.randint(-500, 5000) if r.random() < .6 else b'') + bytes(r.choice(b'abcdefgh ') for _ in range(r.randint(0, 70))) + b'\r\n'
    return d[:n - 2] + b'\r\n'


def run(files, cmds, dirs=(), answers=None, fill=0):
    """A card with these files, the commands typed one at a time -> what each printed, the files after, the 1802's seconds."""
    kimg, _ = build.kernel(); mem, _, _ = build.build(kimg); cf, _, _ = P1.installed(mem, N)
    own = set()
    def put(m):
        own.update(os.listdir(m))
        os.makedirs(m + '/BIN')
        for d in dirs: os.makedirs(m + '/' + d)
        for f, d in files.items(): open(m + '/' + f, 'wb').write(d)
        for p in ('copy', 'sort', 'head', 'wc', 'sh', 'pipe', 'echo'): open('%s/BIN/%s.PRG' % (m, p.upper()), 'wb').write(build.prg(p))
        if fill:
            s = os.statvfs(m); open(m + '/FILL.BIN', 'wb').write(bytes(s.f_bavail * s.f_frsize - fill))
    P1.load_image(cf, P2.mac(V.image(cf, N), put)[0])
    later = []
    for c in cmds[1:] + ['MON']:
        later.append(('LTOS> ', b'    ' + c.encode() + b'\r'))        # (after a pipe or a script the first keys can be lost)
        for a in (answers or {}).get(c, ()): later.append(('(Y/N) ', a))
    b, st, t = P3.session(cf, cmds[0].encode() + b'\r', rtc=P3.clock(), later=later, cap=CAP)
    if '-v' in sys.argv: print(t[-3000:])
    img = V.image(cf, N); fs, _ = P2.fsck_free(img)
    def get(m): return {os.path.relpath(os.path.join(d, f), m): open(os.path.join(d, f), 'rb').read() for d, _, fl in os.walk(m)
                        for f in fl if '/.' not in d[len(m):] and f[0] != '.' and '/BIN' not in d and (d != m or f not in own)}
    out = {}; i = t.index('Type HELP')
    for c in cmds:
        assert c in t[i:], 'no %s after %r' % (c, t[i - 100:][-1500:])
        i = t.index(c, i) + len(c); out[c] = t[i:t.find('LTOS> ', i)].replace('\r', '')
    e = [] if fs == 0 else ['fsck_msdos: %s' % fs]
    g = P2.mac(img, get)[1]
    e += ['%s left behind' % f for f in g if 'TMP' in f]
    return out, g, e


def lf(d): return d.replace(b'\r', b'')


def t_copy():
    a, o = text(70000, 1), text(3000, 2)
    F = {'A.TXT': a, 'OLD.TXT': o, 'KEEP.TXT': o, 'E.DAT': b'', 'S.DAT': bytes(range(256)) * 2, 'T.DAT': b'x' * 513, 'B.DAT': a[:40000], 'LOG': b'start\n'}
    C = ['COPY A.TXT N.TXT', 'COPY A.TXT OLD.TXT', 'COPY A.TXT KEEP.TXT', 'COPY A.TXT A.TXT', 'COPY *.DAT D', 'COPY A.TXT D/L.TXT >> LOG',
         'COPY *.DAT D2 >> LOG', 'COPY *.DAT D', 'COPY NOPE.TXT X.TXT', 'COPY A.TXT', 'COPY A.TXT D', 'COPY A.TXT D/', 'COPY A.TXT A*.X']
    t, g, e = run(F, C, ('D', 'D2'), {C[1]: [b'Y'], C[2]: [b'N'], C[3]: [b'Y'], C[11]: [b'N']})
    want = dict(F, **{'N.TXT': a, 'OLD.TXT': a, 'D/L.TXT': a, 'D/A.TXT': a})
    for f in ('E.DAT', 'S.DAT', 'T.DAT', 'B.DAT'): want['D/' + f] = want['D2/' + f] = F[f]
    want['LOG'] = b'start\nSaved L.TXT, 70000 bytes.\n  E.DAT\n  S.DAT\n  T.DAT\n  B.DAT\n4 copied.\n'
    for c, w in ((C[0], 'Saved N.TXT, 70000 bytes.'), (C[1], 'replace it? (Y/N)'), (C[7], 'has one already'), (C[7], '0 copied.'), (C[8], 'There is no file NOPE.TXT'),
                 (C[9], 'COPY from to'), (C[10], 'Saved A.TXT, 70000'), (C[11], 'A.TXT is already on the card'), (C[12], 'not a file name')):
        if w not in t[c]: e.append('%s: %r' % (c, t[c]))
    return e + diff(g, want)


def diff(g, want):
    if g.get('LOG') and 'LOG' in want and sorted(g['LOG'].split(b'\n')) == sorted(want['LOG'].split(b'\n')): want['LOG'] = g['LOG']   # (the Mac's order)
    return ['%s: %d bytes, not %d (%r)' % (f, len(g[f]), len(want[f]), g[f][:60]) if f in g else 'no ' + f for f in want if g.get(f) != want[f]] + ['%s: not wanted' % f for f in g if f not in want]


def t_sort():
    a = text(24000, 3)
    F = {'A.TXT': a, '_SORT1.TMP': b'left' * 700, '_SORT2.TMP': b'left'}
    C = ['SORT A.TXT > 1.OUT', 'SORT -r A.TXT > 2.OUT', 'SORT -n A.TXT > 3.OUT', 'SORT -rnu A.TXT > 4.OUT']
    t, g, e = run(F, C)
    g.pop('_SORT2.TMP', 0); e = [x for x in e if '_SORT2' not in x]     # (only a file that needs it takes that one away)
    return e + diff(g, {'A.TXT': a, '1.OUT': sort(a), '2.OUT': sort(a, r=True), '3.OUT': sort(a, n=True), '4.OUT': sort(a, True, True, True)})


def t_sort2():
    s = text(14000, 4); z = b'zero\x00s\n' + b'q' * 300 + b'\n' + s
    F = {'S.TXT': s, 'Z.TXT': z, 'P.TXT': b'before\n' * 100, 'T.SH': b'SORT -r S.TXT > T.OUT\necho done\n'}
    C = ['SORT -u S.TXT > S.TXT', 'SORT Z.TXT >> P.TXT', 'SORT S.TXT | HEAD -n 3', 'T.SH', 'SORT S.TXT', 'SORT NOPE.TXT > Z.TXT']
    t, g, e = run(F, C)
    u = sort(s, u=True); want = dict(F, **{'S.TXT': u, 'P.TXT': F['P.TXT'] + sort(z.replace(b'\x00', b'')), 'T.OUT': sort(u, r=True)})
    if not t[C[4]].endswith(u.decode()[-3000:]): e.append('on the screen: %r' % t[C[4]][-200:])
    three = u.decode().split('\n')[:3]
    if not t[C[2]].endswith('\n'.join(three) + '\n'): e.append('the pipe: %r, not %r' % (t[C[2]], three))
    if 'done' not in t[C[3]]: e.append('the script: %r' % t[C[3]])
    if 'There is no file NOPE.TXT' not in t[C[5]]: e.append('no file: %r' % t[C[5]])
    return e + diff(g, want)


def t_passes():
    a = text(170000, 5); t, g, e = run({'A.TXT': a}, ['SORT -n A.TXT > 1.OUT'])
    return e + diff(g, {'A.TXT': a, '1.OUT': sort(a, n=True)})


def t_full():
    a, o = text(40000, 6), text(3000, 7); F = {'A.TXT': a, 'OLD.TXT': o}
    C = ['COPY A.TXT N.TXT', 'COPY A.TXT OLD.TXT', 'SORT A.TXT > OLD.TXT', 'SORT A.TXT', 'COPY OLD.TXT N2.TXT', 'SORT OLD.TXT > S.OUT']
    t, g, e = run(F, C, (), {C[1]: [b'Y']}, fill=24000)
    for c in C[:4]:
        if 'full' not in t[c]: e.append('%s: %r' % (c, t[c]))
    g.pop('FILL.BIN')
    return e + diff(g, dict(F, **{'N2.TXT': o, 'S.OUT': sort(o)}))


def main():
    names = [a for a in sys.argv[1:] if a in PARTS]
    if len(names) == 1:
        e = globals()['t_' + names[0]](); print('%s: %s' % (names[0], 'OK' if not e else 'FAIL')); [print('    ' + x[:400]) for x in e[:12]]
        return not e
    ps = [subprocess.Popen([sys.executable, os.path.abspath(__file__), n] + sys.argv[1:].count('-v') * ['-v'], stdout=subprocess.PIPE, text=True) for n in names or PARTS]
    outs = [p.communicate()[0] for p in ps]
    for o in outs: print('\n'.join(l for l in o.split('\n') if l and not l.startswith(('kernel:', 'boot sector', 'installer'))))
    ok = all(p.returncode == 0 for p in ps); print('\nCOPY, SORT of any size: %s' % ('ALL PASS' if ok else 'FAIL'))
    return ok


if __name__ == '__main__':
    sys.exit(0 if main() else 1)
