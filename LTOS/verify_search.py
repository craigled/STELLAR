# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""SEARCH on the real Bible, in the web Elf2K under Node (webrun.cjs: the Python simulator would take over half an
hour for this much reading) (BIBLE/KJV.TXT, KJV.IDX, KJV.WRD from BIBLE/make_kjv.py): what it shows
is worked out here from KJV.TXT (a word is a run of letters, any case; a * at the end: any word starting so; all the
words given in the verse) and must match line for line: "n verses", then each verse as the file has it, wrapped at
the words 76 wide, its later lines 4 in, a pause every 22 lines. Every message; SEARCH > a file; the text moved about
on the card (SEARCH's guess is wrong there and it follows the chain); a card without KJV.WRD.

    python3 LTOS/verify_search.py [-v]
"""
import os, re, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import verify_verse as VV
import verify_phase0 as V
import verify_phase1 as P1
import verify_phase2 as P2
import build
WRD = open(os.path.join(VV.BIBLE, 'KJV.WRD'), 'rb').read()


def body(line):
    """The text after "Book c:v "."""
    return re.match(r'.+? \d+:\d+ (.*)', line).group(1)


WORDSETS = [set(re.findall('[A-Z]+', body(x[3]).upper())) for x in VV.VERSES]
ALLWORDS = sorted(set().union(*WORDSETS))


def hits(words):
    out = []
    for i, ws in enumerate(WORDSETS):
        ok = True
        for w in words:
            w = w.upper()
            if w.endswith('*'):
                if not any(x.startswith(w[:-1]) for x in ws): ok = False; break
            elif w not in ws: ok = False; break
        if ok: out.append(i)
    return out


def webrun(img, cmds, keep=False):
    """The commands on the card image in the web Elf2K under Node (webrun.cjs) -> ({command: lines}, image after)."""
    import json, subprocess, tempfile, glob, shutil
    node = shutil.which('node') or sorted(glob.glob(os.path.expanduser('~/.nvm/versions/node/*/bin/node')))[-1]
    d = tempfile.mkdtemp()
    a, b = os.path.join(d, 'in.img'), os.path.join(d, 'out.img')
    open(a, 'wb').write(img)
    r = subprocess.run([node, os.path.join(HERE, 'webrun.cjs'), a, b if keep else ''], input=json.dumps(cmds),
                       capture_output=True, text=True)
    if r.returncode: raise SystemExit(r.stderr)
    got = json.loads(r.stdout); out = open(b, 'rb').read() if keep else None
    shutil.rmtree(d)
    return got, out


def want(args, count_only=False):
    h = hits(args)
    lines = ['%d verse%s' % (len(h), '' if len(h) == 1 else 's')]
    if not count_only:
        for i in h: lines += VV.wrap(VV.VERSES[i][3], 4)
    return lines


USAGE = ['SEARCH word [word ...] - the verses of the Bible (KJV) with all those words',
         '  SEARCH LOVE     SEARCH FAITH HOPE CHARITY     SEARCH BELIEV*  (any word starting BELIEV)',
         '  SEARCH -c LORD  how many verses only',
         '  SEARCH -b IRISH GRADH   another Bible: /BIBLE/IRISH.WRD, IRISH.IDX and IRISH.TXT']
S_STARTS = len([w for w in ALLWORDS if w.startswith('S')])
CASES = [
    ('SEARCH SHEPHERD', want(['SHEPHERD'])),
    ('SEARCH faith hope charity', want(['FAITH', 'HOPE', 'CHARITY'])),
    ('SEARCH JESUS WEPT', want(['JESUS', 'WEPT'])),
    ('SEARCH -c LORD', want(['LORD'], True)),
    ('SEARCH -c BELIEV*', want(['BELIEV*'], True)),
    ('SEARCH believ* faith', want(['BELIEV*', 'FAITH'])),
    ('SEARCH -c LORD GOD ISRAEL', want(['LORD', 'GOD', 'ISRAEL'], True)),
    ('SEARCH -c ' + ALLWORDS[0], want([ALLWORDS[0]], True)),            # the first word in KJV.WRD
    ('SEARCH -c ' + ALLWORDS[-1], want([ALLWORDS[-1]], True)),          # the last
    ('SEARCH -c ' + ALLWORDS[64], want([ALLWORDS[64]], True)),          # the first of the second block
    ('SEARCH -c ' + ALLWORDS[63], want([ALLWORDS[63]], True)),          # the last of the first
    ('SEARCH -c ZION*', want(['ZION*'], True)),
    ('SEARCH XYZZY', ['No verse has XYZZY.']),
    ('SEARCH SHEPHERDS SHEPHERDX', ['No verse has SHEPHERDX.']),
    ('SEARCH QQ*', ['No word starts with QQ.']),
    ('SEARCH LAMB ZUZIMS', ['No verse has them all.']),
    ('SEARCH LOVE2', ['Words are letters, with a * at the end for any ending (SEARCH BELIEV*).']),
    ('SEARCH A*B', ['Words are letters, with a * at the end for any ending (SEARCH BELIEV*).']),
    ('SEARCH A B C D E F G', ['At most 6 words.']),
    ('SEARCH S*', ['Too many words start with S - give more letters.'] if S_STARTS > 50 else want(['S*'])),
    ('SEARCH -x LOVE', USAGE),
    ('SEARCH', USAGE),
]


def main():
    ok = True
    def report(label, e):
        nonlocal ok
        print('%s: %s' % (label, 'OK' if not e else 'FAIL')); [print('    ' + x) for x in e[:12]]; ok &= not e
    kimg, _ = build.kernel()
    mem, _, _ = build.build(kimg)
    n = 16384
    cf, e2k, st = P1.installed(mem, n, b'F')                  # a card with LTOS on it (no programs yet)
    base = V.image(cf, n)
    def card(bible):
        def put(m):
            open(os.path.join(m, 'SEARCH.PRG'), 'wb').write(build.prg('search'))
            d = os.path.join(m, 'BIBLE'); os.makedirs(d, exist_ok=True)
            for k, v in bible.items(): open(os.path.join(d, k), 'wb').write(v)
        return P2.mac(base, put)[0]
    img = card({'KJV.TXT': VV.TXT, 'KJV.IDX': VV.IDX, 'KJV.WRD': WRD})
    def check(got, cases, e):
        if got.get('_stuck'): e.append('stuck at %s' % got['_stuck'])
        for c, w in cases:
            o = got.get(c)
            if o is None: e.append('%s: nothing' % c); continue
            if o != w:
                i = next((k for k in range(max(len(o), len(w))) if k >= len(o) or k >= len(w) or o[k] != w[k]), 0)
                e.append('%s: line %d is %r, should be %r' % (c, i + 1, o[i] if i < len(o) else None, w[i] if i < len(w) else None))
            if '-v' in sys.argv: print('\n'.join(['LTOS> ' + c] + o))

    got, _ = webrun(img, [c for c, _ in CASES])
    e = []
    check(got, CASES, e)
    report('SEARCH: %d commands - words, several words, word starts, -c, the first and last words and a block\'s '
           'edges, every message; each line as worked out here from KJV.TXT' % len(CASES), e)

    w = want(['SHEPHERD'])
    got, out = webrun(img, ['SEARCH SHEPHERD > S.TXT'], keep=True)
    e = ['something on the screen: %r' % got['SEARCH SHEPHERD > S.TXT'][:3]] if got.get('SEARCH SHEPHERD > S.TXT') else []
    f = VV.read_file(out, '/S.TXT')
    if f is None or f.decode('latin1').split('\n')[:-1] != w: e.append('S.TXT: %r' % (f[:200] if f else None))
    report('SEARCH SHEPHERD > a file: all %d lines in it, no pause' % len(w), e)

    at = VV.TXT.index(b'Psalms 23:1 ')
    moved, old, new = VV.move_cluster(img, '/BIBLE/KJV.TXT', at)
    cases = [('SEARCH SHEPHERD', want(['SHEPHERD']))]
    got, _ = webrun(moved, [c for c, _ in cases])
    e = []
    check(got, cases, e)
    report('The text not in one piece (Psalm 23\'s cluster %d moved to %d): SEARCH follows the chain there' % (old, new), e)

    cases = [('SEARCH LOVE', ['The Bible is not on this card: SEARCH needs /BIBLE/KJV.TXT, KJV.IDX and KJV.WRD.'])]
    got, _ = webrun(card({'KJV.TXT': VV.TXT, 'KJV.IDX': VV.IDX}), [c for c, _ in cases])
    e = []
    check(got, cases, e)
    report('A card without KJV.WRD: SEARCH says what it needs', e)

    # SEARCH -b IRISH: the Irish Bible (BIBLE/make_irish.py), UTF-8 with fadas; its words kept without them
    ip = lambda n: os.path.join(VV.BIBLE, n)
    if os.path.exists(ip('IRISH.WRD')):
        import unicodedata
        plain = lambda t: ''.join(c for c in unicodedata.normalize('NFD', t) if not unicodedata.combining(c))
        ITXT, IIDX, IWRD = (open(ip(n), 'rb').read() for n in ('IRISH.TXT', 'IRISH.IDX', 'IRISH.WRD'))
        ilines = [l for l in ITXT.decode('utf-8').split('\r\n') if l]
        isets = [set(re.findall('[A-Z]+', plain(body(l)).upper())) for l in ilines]
        def ihits(words):
            out = []
            for i, ws in enumerate(isets):
                if all((any(x.startswith(w[:-1]) for x in ws) if w.endswith('*') else w in ws) for w in words): out.append(i)
            return out
        def iwant(args, count_only=False):
            h = ihits([a.upper() for a in args])
            lines = ['%d verse%s' % (len(h), '' if len(h) == 1 else 's')]
            if not count_only:
                for i in h: lines += [r.encode('utf-8').decode('latin1') for r in VV.wrap(ilines[i], 4)]
            return lines
        # a word with a fada in the text, in a few verses (the line check must see past the fada)
        from collections import Counter
        cnt = Counter(w for l, ws in zip(ilines, isets) for w in ws if any(c in 'áéíóúÓ' for c in l))
        fw = sorted(w for w, n in cnt.items() if 3 <= n <= 6 and any(
            re.search(r'(?i)\b' + ''.join('[%s%s]' % (ch, {'A': 'áÁ', 'E': 'éÉ', 'I': 'íÍ', 'O': 'óÓ', 'U': 'úÚ'}.get(ch, ''))
                                          for ch in w) + r'\b', l) and plain(l) != l for l in ilines))
        fw = [w for w in fw if any(c in w for c in 'AEIOU')][:1] or ['IARUSALEM']
        icases = [('SEARCH -b IRISH ' + fw[0], iwant([fw[0]])),
                  ('SEARCH -b IRISH -c DIA', iwant(['DIA'], True)),
                  ('SEARCH -c -b irish TIGHEARNA', iwant(['TIGHEARNA'], True)),
                  ('SEARCH -b IRISH GHRADH* DHIA', iwant(['GHRADH*', 'DHIA'])),
                  ('SEARCH -b IRISH EOIN BAISDE', iwant(['EOIN', 'BAISDE'])),
                  ('SEARCH -b KJV LOVE', ['The Bible is not on this card: SEARCH needs /BIBLE/KJV.TXT, KJV.IDX and KJV.WRD.']),
                  ('SEARCH -b TOOLONGNAME LOVE', USAGE),
                  ('SEARCH -b', USAGE)]
        got, _ = webrun(card({'IRISH.TXT': ITXT, 'IRISH.IDX': IIDX, 'IRISH.WRD': IWRD}), [c for c, _ in icases])
        e = []
        check(got, icases, e)
        report('SEARCH -b IRISH: %d commands - the Irish Bible, words without fadas found in text with them (%s), '
               'wrapped by letters; -b in any place; a -b name not on the card, too long, missing' % (len(icases), fw[0]), e)
    print('verify_search: %s' % ('all passed' if ok else 'FAILURES'))
    return ok


if __name__ == '__main__':
    sys.exit(0 if main() else 1)
