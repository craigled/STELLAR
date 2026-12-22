# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""ZPLAY.PRG (zplay.asm: version 3 Z-machine stories) on the web Elf2K under Node.

 1. ZTEST.Z3 (ZM/ztest.py: every version 3 instruction tried): its text is ztest.WANT's, worked out by hand; the
    line that is a random number's is as the story says it.
 2. The mistakes: no name, no such file, a file that is not version 3.
 3. The card afterwards: FSCK clean, the story file not changed.
 4. The keys: arrows, Home, End, Backspace, Delete, ^U, a letter put in, Up and Down for the lines typed before, a key
    typed early, Esc (N: play on, the line kept; Y: the prompt). (Every scenario: a [More] after 22 new lines, not before, not later.)
 5. Files: a save over the one there (N, then Y), under another name (.SAV whatever is typed), a bad name, in a folder;
    a restore of one that is not there, of rubbish, of another story; a protected file; the card's files right, FSCK.
 6. FILE.Z3 'commands with | between' (as many pairs as you like; a || b: saved between them, and b
    played once more after a new start and RESTORE): each story played here and on ZM/zref.py: the same text. The games are not
    part of the project: each has its own author and terms.

    python3 LTOS/verify_zplay.py [-v] [FILE.Z3 'look|north|...' ...]
