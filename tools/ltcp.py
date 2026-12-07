#!/usr/bin/env python3
# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""tools/ltcp.py - ltcp: files copied between the Mac and the Mac's LTOS card (~/Elf2K-Mac/card.img), as cp does.
A name starting with : is on the LTOS card (as scp writes the other computer).

    ltcp notes.txt :/DOCS              into /DOCS on the card (as NOTES.TXT)
    ltcp notes.txt :/DOCS/NEW.TXT      under another name
    ltcp a.txt b.pln :/PLANS           several
    ltcp :/DOCS/EROFF.TXT .            off the card, into this Mac folder
    ltcp ':/PLANS/*.PLN' ~/Desktop     * and ? on the card side (quoted, so the Mac's shell leaves them alone)
    ltcp :/PLANS                       no Mac side: lists the card folder

A file already there is replaced, as cp does - but a PROTECTed file on the card is left alone. Names on the card are
LTOS's 8.3 (NOTES.TXT); a longer Mac name is refused, with a short name to use. Text needs no change: LTOS ends lines
as the Mac does. Close the Mac's LTOS (elf2k, lt, ltplan ...) first: it holds the card image open.
Files copied into /DOCS /PLANS /SRC /BASIC go to the Elf2K at the next elf2k-sync.
"""
import fnmatch, os, re, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import cardsync as CS
from macsync import mac_running

CARD = os.path.expanduser('~/Elf2K-Mac/card.img')
NAME83 = re.compile(r'^[A-Z0-9_$~!#%&\-{}()@\'`^]{1,8}(\.[A-Z0-9_$~!#%&\-{}()@\'`^]{1,3})?$')


def short_for(name):
    """A Mac name -> an 8.3 name LTOS can use (a suggestion)."""
    stem, ext = os.path.splitext(name)
    clean = lambda t: re.sub(r'[^A-Z0-9_\-]', '', t.upper())
    return clean(stem)[:8] + ('.' + clean(ext[1:])[:3] if clean(ext[1:]) else '')


def fail(msg):
    print('ltcp: ' + msg, file=sys.stderr); sys.exit(1)


def main(argv):
    card = CARD
    if argv[:1] == ['--card']: card, argv = argv[1], argv[2:]
    if not argv or argv[0] in ('-h', '--help'): print(__doc__.split('\n', 2)[2].rstrip()); return 0
    if mac_running(): fail("the Mac's LTOS is running (elf2k, lt, ltplan ...): close it first.")
    img = CS.Image(card, check=False)
    if CS.run(img.open(lambda s: None)) is None: fail('no card image at ' + card)
    files, dirs = CS.run(img.walk(lambda s: None))
    dirs_up = {d.upper(): d for d in dirs}; dirs_up['/'] = '/'
    files_up = {f.upper(): f for f in files}
    cardpath = lambda a: '/' + a[1:].strip('/') if a[1:].strip('/') else '/'

    def card_matches(a):
        p = cardpath(a).upper()
        if p in dirs_up: return [], dirs_up[p]
        hits = [files_up[f] for f in sorted(files_up) if fnmatch.fnmatchcase(f, p)]
        if not hits: fail('nothing on the card is called ' + cardpath(a))
        return hits, None

    if len(argv) == 1:                               # ltcp :/FOLDER - a listing
        if not argv[0].startswith(':'): fail('give a source and where it goes (ltcp --help)')
        hits, folder = card_matches(argv[0])
        if folder:
            pre = folder.rstrip('/').upper() + '/'
            hits = [files_up[f] for f in sorted(files_up) if f.startswith(pre) and '/' not in f[len(pre):]]
            for d in sorted(dirs):
                if d.upper().startswith(pre) and '/' not in d.upper()[len(pre):]: print('%-12s  <folder>' % d[len(pre):])
        for f in hits: print('%-12s %8d  %s' % (f.rsplit('/', 1)[1], files[f][0], files[f][1]))
        return 0

    *srcs, dst = argv
    if dst.startswith(':'):                          # ---- Mac -> card
        if any(s.startswith(':') for s in srcs): fail('copy from the card to the card with lt (lt copy ...)')
        d = cardpath(dst); into = dirs_up.get(d.upper())
        if into is None and len(srcs) > 1: fail('no folder %s on the card (make it with lt mkdir %s)' % (d, d))
        puts = []
        for s in srcs:
            if not os.path.isfile(s): fail('no Mac file ' + s)
            if into is not None: target, name = into.rstrip('/') + '/' + os.path.basename(s).upper(), os.path.basename(s)
            else:
                folder, name = d.rsplit('/', 1); folder = folder or '/'
                if folder.upper() not in dirs_up: fail('no folder %s on the card (make it with lt mkdir %s)' % (folder, folder))
                target = dirs_up[folder.upper()].rstrip('/') + '/' + name.upper()
            leaf = target.rsplit('/', 1)[1]
            if not NAME83.match(leaf):
                fail('%s is not an LTOS name (8 letters, a dot, 3). Give one, as: ltcp %s %s/%s'
                     % (name, "'%s'" % s if ' ' in s else s, target.rsplit('/', 1)[0] and ':' + target.rsplit('/', 1)[0] or ':', short_for(name) or 'NAME.TXT'))
            if target.upper() in dirs_up: fail(target + ' is a folder on the card')
            old = files_up.get(target.upper())
            if old:
                o, _ = img.entry(old.rsplit('/', 1)[0] or '/', old.rsplit('/', 1)[1])
                if img.img[o + 11] & 0x01: fail('%s is protected on the card (lt protect -u %s to change it)' % (old, old))
            puts.append((target, open(s, 'rb').read(), bool(old)))
        for target, data, _ in puts:
            try: img.write_file(target, data)
            except OSError as e: fail('%s: %s (nothing copied)' % (target, e))
        tmp = card + '.ltcp-tmp'
        with open(tmp, 'wb') as f: f.write(img.img)
        os.replace(tmp, card)
        for target, data, old in puts: print('-> %-28s %7d bytes%s' % (target, len(data), '  (replaced)' if old else ''))
        return 0

    # ---- card -> Mac
    if not all(s.startswith(':') for s in srcs): fail('one side must be the card (a name starting with :)')
    got = []
    for s in srcs:
        hits, folder = card_matches(s)
        if folder: fail('%s is a folder: copy its files with %s/*' % (folder, s.rstrip('/')))
        got += hits
    dst = os.path.expanduser(dst)
    if len(got) > 1 and not os.path.isdir(dst): fail('several files: give a Mac folder to put them in')
    for p in got:
        out = os.path.join(dst, p.rsplit('/', 1)[1]) if os.path.isdir(dst) else dst
        data = CS.run(img.get(p, lambda s: None))
        with open(out, 'wb') as f: f.write(data)
        print('<- %-28s %7d bytes  -> %s' % (p, len(data), out))
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
