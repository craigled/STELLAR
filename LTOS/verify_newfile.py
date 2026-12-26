# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""NANO and LTWRITER with a name that is not on the card (a name typed wrong), in the simulator: left with nothing saved,
no file is made (attach.asm, NN4); saved - even empty, with ^O - it is; an empty file that was there stays; in a folder too;
opened wrong again and again, the folder does not fill with deleted entries. fsck is clean.
With no settings file on the card and memory full of other programs' leftovers, neither editor offers a last file, and the
settings file it then writes names the file opened and nothing else (encfg.inc, CFGRD).

    python3 LTOS/verify_newfile.py [-v] [card image]    (a card with LTOS on it, not changed: a copy with this ATTACH.PRG)
"""
import os, sys, struct, tempfile
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE); sys.path.insert(0, os.path.join(HERE, '..', 'tools'))
import verify_phase0 as V
import verify_phase1 as P1
import verify_phase2 as P2
import verify_xfer as X
import verify_ide as I
import cardsync as CS
import build
Q, W = '\x18', '\x0f'                                               # ^X, ^O


def dead(img):
    """the root's deleted entries"""
    off = struct.unpack_from('<I', img, 0x1C6)[0] * 512
    bps, spc, res, nf, rn = struct.unpack_from('<HBHBH', img, off + 11); spf = struct.unpack_from('<H', img, off + 22)[0]
    r = off + (res + nf * spf) * bps
    return sum(img[r + 32 * i] == 0xE5 for i in range(rn))


def main():
    ok = True
    def report(label, e):
        nonlocal ok
        print('%s: %s' % (label, 'OK' if not e else 'FAIL')); [print('    ' + str(x)[:300]) for x in e]; ok &= not e
    given = [a for a in sys.argv[1:] if not a.startswith('-')]
    path = os.path.join(tempfile.mkdtemp(), 'c.img')
    if given:
        import ltinstall as LI
        open(path, 'wb').write(open(given[0], 'rb').read()); c = LI.ImageCard(path, 'copy')
        if '--as-is' not in sys.argv:
            at = [f for f in X.files(open(path, 'rb').read()) if f.upper().endswith('ATTACH.PRG')][0]
            c.put('/' + at.replace(os.sep, '/').upper(), build.prg('attach'), False); c.save()
    else:
        kimg, _ = build.kernel(); mem, _, _ = build.build(kimg)
        cf, _, _ = P1.installed_full(mem, 16384); open(path, 'wb').write(V.image(cf, 16384))
    im = CS.Image(path, check=False); CS.run(im.open(lambda *a: None)); CS.run(im.walk(lambda *a: None))
    CS.run(im.write(['/D'], [('/EMPTY.TXT', b''), ('/OLD.TXT', b'hello\n'), ('/D/IN.TXT', b'in\n')], lambda *a: None))
    img = open(path, 'rb').read()
    for ed in ('NANO', 'LTWRITER'):
        up = ('NANO 1.' if ed == 'NANO' else ' LTWRITER ')                # on the screen once the file is open
        def go(cmd, *keys): return [('LTOS> ', '%s %s\r' % (ed, cmd))] + [(up if k == 0 else w, s) for k, (w, s) in enumerate(keys)]
        st = go('WRONG.TXT', ('', Q)) + go('TYPED.TXT', ('', 'abc' + Q), ('?', 'N')) + go('D/WRONG.TXT', ('', Q))
        st += go('BLANK.TXT', ('', W), ('Wrote 0 bytes', Q)) + go('GOOD.TXT', ('', 'abc' + W), ('Wrote ', Q))
        st += go('D/GOOD.TXT', ('', 'xyz' + Q), ('?', 'Y')) + go('EMPTY.TXT', ('', Q)) + go('OLD.TXT', ('', Q)) + go('GOOD.TXT', ('', Q))
        t, stuck, out = I.steps(img, st + [('LTOS> ', 'FSCK\r'), ('LTOS> ', '')])
        if '-v' in sys.argv: print(t)
        now = {a.replace(os.sep, '/').upper(): d for a, d in X.files(bytes(out)).items()}
        e = ['stuck at %r: %r' % (stuck, t[-300:])] if stuck else []
        for n in ('WRONG.TXT', 'TYPED.TXT', 'D/WRONG.TXT'):
            if n in now: e.append('%s is on the card: %r' % (n, now[n]))
        for n, w in (('BLANK.TXT', b''), ('GOOD.TXT', b'abc'), ('D/GOOD.TXT', b'xyz'), ('EMPTY.TXT', b''), ('OLD.TXT', b'hello'), ('D/IN.TXT', b'in\n')):
            if n not in now or now[n].rstrip(b'\n') != w.rstrip(b'\n'): e.append('%s: %r, want %r' % (n, now.get(n), w))
        rc, _f = P2.fsck_free(bytes(out))
        if rc or 'No problems found' not in t: e.append('fsck: %d, %r' % (rc, t[-300:]))
        report('%s: a new name left with nothing saved (untouched, typed + N, in a folder): no file; saved, empty or not: '
               'there; an empty and an old file: as they were' % ed, e)
        n = []
        for k in (1, 4):
            t, stuck, out = I.steps(img, go('WRONG.TXT', ('', Q)) * k + [('LTOS> ', '')]); n.append(dead(bytes(out)))
            if stuck or any(f.upper().endswith('WRONG.TXT') for f in X.files(bytes(out))): n.append('stuck %r or there' % stuck)
        report('%s: opened wrong four times: no more deleted entries than after one (%s)' % (ed, n), [] if len(n) == 2 and n[0] == n[1] else [n])
    cfg = lambda im: {a.replace(os.sep, '/').upper(): d for a, d in X.files(im).items() if a.upper().endswith(('NANO.CFG', 'LTWRITER.CFG'))}
    for ed, up in (('NANO', 'NANO 1.'), ('LTWRITER', ' LTWRITER ')):
        fill = [('LTOS> ', x + '\r') for x in ('MKDIR CFG', 'HELP MV', 'SORT HELP.HLP > NUL', 'AWK 1 HELP4.HLP > NUL', 'MAN NOPE')]
        t, stuck, out = I.steps(img, fill + [('LTOS> ', ed + '\r'), ('File name', ''), (': ', '\r'), ('LTOS> ', '')])
        e = ['stuck at %r: %r' % (stuck, t[-300:])] if stuck else []
        if cfg(img): e.append('a settings file is on the test card: %r' % cfg(img))
        if '(Enter:' in t: e.append('a last file offered: %r' % t[-200:])
        t, stuck, out = I.steps(img, fill + [('LTOS> ', ed + ' OLD.TXT\r'), (up, Q), ('LTOS> ', '')])
        if stuck: e.append('stuck at %r: %r' % (stuck, t[-300:]))
        c = list(cfg(bytes(out)).values())
        if len(c) != 1 or [l for l in c[0].split(b'\n') if l.split(b'=')[0] + b'=' in (b'LAST=', b'RECENT=')] != [b'LAST=/OLD.TXT']: e.append('settings written: %r' % c)
        report('%s with no settings file, after other programs: no last file offered; the settings written name OLD.TXT alone' % ed, e)
    print('NEWFILE: %s' % ('ALL PASS' if ok else 'FAILURES')); return ok


if __name__ == '__main__': sys.exit(0 if main() else 1)