"""
import os, random, re, shutil, struct, sys, tempfile
from concurrent.futures import ThreadPoolExecutor
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE); sys.path.insert(0, os.path.join(HERE, '..', 'ZM')); sys.path.insert(0, os.path.join(HERE, '..', 'tools'))
import verify_phase0 as V
import verify_phase1 as P1
import verify_phase2 as P2
import build, cardsync, zref, ztest
from verify_ide import steps


def card(stories, folders=(), locked=(), whole=False):
    """A card with these files {name: bytes} and the programs. Its free room is broken up (holes of 6 to 21 clusters),
    so that stories, the work file and saves lie in many pieces; whole=True: not."""
    kimg, _ = build.kernel(); mem, _, _ = build.build(kimg); n = 16384
    cf, _, _ = P1.installed(mem, n)
    def put(m):
        os.makedirs(os.path.join(m, 'BIN'), exist_ok=True)
        for p in ('zplay', 'fsck'): open(os.path.join(m, 'BIN', p.upper() + '.PRG'), 'wb').write(build.prg(p))
        for f in folders: os.makedirs(os.path.join(m, f))
    d = tempfile.mkdtemp(); p = os.path.join(d, 'card.img'); open(p, 'wb').write(P2.mac(V.image(cf, n), put)[0])
    im = cardsync.Image(p, check=False); list(im.open(print)); fat = lambda c: struct.unpack_from('<H', im.img, im.fat + 2 * c)[0]
    if not whole:
        r = random.Random(1802); free = [c for c in range(2, im.nclus) if not fat(c)]; use, i = [], 0
        while len(use) < 150: i += r.randint(6, 21); use.append(free[i]); i += 1
        im.write_file('/FILL.DAT', bytes(im.spc * 512 * len(use)))         # (its clusters, then moved to these)
        o, _ = im.entry('/', 'FILL.DAT')
        for c in im.chain(struct.unpack_from('<H', im.img, o + 26)[0]): im.setfat(c, 0)
        for a, b in zip(use, use[1:] + [0xFFFF]): im.setfat(a, b)
        struct.pack_into('<H', im.img, o + 26, use[0])
    for f, x in stories.items(): im.write_file('/' + f, x)
    for f in locked: im.img[im.entry('/', f)[0] + 11] |= 1
    img = bytes(im.img); shutil.rmtree(d); card.pieces = {}
    for f in stories:
        c = im.chain(struct.unpack_from('<H', im.img, im.entry('/', f)[0] + 26)[0]); card.pieces[f] = 1 + sum(b != a + 1 for a, b in zip(c, c[1:]))
    return img


ASK = '[ZTEST]: '                                               # ZPLAY asks for the file's name; Enter: that one
SAVED = ztest.WANT.replace('save 1 >again\n2 1 >go on\n', 'save\nSave to file [ZTEST]: \n1 >again\n2\nRestore from file [ZTEST]: \n1 >go on\n')
assert SAVED != ztest.WANT


class Term:
    """A 24 x 80 VT100 with a scrolling region, as much as ZPLAY uses. text: the lines that left the top of the text's
    rows, then what is on them; tops: every status line shown."""
    def __init__(s, data):
        s.c = [[' '] * 80 for _ in range(24)]; s.r = s.k = 0; s.top = 0; s.inv = False; s.gone = []; s.tops = []; s.bad = []; s.more = 0
        i = 0
        while i < len(data):
            m = re.compile(r'\x1b\[([0-9;]*)([A-Za-z])').match(data, i)
            if m:
                i = m.end(); a, f = m.groups(); p = [int(x or 1) for x in a.split(';')]
                if f == 'H': s.r, s.k = p[0] - 1, (p + [1])[1] - 1
                elif f == 'J': s.c = [[' '] * 80 for _ in range(24)]; s.gone = []
                elif f == 'K': s.c[s.r][s.k:] = [' '] * (80 - s.k)
                elif f == 'r': s.top = p[0] - 1 if a else 0
                elif f == 'm':
                    if s.inv and a != '7': s.tops.append(''.join(s.c[0]))
                    s.inv = a == '7'
                else: s.bad.append(m.group())
                continue
            b = data[i]; i += 1
            if b == '\b': s.k = max(0, s.k - 1)
            elif b == '\r': s.k = 0
            elif b == '\n':
                if s.r == 23: s.gone.append(''.join(s.c[s.top]).rstrip()); s.c[s.top:] = s.c[s.top + 1:] + [[' '] * 80]
                else: s.r += 1
            elif s.k > 79 or not ' ' <= b <= '~': s.bad.append('%r at column %d' % (b, s.k))
            else:
                if s.r == 0 and s.top and not s.inv: s.bad.append('text on row 1')
                if s.r and s.k == 79: s.bad.append('text in column 80')
                s.c[s.r][s.k] = b; s.k += 1
                if ''.join(s.c[23][:6]) == '[More]' and s.k == 6:
                    if len(s.gone) - s.more != 22 and '>' not in s.gone[-1] : s.bad.append('[More] after %d lines, not 22' % (len(s.gone) - s.more))
                    s.more = len(s.gone)
    def lines(s): return s.gone + [''.join(x).rstrip() for x in s.c[1:]]


def wrap(t):
    """The story's text as ZPLAY must show it: whole words, 79 columns."""
    out = []
    for l in t.split('\n'):
        o = ''
        for w in re.findall(r' |[^ ]+', l):
            if w == ' ': o += ' ' if len(o) < 79 else ''; continue
            while w:
                x, w = w[:79], w[79:]
                if len(o) + len(x) > 79: out.append(o); o = ''
                o += x
        out.append(o)
    return out


def differs(got, want):
    """got: the screen's lines or a text; want: a text, wrapped here"""
    trim = lambda q: '\n'.join(l.rstrip() for l in q).strip('\n').split('\n')
    g, w = trim(got), trim(wrap(want))
    for i, (a, b) in enumerate(zip(g + [None] * len(w), w + [None] * len(g))):
        if a != b: return ['line %d: got %r' % (i + 1, a), '     wanted %r' % (b,)]
    return []


def tops(s, z):
    """The status lines shown against the reference's: each different one in turn"""
    w = []
    for name, right in z.status_all:
        if ':' in right[:3]:                                     # a clock: 13:05 -> 1:05 pm
            h, m = map(int, right.split(':')); right = 'Time: %d:%02d %s' % (h % 12 or 12, m, 'ap'[h > 11] + 'm')
        l = ' ' + name[:53].ljust(54) + right.ljust(25)
        if not w or w[-1] != l: w.append(l)
    g = []
    for l in s.tops:
        if not g or g[-1] != l: g.append(l)
    return [] if g == w else ['status lines: %d, wanted %d; the first different: %r' % (len(g), len(w), next(((a, b) for a, b in zip(g, w) if a != b), None))]


