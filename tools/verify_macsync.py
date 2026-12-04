# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""macsync.py against the simulated Elf2K (the real ROM and LTOS, 19200 baud) and a Mac card image:
  1 the first sync: the Mac's own file to the Elf2K, the Elf2K's own to the Mac, the same file on both only noted,
    one different on both asked (the Elf2K's kept, the Mac's saved aside); programs and LTOS's own files left alone
  2 again: nothing to do
  3 both changed: an edit on each side copied across, a new file in a new folder (Mac) sent, a file deleted on the
    Mac deleted on the Elf2K (to /TRASH), one deleted on the Elf2K put back (answered no); a conflict skipped stays
  4 again: only the skipped conflict; both cards' documents the same, fsck clean on both, LTOS FSCK clean
  5 fresh: the Mac's documents made the Elf2K's
  6 LTOS left in a folder by a CD: CD / first, then the sync
  7 a Mac file re-dated with the same bytes (as an LTOS update of the Mac's card does): not copied; an edit is

    python3 tools/verify_macsync.py [-v]
"""
import os, shutil, sys, tempfile
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, '..', 'LTOS'))
sys.path.insert(0, HERE)
import verify_phase0 as V
import verify_phase1 as P1
import verify_phase2 as P2
import verify_xfer as VX
import verify_cardfiles as VC
import build, cardsync as CS, macsync as MS

NB = 16384


def main():
    v = '-v' in sys.argv
    ok = True
    def report(label, e):
        nonlocal ok
        print('%s: %s' % (label, 'OK' if not e else 'FAIL')); [print('    ' + x) for x in e[:15]]; ok &= not e
    say = print if v else (lambda *a: None)
    kimg, _ = build.kernel(); mem, _, _ = build.build(kimg)
    cf, _, _ = P1.installed_full(mem, NB)
    def put(files, gone=()):
        def act(m):
            for p, d in files.items():
                q = os.path.join(m, *p.strip('/').split('/')); os.makedirs(os.path.dirname(q), exist_ok=True); open(q, 'wb').write(d)
            for p in gone: os.remove(os.path.join(m, *p.strip('/').split('/')))
            for dd, ds, fs in os.walk(m):
                for f in fs:
                    if f.startswith('._'): os.remove(os.path.join(dd, f))
        img, _ = P2.mac(V.image(cf, NB), act); P1.load_image(cf, img)
    work = tempfile.mkdtemp(); MS.MAC = work
    ide = os.path.join(work, 'card.img')
    common = {'/DOCS/SAME.TXT': b'on both\r\n', '/TODO.TXT': b'the first list\r\n', '/PLANS/X.PLN': b'X plan\r\n'}
    put(common); open(ide, 'wb').write(V.image(cf, NB))          # the Mac's card: a copy of the Elf2K's
    put({'/TODO.TXT': b'the Elf2K\'s list, longer\r\n', '/DOCS/ELF.TXT': b'only on the Elf2K\r\n',
         '/BIN/MINE.PRG': b'a program'})
    def img_put(files, gone=()):
        im = CS.Image(ide, check=False); CS.run(im.open(say))
        for p in gone: MS.img_delete(im, p)
        mk = sorted({'/'.join(p.split('/')[:k]) for p in files for k in range(2, p.count('/') + 1)}, key=lambda x: x.count('/'))
        CS.run(im.write(mk, list(files.items()), say))
    img_put({'/TODO.TXT': b'the Mac\'s list\r\n', '/DOCS/MAC.TXT': b'only on the Mac\r\n', '/README.TXT': b'changed'})

    state = {}; answers = []
    def sync(mode='sync', said=()):
        answers[:] = list(said); asked = []
        def ask(q, choices, default):
            asked.append(q); return answers.pop(0) if answers else default
        gen = MS.session(CS.Serial(cr=False), CS.Image(ide, check=False), state, say, mode, ask)
        u, st, t = VC.session(cf, gen)
        if v: print(t[-300:])
        return u.result, asked, u.lost
    def docs(raw):
        return {'/' + k.replace(os.sep, '/').upper(): d for k, d in VX.files(bytes(raw)).items() if MS.is_doc('/' + k.replace(os.sep, '/').upper())}
    def both():
        return docs(V.image(cf, NB)), docs(open(ide, 'rb').read())

    # 1
    e = []
    out, asked, lost = sync('sync', ['y', 'e'])
    E, I = both()
    if out is None: e.append('no result')
    else:
        if [p for p in out['same'] if p in common] != ['/DOCS/SAME.TXT', '/PLANS/X.PLN']: e.append('same %r' % out['same'])
        if out['to_elf'] != ['/DOCS/MAC.TXT'] or out['to_img'] != ['/DOCS/ELF.TXT', '/TODO.TXT']: e.append('copied %r %r' % (out['to_elf'], out['to_img']))
        if len(asked) != 2 or 'BOTH' not in asked[1].upper() and 'both' not in asked[1]: e.append('asked %r' % asked)
        if E != I: e.append('the documents differ: %r' % sorted(set(E.items()) ^ set(I.items())))
        if I.get('/TODO.TXT') != b'the Elf2K\'s list, longer\r\n': e.append('TODO on the Mac %r' % I.get('/TODO.TXT'))
        aside = [os.path.join(d, f) for d, ds, fs in os.walk(os.path.join(work, 'set-aside')) for f in fs]
        if len(aside) != 1 or open(aside[0], 'rb').read() != b'the Mac\'s list\r\n': e.append('set aside %r' % aside)
        files = {'/' + k.replace(os.sep, '/').upper() for k in VX.files(open(ide, 'rb').read())}
        if '/BIN/MINE.PRG' in files: e.append('a program was copied')
        if VX.files(bytes(V.image(cf, NB))).get('README.TXT') == b'changed': e.append('README.TXT was copied')
    if lost: e.append('%d characters lost' % lost)
    report('1 first sync: each side\'s own file across, the same file noted, a conflict asked (the Elf2K\'s kept, the '
           'Mac\'s set aside), programs and LTOS\'s files left', e)

    # 2
    e = []; out, asked, _ = sync('sync')
    if out is None or out['plan'] or asked: e.append('it did: %r, asked %r' % (out, asked))
    report('2 again: nothing to do, nothing asked', e)

    # 3
    e = []
    put({'/DOCS/SAME.TXT': b'edited on the Elf2K\r\n', '/PLANS/X.PLN': b'X plan, the Elf2K\'s\r\n'}, gone=('/DOCS/ELF.TXT',))
    img_put({'/TODO.TXT': b'edited on the Mac, a longer list\r\n', '/DOCS/NEW/B.TXT': b'new folder\r\n',
             '/PLANS/X.PLN': b'X plan, the Mac\'s own\r\n'}, gone=('/DOCS/MAC.TXT',))
    # asked in path order: /DOCS/ELF.TXT deleted on the Elf2K (n: put back), /DOCS/MAC.TXT deleted on the Mac (y),
    # /PLANS/X.PLN on both (s)
    out, asked, _ = sync('sync', ['y', 'n', 'y', 's'])
    E, I = both()
    if out is None: e.append('no result')
    else:
        if sorted(out['to_elf']) != ['/DOCS/ELF.TXT', '/DOCS/NEW/B.TXT', '/TODO.TXT']: e.append('to the Elf2K %r' % out['to_elf'])
        if out['to_img'] != ['/DOCS/SAME.TXT']: e.append('to the Mac %r' % out['to_img'])
        if out['deleted'] != ['/DOCS/MAC.TXT (Elf2K)'] or out['left'] != ['/PLANS/X.PLN']: e.append('%r %r' % (out['deleted'], out['left']))
        if len(asked) != 4: e.append('asked %r' % asked)
        if E.get('/PLANS/X.PLN') == I.get('/PLANS/X.PLN'): e.append('the skipped conflict was copied')
        E.pop('/PLANS/X.PLN', None); I.pop('/PLANS/X.PLN', None)
        if E != I: e.append('the documents differ: %r' % sorted(p for p in set(E) | set(I) if E.get(p) != I.get(p)))
        if '/DOCS/MAC.TXT' in E: e.append('/DOCS/MAC.TXT still on the Elf2K')
        trash = {k.upper() for k in VX.files(bytes(V.image(cf, NB)))}
        if not any(k.startswith('TRASH') and k.endswith('MAC.TXT') for k in trash): e.append('not in /TRASH')
    report('3 both changed: edits across both ways, a new folder sent, a Mac deletion done on the Elf2K (/TRASH), an '
           'Elf2K deletion put back, a skipped conflict left', e)

    # 4
    e = []; out, asked, _ = sync('status')
    if out is None or [p for p, a in out['plan']] != ['/PLANS/X.PLN']: e.append('plan %r' % (out and out['plan']))
    for raw in (bytes(V.image(cf, NB)), open(ide, 'rb').read()):
        rc, _ = P2.fsck_free(raw)
        if rc: e.append('fsck_msdos: %d' % rc)
    P1.load_image(cf, open(ide, 'rb').read())
    def look():
        yield from CS.CF.start(False)
        return (yield from CS.CF.cmd('FSCK', 120.0))
    u, st, t = VC.session(cf, look())
    if 'No problems found' not in (u.result or ''): e.append('LTOS FSCK on the Mac\'s card: %r' % (u.result or '')[-200:])
    report('4 status after: only the skipped conflict; fsck_msdos clean on both cards, LTOS FSCK clean on the Mac\'s', e)
    # 5
    e = []
    img_put({'/DOCS/ONLYMAC.TXT': b'only on the Mac\r\n', '/TODO.TXT': b'the Mac\'s, different\r\n'})
    out, asked, _ = sync('fresh', ['y'])
    E, I = both()
    if out is None: e.append('no result')
    else:
        if E != I: e.append('the documents differ: %r' % sorted(p for p in set(E) | set(I) if E.get(p) != I.get(p)))
        if len(asked) != 1: e.append('asked %r' % asked)
        kept = {f for d, ds, fs in os.walk(os.path.join(work, 'set-aside')) for f in fs}
        if not {'ONLYMAC.TXT', 'TODO.TXT'} <= kept: e.append('set aside %r' % kept)
        out, asked, _ = sync('status')
        if out['plan']: e.append('after: %r' % out['plan'])
    rc, _ = P2.fsck_free(open(ide, 'rb').read())
    if rc: e.append('fsck_msdos: %d' % rc)
    report('5 fresh: the Mac\'s documents made the Elf2K\'s (one asked), the Mac-only file and the replaced ones set '
           'aside, nothing to do after; fsck clean', e)
    # 6
    e = []
    img_put({'/DOCS/LEFT.TXT': b'sent while LTOS sat in /DOCS\r\n'})
    def in_folder():                                   # LTOS left in a folder (its prompt "LTOS /DOCS> ") by a CD
        yield from CS.CF.start(False)
        yield from CS.CF.typed('CD /DOCS'); yield from CS.CF.until([b'/DOCS> '], 10.0)
        return (yield from MS.session(CS.Serial(cr=True), CS.Image(ide, check=False), state, say, 'sync', lambda q, c, d: d))
    u, st, t = VC.session(cf, in_folder())
    if v: print(t[-300:])
    if u.result is None or u.result['to_elf'] != ['/DOCS/LEFT.TXT']: e.append('result %r: %r' % (u.result, t[-200:]))
    elif docs(V.image(cf, NB)).get('/DOCS/LEFT.TXT') != b'sent while LTOS sat in /DOCS\r\n': e.append('not on the Elf2K')
    report('6 LTOS left in /DOCS (prompt "LTOS /DOCS> "): CD / typed first, the sync done', e)
    # 7
    e = []
    import time as _t; _t.sleep(61)                    # (a minute on: the FAT's date is to the minute... and 2 s)
    img_put({'/DOCS/LEFT.TXT': b'sent while LTOS sat in /DOCS\r\n'})       # the same bytes, a new date
    out, asked, _ = sync('status')
    if out is None or out['plan']: e.append('re-dated, same bytes: plan %r' % (out and out['plan']))
    img_put({'/DOCS/LEFT.TXT': b'edited on the Mac\r\n'})
    out, asked, _ = sync('status')
    if out is None or out['plan'] != [('/DOCS/LEFT.TXT', 'to_elf')]: e.append('a real edit: plan %r' % (out and out['plan']))
    report('7 a Mac file written again with the same bytes (new date) not copied; a real edit still is', e)
    shutil.rmtree(work, ignore_errors=True)
    print('\nMACSYNC: %s' % ('ALL PASS' if ok else 'FAIL'))
    return ok


if __name__ == '__main__':
    sys.exit(0 if main() else 1)
