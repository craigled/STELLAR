# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""VERSE in the simulator, on the real Bible (BIBLE/KJV.TXT and KJV.IDX, from BIBLE/make_kjv.py): what it shows is
worked out here from KJV.TXT the same way (a verse as the file has it, or a range with a heading for each chapter;
wrapped at the words, 76 wide, later lines of a range's verse 4 in; a pause each 22 lines) and must match it
exactly. Book names in their forms, ranges, one-chapter books, a range past a chapter's end, every message, VERSE -l,
VERSE > a file. Then the text moved about on the card (one cluster elsewhere: the guess is wrong there and VERSE
follows the chain), and a card with no Bible.

    python3 LTOS/verify_verse.py [-v]
"""
import os, re, struct, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, '..', 'tools'))
import verify_phase0 as V
import verify_phase1 as P1
import verify_phase2 as P2
import build
BIBLE = os.path.join(HERE, '..', 'BIBLE')
TXT = open(os.path.join(BIBLE, 'KJV.TXT'), 'rb').read()
IDX = open(os.path.join(BIBLE, 'KJV.IDX'), 'rb').read()
WIDTH, IND, PAGE = 76, 4, 22
MORE = '-- more: a key goes on, Q stops --'
RUB = 35                                            # the spaces that rub it out

# ---- the Bible as Python sees it
VERSES = []                                         # (book, chapter, verse, the line)
for line in TXT.decode('ascii').split('\r\n'):
    if not line: continue
    m = re.match(r'(.+?) (\d+):(\d+) ', line)
    VERSES.append((m.group(1), int(m.group(2)), int(m.group(3)), line))
BOOKS = []                                          # in order: (name, chapters)
for b, c, v, l in VERSES:
    if not BOOKS or BOOKS[-1][0] != b: BOOKS.append([b, 0])
    BOOKS[-1][1] = max(BOOKS[-1][1], c)


def wrap(text, ind):
    rows, width = [], WIDTH
    while True:
        if len(text) <= width: rows.append(text); break
        if text[width] == ' ': cut = width
        else:
            j = text.rfind(' ', 0, width)
            cut = j if j > 0 else width
        rows.append(text[:cut]); text = text[cut:].lstrip(' '); width = WIDTH - ind
    return [rows[0]] + [' ' * ind + r for r in rows[1:]]


def show(book, c1, v1, c2, v2, one):
    """The lines VERSE shows for book c1:v1 to c2:v2 (one: a single verse asked as c:v)."""
    sel = [x for x in VERSES if x[0] == book and (c1, v1) <= (x[1], x[2]) <= (c2, v2)]
    if one: return wrap(sel[0][3], 0)
    out = []
    for k, (b, c, v, l) in enumerate(sel):
        if k == 0 or v == 1:
            if k: out.append('')
            out.append('%s %d' % (b, c))
        out += wrap(l.split(':', 1)[1], IND)
    return out


def listing():
    cells = ['%s %d' % (n, c) for n, c in BOOKS]
    rows = []
    for i in range(0, len(cells), 4):
        r = cells[i:i + 4]
        rows.append(''.join(x.ljust(19) for x in r[:3]) + (r[3] if len(r) == 4 else ''))
    return rows


def last(b, c): return max(x[2] for x in VERSES if x[0] == b and x[1] == c)


# (the command, the lines it should show, or a function of the output that returns the errors)
CASES = [
    ('VERSE JOHN 3:16', show('John', 3, 16, 3, 16, True)),
    ('VERSE jn 3:16-18', show('John', 3, 16, 3, 18, False)),
    ('VERSE PS 23', show('Psalms', 23, 1, 23, 6, False)),
    ('VERSE 1 COR 13:4-8', show('1 Corinthians', 13, 4, 13, 8, False)),
    ('VERSE ROM 8:28-9:5', show('Romans', 8, 28, 9, 5, False)),
    ('VERSE GEN 1-2', show('Genesis', 1, 1, 2, last('Genesis', 2), False)),
    ('VERSE JUDE 3', show('Jude', 1, 3, 1, 3, True)),
    ('VERSE JUDE', show('Jude', 1, 1, 1, 25, False)),
    ('VERSE 3JN 1:4', show('3 John', 1, 4, 1, 4, True)),
    ('VERSE PHILE 4', show('Philemon', 1, 4, 1, 4, True)),
    ('VERSE SONG OF SOLOMON 2:1', show('Song of Solomon', 2, 1, 2, 1, True)),
    ('VERSE EST 8:9', show('Esther', 8, 9, 8, 9, True)),
    ('VERSE GEN 1:1', show('Genesis', 1, 1, 1, 1, True)),
    ('VERSE PS 119:176', show('Psalms', 119, 176, 119, 176, True)),
    ('VERSE REV 22:21', show('Revelation', 22, 21, 22, 21, True)),
    ('VERSE JOHN 3:35-99', show('John', 3, 35, 3, 36, False)),
    ('VERSE OBAD 21', show('Obadiah', 1, 21, 1, 21, True)),
    ('VERSE JO 1', ['JO could be Joshua, Job, Joel, Jonah, John']),
    ('VERSE XYZ 1', ['No book called XYZ - VERSE -l lists them.']),
    ('VERSE GEN 51', ['Genesis has 50 chapters.']),
    ('VERSE JOHN 3:99', ['John 3 has 36 verses.']),
    ('VERSE JUDE 2:1', ['Jude has 1 chapter.']),
    ('VERSE JOHN 0', ['Not a verse: give a chapter, a chapter:verse or a range, as JOHN 3:16 or ROM 8:28-39.']),
    ('VERSE JOHN 3:16x', ['Not a verse: give a chapter, a chapter:verse or a range, as JOHN 3:16 or ROM 8:28-39.']),
    ('VERSE JOHN 4:2-1', ['Not a verse: give a chapter, a chapter:verse or a range, as JOHN 3:16 or ROM 8:28-39.']),
    ('VERSE JOHN 300', ['Not a verse: give a chapter, a chapter:verse or a range, as JOHN 3:16 or ROM 8:28-39.']),
    ('VERSE JOHN', ['John: 21 chapters (VERSE book 3 shows chapter 3)']),
    ('VERSE', ['VERSE book chapter[:verse[-verse]] - the Bible (KJV), from /BIBLE/KJV.TXT',
               '  VERSE JOHN 3:16     VERSE PS 23     VERSE 1 COR 13:4-8     VERSE ROM 8:28-9:5',
               '  VERSE -l            the books, with their chapters',
               '  VERSE -b IRISH ...  another Bible: /BIBLE/IRISH.IDX and its text']),
    ('VERSE -l', listing()),
]


def session(cf, cmds):
    """Each command typed at the prompt, a key at each pause -> {command: its output lines} (pauses taken out)."""
    later = []
    for c, want in cmds:
        later.append(('LTOS> ', c.encode() + b'\r'))
        later += [(MORE, b' ')] * (len(want) // PAGE)
    later.append(('LTOS> ', b'MON\r'))
    b = V.Elf2K(cf, keys=b'', later=later)
    st = b.boot_rom(6_000_000_000)
    t = b.text().replace('\r', '')
    t = re.sub(re.escape(MORE) + '. {%d}' % RUB, '', t)          # (the key echoes, then all is rubbed out)
    got = {}
    for part in re.split(r'(?m)^LTOS> ', t)[1:]:
        c, _, body = part.partition('\n')
        got.setdefault(c, body.split('\n')[:-1])
    return st, got


def fat_of(img):
    ps = struct.unpack_from('<I', img, 0x1C6)[0] * 512
    b = img[ps:ps + 512]
    bps, spc, res, nf, nroot = struct.unpack_from('<H', b, 11)[0], b[13], struct.unpack_from('<H', b, 14)[0], b[16], struct.unpack_from('<H', b, 17)[0]
    fsz = struct.unpack_from('<H', b, 22)[0]
    fat = ps + res * bps; root = fat + nf * fsz * bps; data = root + nroot * 32
    return dict(bps=bps, spc=spc, nf=nf, fsz=fsz, fat=fat, root=root, nroot=nroot, data=data)


def find(img, f, path):
    """-> (first cluster, size, where its entry is) of a file by path."""
    get = lambda c: struct.unpack_from('<H', img, f['fat'] + 2 * c)[0]
    clus = lambda c: f['data'] + (c - 2) * f['spc'] * f['bps']
    slots = list(range(f['root'], f['root'] + f['nroot'] * 32, 32))
    parts = path.strip('/').split('/')
    for k, p in enumerate(parts):
        n, x = (p.upper().split('.') + [''])[:2]
        want = (n.ljust(8) + x.ljust(3)).encode()
        hit = [o for o in slots if img[o:o + 11] == want and img[o] not in (0, 0xE5)]
        if not hit: return None
        o = hit[0]; c = struct.unpack_from('<H', img, o + 26)[0]
        if k == len(parts) - 1: return c, struct.unpack_from('<I', img, o + 28)[0], o
        slots, cc = [], c
        while 2 <= cc < 0xFFF8:
            slots += list(range(clus(cc), clus(cc) + f['spc'] * f['bps'], 32)); cc = get(cc)


def read_file(img, path):
    f = fat_of(img); r = find(img, f, path)
    if r is None: return None
    c, size, _ = r; out = b''
    while 2 <= c < 0xFFF8:
        o = f['data'] + (c - 2) * f['spc'] * f['bps']; out += img[o:o + f['spc'] * f['bps']]
        c = struct.unpack_from('<H', img, f['fat'] + 2 * c)[0]
    return out[:size]


def move_cluster(img, path, offset):
    """The cluster of the file holding byte offset: its data copied to a free cluster, the chain sent through
    that one, and the old one cleared and freed - the file is no longer in one piece there."""
    img = bytearray(img); f = fat_of(img)
    first, size, _ = find(img, f, path)
    get = lambda c: struct.unpack_from('<H', img, f['fat'] + 2 * c)[0]
    def put(c, v):
        for k in range(f['nf']): struct.pack_into('<H', img, f['fat'] + k * f['fsz'] * f['bps'] + 2 * c, v)
    csz = f['spc'] * f['bps']
    chain = [first]
    while get(chain[-1]) < 0xFFF8: chain.append(get(chain[-1]))
    k = offset // csz; old = chain[k]
    new = next(c for c in range(chain[-1] + 100, f['fsz'] * f['bps'] // 2) if get(c) == 0)
    so, sn = f['data'] + (old - 2) * csz, f['data'] + (new - 2) * csz
    img[sn:sn + csz] = img[so:so + csz]; img[so:so + csz] = bytes(csz)
    put(new, get(old)); put(old, 0)
    if k: put(chain[k - 1], new)
    return bytes(img), old, new


def main():
    ok = True
    def report(label, e):
        nonlocal ok
        print('%s: %s' % (label, 'OK' if not e else 'FAIL')); [print('    ' + x) for x in e[:12]]; ok &= not e
    kimg, _ = build.kernel()
    mem, _, _ = build.build(kimg)
    n = 16384
    cf, e2k, st = P1.installed_full(mem, n)
    base = V.image(cf, n)
    def with_bible(files):
        def put(m):
            d = os.path.join(m, 'BIBLE'); os.makedirs(d, exist_ok=True)
            for k, v in files.items(): open(os.path.join(d, k), 'wb').write(v)
            os.makedirs(os.path.join(m, 'BIN'), exist_ok=True)      # (VERSE is not in LTOS's own files: build.bible_files)
            open(os.path.join(m, 'BIN', 'VERSE.PRG'), 'wb').write(build.prg('verse'))
        return P2.mac(base, put)[0]
    img = with_bible({'KJV.TXT': TXT, 'KJV.IDX': IDX})
    no_bible = with_bible({})                       # (VERSE.PRG alone, /BIBLE empty)

    def check(got, cases, e):
        for c, want in cases:
            o = got.get(c)
            if o is None: e.append('%s: nothing' % c); continue
            if o != want:
                i = next((k for k in range(max(len(o), len(want))) if k >= len(o) or k >= len(want) or o[k] != want[k]), 0)
                e.append('%s: line %d is %r, should be %r' % (c, i + 1, o[i] if i < len(o) else None, want[i] if i < len(want) else None))
            if '-v' in sys.argv: print('\n'.join(['LTOS> ' + c] + o))

    # 1. the cases, one session
    P1.load_image(cf, img)
    st, got = session(cf, CASES)
    e = [] if st == 'stop' else ['the session: %s' % st]
    check(got, CASES, e)
    report('VERSE: %d commands - verses, ranges, chapters, one-chapter books, book names in their forms, every message, '
           'VERSE -l; each line as worked out here from KJV.TXT' % len(CASES), e)

    # 2. > a file: the same lines (LF ends them, as every redirected file), no pauses
    P1.load_image(cf, img)
    want = show('Psalms', 119, 1, 119, 176, False)
    st, got = session(cf, [('VERSE PS 119 > P119.TXT', []), ('VERSE JOHN 3:16 > J.TXT', [])])
    out = V.image(cf, n)
    e = [] if st == 'stop' else ['the session: %s' % st]
    f1, f2 = read_file(out, '/P119.TXT'), read_file(out, '/J.TXT')
    if f1 is None or f1.decode('latin1').split('\n')[:-1] != want: e.append('P119.TXT: %r' % (f1[:200] if f1 else None))
    if f2 is None or f2.decode('latin1').split('\n')[:-1] != show('John', 3, 16, 3, 16, True): e.append('J.TXT: %r' % f2)
    if any(got.get(c) for c in got if c.startswith('VERSE')): e.append('something on the screen: %r' % got)
    report('VERSE PS 119 > a file: all %d lines of Psalm 119 in it, no pause; and one verse' % len(want), e)

    # 3. the text not in one piece: John 3:16's cluster moved elsewhere (VERSE's guess finds nothing there; it
    #    follows the chain), and a range read on across it
    at = TXT.index(b'John 3:16 ')
    moved, old, new = move_cluster(img, '/BIBLE/KJV.TXT', at)
    P1.load_image(cf, moved)
    cases = [('VERSE JOHN 3:16', show('John', 3, 16, 3, 16, True)), ('VERSE JOHN 3:14-18', show('John', 3, 14, 3, 18, False)),
             ('VERSE REV 22:21', show('Revelation', 22, 21, 22, 21, True))]
    st, got = session(cf, cases)
    e = [] if st == 'stop' else ['the session: %s' % st]
    check(got, cases, e)
    report('The text not in one piece (its cluster %d moved to %d): VERSE follows the chain there, and still guesses '
           'right elsewhere' % (old, new), e)

    # 4. no Bible; an index with no text
    for files, label in (({}, 'nothing in /BIBLE'), ({'KJV.IDX': IDX}, 'KJV.IDX but no KJV.TXT')):
        P1.load_image(cf, with_bible(files) if files else no_bible)
        cases = [('VERSE JOHN 3:16', ['The Bible is not on this card: VERSE needs /BIBLE/KJV.IDX and its text.'])]
        st, got = session(cf, cases)
        e = [] if st == 'stop' else ['the session: %s' % st]
        check(got, cases, e)
        report('A card with %s: VERSE says what it needs' % label, e)

    # 5. VERSE -b IRISH: the Irish Bible (BIBLE/make_irish.py), UTF-8 with fadas: wrapped by letters, not bytes
    if os.path.exists(os.path.join(BIBLE, 'IRISH.TXT')):
        global VERSES, BOOKS
        kjv = (VERSES, BOOKS)
        ITXT = open(os.path.join(BIBLE, 'IRISH.TXT'), 'rb').read()
        IIDX = open(os.path.join(BIBLE, 'IRISH.IDX'), 'rb').read()
        VERSES = []
        for line in ITXT.decode('utf-8').split('\r\n'):
            if not line: continue
            m = re.match(r'(.+?) (\d+):(\d+) ', line)
            VERSES.append((m.group(1), int(m.group(2)), int(m.group(3)), line))
        BOOKS = kjv[1]
        u = lambda rows: [r.encode('utf-8').decode('latin1') for r in rows]     # as the screen's bytes read
        icases = [('VERSE -b IRISH JOHN 3:16', u(show('John', 3, 16, 3, 16, True))),
                  ('VERSE -b irish jn 3:16-18', u(show('John', 3, 16, 3, 18, False))),
                  ('VERSE -b IRISH PS 23', u(show('Psalms', 23, 1, 23, 6, False))),
                  ('VERSE -b IRISH JER 40:15-16', u(show('Jeremiah', 40, 15, 40, 16, False))),
                  ('VERSE -b IRISH GEN 1:1-5', u(show('Genesis', 1, 1, 1, 5, False))),
                  ('VERSE -b IRISH REV 22:21', u(show('Revelation', 22, 21, 22, 21, True))),
                  ('VERSE -b IRISH -l', listing()),
                  ('VERSE -b KJV JOHN 3:16', ['The Bible is not on this card: VERSE needs /BIBLE/KJV.IDX and its text.']),
                  ('VERSE -b GAELIC JOHN 3:16', ['The Bible is not on this card: VERSE needs /BIBLE/GAELIC.IDX and its text.']),
                  ('VERSE -b TOOLONGNAME JOHN 3:16', [l for l in CASES if l[0] == 'VERSE'][0][1]),
                  ('VERSE -b', [l for l in CASES if l[0] == 'VERSE'][0][1])]
        P1.load_image(cf, with_bible({'IRISH.TXT': ITXT, 'IRISH.IDX': IIDX}))
        st, got = session(cf, icases)
        e = [] if st == 'stop' else ['the session: %s' % st]
        check(got, icases, e)
        report('VERSE -b IRISH: %d commands - the Irish Bible, fadas kept (UTF-8), lines wrapped by letters; a -b name '
               'not on the card, too long, missing' % len(icases), e)
        VERSES, BOOKS = kjv
    print('verify_verse: %s' % ('all passed' if ok else 'FAILURES'))
    return ok


if __name__ == '__main__':
    sys.exit(0 if main() else 1)