def screen(t):
    """What came after ZPLAY's first clearing of the screen -> Term"""
    return Term('\x1b[2J' + t.split('\x1b[2J', 1)[-1]) if '\x1b[2J' in t else Term(t)


def keys(story):
    """Scenario 4, by ZTEST.Z3's word reader: 'count word/length@place ...' says what line it was given."""
    U, D, R, L, H, E, X = ('\x1b[A', '\x1b[B', '\x1b[C', '\x1b[D', '\x1b[H', '\x1b[F', '\x1b[3~')
    lines = [('ab' + L + 'c' + R + 'd', 'acbd'), ('take lmp' + L + L + 'a' + E + ' x', 'take lamp x'),
             ('xnorth' + H + X, 'north'), ('junk\x15go ' + '\x7f' + ' north', 'go north'),
             ('one' + L * 9 + '\b' + X + R * 9 + X + 'two', 'netwo')]
    bad = []                                                    # (ZTEST reads 5 lines, then it ends)
    st = [('LTOS> ', 'ZPLAY ZTEST -s 100\r'), (ASK, '\x1b')] + [('>', k + '\r') for k, _ in lines[:4]] + [
          ('>', 'zz\x1b'), ('play on', 'n\r'), ('>', '\r'),
          ('LTOS> ', 'ZPLAY ZTEST\r'), (ASK, '\x1b'), ('>', lines[4][0] + '\r'), ('>', U + '\r'), ('>', 'north\r'), ('>', U + U + D + '\r'), ('>', U + U + D + D + 'z\x1b'), ('play on', 'y'), ('LTOS> ', '')]
    t, stuck, _ = steps(card({'ZTEST.Z3': story}, whole=True), st, keep=False, WEBSTEPS_MORE='1')
    if stuck: return ['stuck waiting for %r' % stuck, repr(t[-300:])]
    p = t.split('\r\nLTOS> '); a, b = screen(p[1]).lines(), screen(p[2]).lines()
    pr = lambda q: [l[1:].rstrip() for l in q if l.startswith('>')]
    for got, want in ((pr(a), [w for _, w in lines[:4]] + ['zz', '']), (pr(b), ['netwo', 'netwo', 'north', 'north', 'z'])):
        if got != want: bad.append('lines typed: %r, wanted %r' % (got, want))
    return bad


