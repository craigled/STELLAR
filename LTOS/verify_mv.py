# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""MV onto a name that is taken, in the simulator: a file over a file is asked about (Y replaces it, N leaves both),
the question on the screen even with > NUL; the file itself, a folder's name, a folder over a file, a protected file
on either side and a missing file are refused with nothing lost; wildcards leave a taken name alone, unasked. Every
file on the card after it is the one expected, byte for byte, and fsck is clean (the replaced files' clusters free).

    python3 LTOS/verify_mv.py [-v] [card image]    (a card with LTOS on it, not changed: a copy with this MV.PRG is
                                                  used, in place of a new install)
"""
import os, sys, tempfile
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE); sys.path.insert(0, os.path.join(HERE, '..', 'tools'))
import verify_phase0 as V
import verify_phase1 as P1
import verify_phase2 as P2
import verify_xfer as X
import verify_ide as I
import cardsync as CS
import build


def main():
    ok = True
    def report(label, e):
        nonlocal ok
        print('%s: %s' % (label, 'OK' if not e else 'FAIL')); [print('    ' + str(x)[:600]) for x in e]; ok &= not e
    path = os.path.join(tempfile.mkdtemp(), 'c.img'); given = [a for a in sys.argv[1:] if a != '-v']
    if given:
        import ltinstall as LI
        open(path, 'wb').write(open(given[0], 'rb').read()); c = LI.ImageCard(path, 'copy')
        for p in [k for k in ('/' + x.replace(os.sep, '/').upper() for x in X.files(open(path, 'rb').read())) if k.endswith('/MV.PRG')]: c.put(p, build.prg('mv'), True)
        c.save()
    else:
        kimg, _ = build.kernel(); mem, _, _ = build.build(kimg)
        cf, _, _ = P1.installed_full(mem, 16384); open(path, 'wb').write(V.image(cf, 16384))
    big = bytes((i * 7 + i // 256) & 255 for i in range(40000))
    f = {'/A1.TXT': b'a1\n', '/B1.TXT': big, '/A2.TXT': b'a2\n', '/B2.TXT': b'b2\n', '/A3.TXT': b'a3 new\n' * 900, '/D/A3.TXT': b'a3 old\n',
         '/A4.TXT': b'a4\n', '/A5.TXT': b'a5\n', '/B5.TXT': b'b5\n', '/A6.TXT': b'a6\n', '/B6.TXT': b'b6\n', '/B7.TXT': b'b7\n',
         '/A8': b'a8\n', '/D/A8/IN.TXT': b'in\n', '/FO/IN.TXT': b'fo\n', '/D/FO': b'a file FO\n',
         '/W1.DAT': b'w1\n', '/W2.DAT': b'w2\n', '/D/W1.DAT': b'w1 old\n', '/A9.TXT': b'a9\n', '/D/B9.TXT': b'b9\n'}
    im = CS.Image(path, check=False); CS.run(im.open(lambda *a: None)); CS.run(im.walk(lambda *a: None))
    CS.run(im.write(['/D', '/D/A8', '/FO'], list(f.items()), lambda *a: None))
    img = open(path, 'rb').read(); f0 = {k.replace(os.sep, '/').upper(): d for k, d in X.files(img).items()}
    q = 'replace it? (Y/N) '
    cmds = [('MV A1.TXT B1.TXT', 'Y'), ('MV A2.TXT B2.TXT', 'N'), ('MV A3.TXT D', 'y'), ('MV A4.TXT A4.TXT', ''), ('MV A4.TXT .', ''),
            ('PROTECT B5.TXT', ''), ('MV A5.TXT B5.TXT', ''), ('PROTECT A6.TXT', ''), ('MV A6.TXT B6.TXT', ''), ('MV NOPE.TXT B7.TXT', ''),
            ('MV A8 D', ''), ('MV FO D', ''), ('MV *.DAT D', ''), ('MV A9.TXT D/B9.TXT > NUL', 'Y'), ('FSCK', '')]
    steps = []
    for c, k in cmds:
        steps.append(('LTOS> ', c + '\r'))
        if k: steps.append((q, k))
    t, stuck, _ = r = I.steps(img, steps + [('LTOS> ', '')], keep=True)
    t = t.replace('\r', '')
    if '-v' in sys.argv: print(t)
    out = {}
    for c, _k in cmds:
        i = t.find('> ' + c + '\n'); out[c] = t[i + len(c) + 3:t.find('LTOS> ', i + 3)] if i >= 0 else None
    img2 = r[2]; img2 = img2 if isinstance(img2, (bytes, bytearray)) else open(img2, 'rb').read()
    f1 = {k.replace(os.sep, '/').upper(): d for k, d in X.files(bytes(img2)).items()}
    e = [] if not stuck else ['stuck at %r: %r' % (stuck, t[-300:])]
    for c, k in cmds:
        o = out[c] or ''
        if (q in o) != bool(k): e.append('%s: %s: %r' % (c, 'not asked' if k else 'asked', o))
    want_words = {'MV A1.TXT B1.TXT': 'B1.TXT is already on the card', 'MV A3.TXT D': 'A3.TXT is already on the card', 'MV A4.TXT A4.TXT': 'There is already a A4.TXT',
                  'MV A4.TXT .': 'There is already a A4.TXT', 'MV A5.TXT B5.TXT': 'B5.TXT is protected', 'MV A6.TXT B6.TXT': 'A6.TXT is protected',
                  'MV NOPE.TXT B7.TXT': 'There is no file NOPE.TXT', 'MV A8 D': 'There is already a A8', 'MV FO D': 'There is already a FO',
                  'MV *.DAT D': 'the folder has one already: left where it is'}
    for c, w in want_words.items():
        if w not in (out[c] or ''): e.append('%s: %r, want %r' % (c, out[c], w))
    report('asked for a file over a file only (Y, y, N; with > NUL too); the rest refused, each saying why', e)
    e = []; want = dict(f0)
    want['B1.TXT'] = want.pop('A1.TXT'); want['D/A3.TXT'] = want.pop('A3.TXT'); want['D/B9.TXT'] = want.pop('A9.TXT'); want['D/W2.DAT'] = want.pop('W2.DAT')
    for k in sorted(set(want) | set(f1)):
        if want.get(k) != f1.get(k): e.append('%s: %r, want %r' % (k, (f1.get(k) or b'-')[:20], (want.get(k) or b'-')[:20]))
    report('every file on the card (%d) is the one expected, byte for byte: nothing lost where it was refused or N' % len(want), e)
    rc, _f = P2.fsck_free(bytes(img2))
    report('fsck clean on the Mac and in LTOS: the replaced files\' clusters are free', ([] if rc == 0 else ['fsck_msdos %d' % rc]) + ([] if 'No problems found.' in (out['FSCK'] or '') else [out['FSCK']]))
    print('MV: %s' % ('ALL PASS' if ok else 'FAILURES')); return ok


if __name__ == '__main__':
    sys.exit(0 if main() else 1)
