# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""PROTECT on the simulated Elf2K: read-only files.
  1 PROTECT: usage, no file, a folder left alone; one file and a wildcard (/MAN/*.MAN) set the bit, the count said
  2 a protected file is refused, said, and left as it was by RM (one, and a wildcard: none deleted, no "Deleted."),
    DELETE (not in /TRASH), REN, MV (one and a wildcard), COPY onto it, > and >> into it, NANO (ATTACH); while TYPE,
    COPY from it (the copy not protected) and RM of an unprotected file next to it work
  3 PROTECT -U: the bit cleared, RM works again; fsck clean
  4 SYSRX (the card tool's update) over a card with HELP.TXT protected: replaced, and protected still

    python3 LTOS/verify_protect.py [-v]
"""
import os, re, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, '..', 'tools'))
import verify_phase0 as V
import verify_phase1 as P1
import verify_phase2 as P2
import verify_phase3 as P3
import verify_xfer as X
import elfser as E
import build
import cardsync as CS


def attrs(img):
    """{path: attribute byte} for every file and folder on the image."""
    import tempfile
    f = tempfile.NamedTemporaryFile(delete=False); f.write(bytes(img)); f.close()
    im = CS.Image(f.name, check=False); CS.run(im.open(lambda *a: None))
    out, todo = {}, [('/', 0)]
    while todo:
        folder, c = todo.pop()
        for n, a, sz, d, fc in im.entries(c):
            p = CS.CF.join(folder, n); out[p] = a
            if a & 0x10: todo.append((p, fc))
    os.unlink(f.name)
    return out


def main():
    v = '-v' in sys.argv
    ok = True
    def report(label, e):
        nonlocal ok
        print('%s: %s' % (label, 'OK' if not e else 'FAIL')); [print('    ' + str(x)[:200]) for x in e[:12]]; ok &= not e
    kimg, _ = build.kernel()
    mem, _, _ = build.build(kimg)
    n = 16384
    cf, e2k, st = P1.installed_full(mem, n)
    def put(m):
        for p, d in {'DOCS/A.TXT': b'keep me\r\n', 'DOCS/B.TXT': b'delete me\r\n', 'X.TXT': b'other\r\n',
                     'MAN/M1.MAN': b'manual one\r\n', 'MAN/M2.MAN': b'manual two\r\n'}.items():
            q = os.path.join(m, *p.split('/')); os.makedirs(os.path.dirname(q), exist_ok=True); open(q, 'wb').write(d)
    img, _ = P2.mac(V.image(cf, n), put)
    P1.load_image(cf, img)
    def go(steps):
        b = V.Elf2K(cf, keys=b'', later=steps + [c('MON')]); b.rtc = P3.clock()
        s = b.boot_rom(4_000_000_000)
        t = re.sub(r'\x1b\[[0-9;?]*[A-Za-z]', '', b.text().replace('\r', ''))
        if v: print(t[-1500:])
        return s, t, dict((p.split('\n', 1)[0], p.split('\n', 1)[1] if '\n' in p else '') for p in re.split(r'(?m)^LTOS> ', t))
    c = lambda x: ('LTOS> ', x.encode() + b'\r')
    files = lambda: X.files(V.image(cf, n))

    # 1
    e = []
    s, t, P = go([c('PROTECT'), c('PROTECT NOPE.TXT'), c('PROTECT DOCS'), c('PROTECT /DOCS/A.TXT'), c('PROTECT /MAN/*.MAN')])
    A = attrs(V.image(cf, n))
    if 'PROTECT names' not in P.get('PROTECT', ''): e.append('usage: %r' % P.get('PROTECT'))
    if 'No file matches' not in P.get('PROTECT NOPE.TXT', ''): e.append('no file: %r' % P.get('PROTECT NOPE.TXT'))
    if A.get('/DOCS', 0) & 1: e.append('the folder DOCS was protected')
    if '1 file protected' not in P.get('PROTECT /DOCS/A.TXT', ''): e.append('%r' % P.get('PROTECT /DOCS/A.TXT'))
    if '2 files protected' not in P.get('PROTECT /MAN/*.MAN', ''): e.append('%r' % P.get('PROTECT /MAN/*.MAN'))
    for p in ('/DOCS/A.TXT', '/MAN/M1.MAN', '/MAN/M2.MAN'):
        if not A.get(p, 0) & 1: e.append('%s not read-only: %r' % (p, A.get(p)))
    if A.get('/DOCS/B.TXT', 1) & 1: e.append('B.TXT protected too')
    report('1 PROTECT: usage, no file, a folder left; one file and /MAN/*.MAN read-only, counted', e)

    # 2
    e = []
    PR = 'is protected (PROTECT -U to change it).'
    s, t, P = go([c('RM /DOCS/A.TXT'), c('RM /MAN/*.MAN'), ('(Y/N) ', b'Y'), c('DELETE /DOCS/A.TXT'),
                  c('REN /DOCS/A.TXT Z.TXT'), c('MV /DOCS/A.TXT /'), c('MV /MAN/*.MAN /DOCS'),
                  c('COPY /X.TXT /DOCS/A.TXT'), c('ECHO hi > /DOCS/A.TXT'), c('ECHO hi >> /DOCS/A.TXT'),
                  c('TYPE /DOCS/A.TXT'), c('COPY /DOCS/A.TXT /DOCS/C.TXT'), c('RM /DOCS/B.TXT'), c('NANO /DOCS/A.TXT')])
    F = files(); A = attrs(V.image(cf, n))
    def say(cmd, want):
        if want not in P.get(cmd, ''): e.append('%s: %r' % (cmd, P.get(cmd, '')[-160:]))
    say('RM /DOCS/A.TXT', 'A.TXT ' + PR)
    rmw = P.get('RM /MAN/*.MAN', '')
    if rmw.count(PR) != 2 or 'Deleted.' in rmw: e.append('RM /MAN/*.MAN: %r' % rmw[-200:])
    say('DELETE /DOCS/A.TXT', 'A.TXT ' + PR)
    say('REN /DOCS/A.TXT Z.TXT', 'A.TXT ' + PR)
    say('MV /DOCS/A.TXT /', 'A.TXT ' + PR)
    if P.get('MV /MAN/*.MAN /DOCS', '').count('protected: left where it is') != 2: e.append('MV *.MAN: %r' % P.get('MV /MAN/*.MAN /DOCS'))
    say('COPY /X.TXT /DOCS/A.TXT', 'A.TXT ' + PR)
    say('ECHO hi > /DOCS/A.TXT', 'A folder, or protected.')
    say('ECHO hi >> /DOCS/A.TXT', 'A folder, or protected.')
    say('TYPE /DOCS/A.TXT', 'keep me')
    say('NANO /DOCS/A.TXT', 'That file is protected')
    if F.get('DOCS/A.TXT') != b'keep me\r\n': e.append('A.TXT changed: %r' % F.get('DOCS/A.TXT'))
    for p in ('MAN/M1.MAN', 'MAN/M2.MAN'):
        if p not in F: e.append('%s gone' % p)
    if any(k.startswith('TRASH') for k in F): e.append('something went to /TRASH: %r' % [k for k in F if k.startswith('TRASH')])
    if any(k in F for k in ('DOCS/Z.TXT', 'A.TXT', 'DOCS/M1.MAN')): e.append('renamed or moved')
    if F.get('DOCS/C.TXT') != b'keep me\r\n' or A.get('/DOCS/C.TXT', 1) & 1: e.append('the copy: %r %r' % (F.get('DOCS/C.TXT'), A.get('/DOCS/C.TXT')))
    if 'DOCS/B.TXT' in F: e.append('RM of an unprotected file did not work')
    if not A.get('/DOCS/A.TXT', 0) & 1: e.append('A.TXT lost its bit')
    report('2 protected: RM (one, and *.MAN - none, no "Deleted."), DELETE, REN, MV (one, *.MAN), COPY onto it, > >>, NANO '
           'refused and said, nothing changed; TYPE, COPY from it (not protected), RM of another file work', e)

    # 3
    e = []
    s, t, P = go([c('PROTECT -U /DOCS/A.TXT'), c('RM /DOCS/A.TXT')])
    F = files()
    if '1 file not protected now' not in P.get('PROTECT -U /DOCS/A.TXT', ''): e.append('%r' % P.get('PROTECT -U /DOCS/A.TXT'))
    if 'DOCS/A.TXT' in F: e.append('RM after -U did not delete it')
    rc, _ = P2.fsck_free(V.image(cf, n))
    if rc: e.append('fsck_msdos: %d' % rc)
    report('3 PROTECT -U: not protected, RM deletes it; fsck clean', e)

    # 4
    e = []
    old, _ = P2.mac(V.image(cf, n), lambda m: open(os.path.join(m, 'HELP.TXT'), 'r+b').write(b'OLD!'))
    P1.load_image(cf, old)
    s, t, P = go([c('PROTECT /HELP.TXT')])
    old = V.image(cf, n)
    keep = attrs(old).get('/HELP.TXT', 0)
    data = open(os.path.join(build.OUT, 'LTOS-ALL.PAK'), 'rb').read()
    quiet = lambda *a: None
    E.xsys.t0 = 0
    E.time = type('T', (), {'time': staticmethod(lambda: 0), 'sleep': staticmethod(lambda x: None)})
    P1.load_image(cf, old)
    u, st2, t2 = X.run(cf, b'\r', E.xsys(data, quiet), later=[('LTOS> ', b'SYSRX\r'), ('LTOS> ', b'MON\r')], cap=3_000_000_000)
    F = files(); A = attrs(V.image(cf, n))
    want = dict((n_[:8].decode().strip() + '.' + n_[8:].decode().strip(), d) for n_, d in build.samples()).get('HELP.TXT')
    if not keep & 1: e.append('HELP.TXT was not protected before')
    if u.result is not True or 'NOT saved' in t2: e.append('SYSRX: %r %r' % (u.result, t2[-200:]))
    if F.get('HELP.TXT') != want: e.append('HELP.TXT not replaced: %r' % (F.get('HELP.TXT') or b'')[:20])
    if not A.get('/HELP.TXT', 0) & 1: e.append('HELP.TXT not protected after: %r' % A.get('/HELP.TXT'))
    rc, _ = P2.fsck_free(V.image(cf, n))
    if rc: e.append('fsck_msdos: %d' % rc)
    report('4 SYSRX (the update) over a protected HELP.TXT: replaced, protected still; fsck clean', e)
    print('\nPROTECT: %s' % ('ALL PASS' if ok else 'FAIL'))
    return ok


if __name__ == '__main__':
    sys.exit(0 if main() else 1)