def files(story):
    """Scenario 5. ZTEST saves once, then after a line restores: ZPLAY again for each case."""
    other = bytearray(story); other[2:4] = b'\0\7'                   # another release
    size = (story[14] * 256 + story[15] + 511) // 512 * 512 + 1536
    P = ('LTOS> ', 'ZPLAY ZTEST -s 100\r'); Q = [('>', '\x1b'), ('play on', 'y')]
    R = 'from file ['
    st = [P, (ASK, '\r'), *Q,                                      # 1 made
          P, (ASK, '\r'), ('(Y/N)?', 'n'), *Q,                    # 2 kept
          P, (ASK, '\r'), ('(Y/N)?', 'y'), ('>', 'a\r'), (R, 'none\r'), *Q,      # 3 over it; no such file
          P, (ASK, 'other.z3\r'), ('>', 'a\r'), (R, 'rubbish\r'), *Q,          # 4 OTHER.SAV; rubbish
          P, (ASK, 'a*b\r'), *Q,                                  # 5 a bad name
          P, (ASK, '/nodir/x\r'), *Q,                             # 6 no such folder
          P, (ASK, '/sub/deep\r'), ('>', 'a\r'), (R + 'DEEP]: ', '\r'), ('1 ', ''), *Q,    # 7 in a folder, and back from it
          ('LTOS> ', 'ZPLAY STORY2 -s 100\r'), ('[STORY2]: ', '\r'), ('>', 'a\r'), (R, 'ztest\r'), *Q,    # 8 another story's
          P, (ASK, 'locked\r'), *Q,                               # 9 read-only
          ('LTOS> ', 'FSCK\r'), ('LTOS> ', '')]
    img = card({'ZTEST.Z3': story, 'STORY2.Z3': bytes(other), 'RUBBISH.SAV': bytes(size), 'LOCKED.SAV': b'mine'}, folders=['SUB'], locked=['LOCKED.SAV'])
    t, stuck, out = steps(img, st, keep=True, WEBSTEPS_MORE='1')
    if stuck: return ['stuck waiting for %r' % stuck, repr(t[-300:])]
    p = [screen(x) for x in t.split('\r\nLTOS> ')]; bad = []; L = ['\n'.join(s.lines()) for s in p]
    for k, w in ((1, 'save\nSave to file [ZTEST]:\n1 >'), (2, 'Write over it (Y/N)? n\nno'), (3, 'Write over it (Y/N)? y\n1 >a'), (3, 'none\nNo such file.'),
                 (4, 'other.z3\n1 >a'), (4, 'rubbish\nThat is not a saved game of this story.'), (5, 'a*b\nNot a file name'), (6, 'no such folder.\nno'),
                 (7, '/sub/deep\n1 >a\n2\nRestore from file [DEEP]:\n1 >'), (8, 'ztest\nThat is not a saved game of this story.'),
                 (9, 'That file is protected.\nno'), (10, 'No problems')):
        if w not in L[k]: bad.append('%d: no %r in %r' % (k, w, L[k][-250:]))
    def look(m):
        g = {x: open(os.path.join(m, x), 'rb').read() for x in ('ZTEST.SAV', 'OTHER.SAV', 'SUB/DEEP.SAV', 'STORY2.SAV', 'LOCKED.SAV') if os.path.exists(os.path.join(m, x))}
        for x in ('ZTEST.SAV', 'OTHER.SAV', 'SUB/DEEP.SAV', 'STORY2.SAV'):
            if len(g.get(x, b'')) != size or g[x][:4] != b'ZSV1': bad.append('%s: %d bytes, not %d' % (x, len(g.get(x, b'')), size))
        if g['LOCKED.SAV'] != b'mine': bad.append('LOCKED.SAV changed')
        for x, d in (('ZTEST.Z3', story), ('STORY2.Z3', bytes(other))):
            if open(os.path.join(m, x), 'rb').read() != d: bad.append(x + ' changed')
    P2.mac(out, look)
    return bad


def main():
    v = '-v' in sys.argv; a = [x for x in sys.argv[1:] if x != '-v']; bad = 0
    def report(label, e):
        nonlocal bad
        print('%s: %s' % (label, 'OK' if not e else 'FAIL'), flush=True); [print('    ' + x) for x in e[:12]]; bad += bool(e)
    if a:
        games = [('G%d' % i, a[i], open(a[i], 'rb').read(), a[i + 1].split('|')) for i in range(0, len(a), 2)]
        img = card({g[0] + '.Z3': g[2] for g in games})
        print('    pieces on the card: %s' % ', '.join('%s %d' % x for x in card.pieces.items()))
        img2 = lambda x: x
        ask2 = lambda w: w.split()[-1]
        def one(g):
            nm, f, story, keys = g
            if '' in keys and keys.index('') and keys[keys.index('') - 1] != 'save':      # a || b
                i = keys.index(''); a, b = keys[:i], keys[i + 1:]; keys = a + ['save', ''] + b
            else: b = None
            z = zref.Z(story, list(keys), echo=False, dice=0x100); z.savename = nm; how = z.run(50_000_000)
            ask, o, k = [], '', 0                                   # what stands before each command: '>' or a question's end
            for x in z.out:
                if k < len(keys) and x == keys[k] + '\n': ask.append(o.split()[-1]); k += 1
                o += x
            end = 'LTOS> ' if how == 'quit' else o.split()[-1]
            t, stuck, out, at = steps(img, [('LTOS> ', 'ZPLAY %s -s 100\r' % nm)] + [(q, k + '\r') for q, k in zip(ask, keys)] + [(end, '', 3000)], keep=bool(b), times=True, WEBSTEPS_MORE='1')
            if how == 'quit': t = t.rsplit('\r\nLTOS> ', 1)[0]
            s = screen(t); more = []
            if b:                                              # ZPLAY again: restore, then b again
                first = [a[0]] if ask[0] != '>' or a[0] in ('no', 'yes') else []     # (random numbers start afresh too)
                z2 = zref.Z(story, [*first, 'restore', '', *b], echo=False, dice=0x100); z2.savename = nm; z2.saved = z.saved; z2.run(50_000_000)
                w = ''.join(z2.out); w = w[w.index('Restore from file'):].split('\n', 1)[1]
                t2, k2, _ = steps(img2(out), [('LTOS> ', 'ZPLAY %s -s 100\r' % nm)] + [(ask[0], x + '\r') for x in first] + [('>', 'restore\r'), (nm + ']: ', '\r')] + [('>', k + '\r') for k in b] + [(ask2(w), '', 3000)], keep=False, WEBSTEPS_MORE='1')
                l = '\n'.join(screen(t2).lines()).split('Restore from file [%s]:\n' % nm)[-1]
                more = (['after RESTORE: stuck waiting for %r' % k2] if k2 else []) + ['after RESTORE: ' + x for x in differs(l.split('\n'), w)]
            return t, (['stuck waiting for %r' % stuck] if stuck else []) + s.bad[:3] + differs(s.lines(), ''.join(z.out)) + tops(s, z) + more, at
        with ThreadPoolExecutor(6) as P: R = list(P.map(one, games))
        for g, (t, e, at) in zip(games, R):
            if v: print(t)
            d = sorted((y - x) / 375000 for x, y in zip(at[1:], at[2:]))
            report('%s, %d commands, as on zref.py' % (os.path.basename(g[1]), len(g[3])), e)
            if d and v: print(' '.join('%s:%.1f' % (k, (y - x) / 375000) for k, x, y in zip(g[3], at[1:], at[2:])))
            if d: print('    start %.1f s; a turn %.1f s (the middle one), %.1f s the longest, at 3 MHz' % ((at[1] - at[0]) / 375000, d[len(d) // 2], d[-1]))
        return bad
    story = ztest.story()
    t, stuck, out = steps(card({'ZTEST.Z3': story, 'V5.Z3': b'\5' + bytes(99), 'BIG.Z3': bytes(140000)}),
        [('LTOS> ', 'ZPLAY\r'), ('LTOS> ', 'ZPLAY NONE\r'), ('LTOS> ', 'ZPLAY V5\r'), ('LTOS> ', 'ZPLAY BIG\r'), ('LTOS> ', 'ZPLAY ZTEST -s 100\r')] +
        [(ASK, '\r'), ('>', 'again\r'), (ASK, '\r')] + [('>', k + '\r') for k in ztest.KEYS[1:]] + [('LTOS> ', 'FSCK\r'), ('LTOS> ', '')], keep=True, WEBSTEPS_MORE='1')
    if v: print(t)
    p = t.split('LTOS> ')
    e = ['stuck waiting for %r' % stuck] if stuck else []
    if len(p) > 5: e += (lambda s: s.bad[:3] + differs(s.lines(), SAVED))(screen(p[5].rsplit('\r\n', 1)[0]))
    report('1. ZTEST.Z3: every instruction', e)
    e = [x for k, x in ((1, 'Usage:'), (2, 'no such story'), (3, 'starts with 5'), (4, 'too big')) if len(p) <= k or x not in p[k]]
    report('2. the mistakes', e)
    e = [] if len(p) > 6 and re.search(r'No problems', p[6], re.I) else ['FSCK: %r' % p[-2:]]
    got = {}
    P2.mac(out, lambda m: got.update(z=open(os.path.join(m, 'ZTEST.Z3'), 'rb').read()))
    if got['z'] != story: e.append('the story file changed')
    report('3. the card afterwards', e)
    e = keys(story)
    report('4. the keys', e)
    e = files(story)
    report('5. saved games', e)
    print('ALL PASS' if not bad else 'FAILED')
    return bad


if __name__ == '__main__':
    sys.exit(main())
