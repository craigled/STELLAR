# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""SPELL (spell.asm) in the simulator, against a Python model of its rules (spell/dicref.py's look-up):

  1. a document with words in no list, a capital word, all-capital words, a digit word, an accented one, a dot line,
     don't, Craig's, a word from /CFG/WORDS.TXT and one from /BIBLE/KJV.DIC: what it says is the model's, each word once,
     with the line it is first on, packed 76 wide; the summary's counts;
  2. no KJV.DIC: begat is said too;
  3. no ENGLISH.DIC: said, $? = 1;  4. no such file: said;  5. a long list: the pause after 22 lines, Q stops.

    python3 LTOS/verify_spell.py [-v] [scenario numbers]
"""
import os, re, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.join(HERE, 'spell')]
import verify_phase0 as V
import verify_phase1 as P1
import verify_phase2 as P2
import verify_phase3 as P3
import build, dicref


def model(text, dics, user):
    """-> ([(word, line)] said, words checked), by spell.asm's rules"""
    users = {l.strip().lower() for l in user.split(b'\n') if l.strip()}
    def known(w):
        return w.encode() in users or any(dicref.lookup(d, w) for d in dics)
    said, seen, n = [], set(), 0
    for ln, line in enumerate(text.split(b'\n'), 1):
        if line.startswith(b'.'): continue
        for tok in re.findall(rb"[A-Za-z'0-9\x80-\xff]+", line):
            tok = tok.lstrip(b"'")
            if not tok: continue
            tok = tok.rstrip(b"'")
            if len(tok) < 2 or re.search(rb'[0-9\x80-\xff]', tok) or len(tok) > 30: continue
            if not re.search(rb'[a-z]', tok): continue
            w = tok.lower().decode(); n += 1
            if known(w) or (len(w) >= 3 and w.endswith("'s") and known(w[:-2])): continue
            if w not in seen: seen.add(w); said.append((w, ln))
    return said, n


def scatter(img, path, chunk=25):
    """The FAT16 image with the file at path (/LIB/ENGLISH.DIC) moved into pieces: every other run of chunk clusters
    copied to free clusters far on, the chain linked in the same order - as a card whose free room is scattered."""
    img = bytearray(img)
    part = int.from_bytes(img[454:458], 'little') * 512
    bps = int.from_bytes(img[part + 11:part + 13], 'little'); spc = img[part + 13]
    res = int.from_bytes(img[part + 14:part + 16], 'little'); nf = img[part + 16]
    nroot = int.from_bytes(img[part + 17:part + 19], 'little'); fsz = int.from_bytes(img[part + 22:part + 24], 'little')
    fat = part + res * bps; root = fat + nf * fsz * bps; data = root + nroot * 32
    csz = spc * bps
    def nxt(c): return int.from_bytes(img[fat + 2 * c:fat + 2 * c + 2], 'little')
    def setn(c, v):
        for k in range(nf): img[fat + k * fsz * bps + 2 * c:fat + k * fsz * bps + 2 * c + 2] = v.to_bytes(2, 'little')
    def chain(c):
        out = []
        while 2 <= c < 0xFFF8: out.append(c); c = nxt(c)
        return out
    def find(entries_at, name):
        for off in entries_at:
            if img[off:off + 11] == name: return off
    def dir_entries(c):
        if c == 0: return [root + 32 * i for i in range(nroot)]
        return [data + (x - 2) * csz + 32 * i for x in chain(c) for i in range(csz // 32)]
    cl = 0; ent = None
    for part_ in path.strip('/').split('/'):
        n, _, e = part_.partition('.'); nm = n.ljust(8).encode() + e.ljust(3).encode()
        ent = find(dir_entries(cl), nm); cl = int.from_bytes(img[ent + 26:ent + 28], 'little')
    ch = chain(cl); ncl = fsz * bps // 2
    free = [c for c in range(2, ncl) if nxt(c) == 0 and c > max(ch) + 40]
    new = []; fi = 0
    for k in range(0, len(ch), chunk):
        run = ch[k:k + chunk]
        if (k // chunk) % 2 == 1:
            moved = free[fi:fi + len(run)]; fi += len(run) + 7
            for a, b in zip(run, moved): img[data + (b - 2) * csz:data + (b - 1) * csz] = img[data + (a - 2) * csz:data + (a - 1) * csz]
            run = moved
        new += run
    for c in ch: setn(c, 0)
    for a, b in zip(new, new[1:]): setn(a, b)
    setn(new[-1], 0xFFFF)
    img[ent + 26:ent + 28] = new[0].to_bytes(2, 'little')
    return bytes(img), sum(1 for a, b in zip(new, new[1:]) if b != a + 1) + 1


def packed(said):
    lines, cur = [], ''
    for w, ln in said:
        it = '%s (%d)' % (w, ln)
        if cur and len(cur) + 2 + len(it) > 76: lines.append(cur); cur = ''
        cur = cur + '  ' + it if cur else it
    if cur: lines.append(cur)
    return lines


def main():
    ok = True
    kimg, ksyms = build.kernel()
    mem, syms, boot = build.build(kimg)
    PRG = build.prg('spell')
    ENG = build.spell_files()[0][1]; KJV = build.kjv_dic()
    def report(label, e):
        nonlocal ok
        print('%s: %s' % (label, 'OK' if not e else 'FAIL')); [print('    ' + x) for x in e]; ok &= not e
    only = [int(a) for a in sys.argv[1:] if a.isdigit()]
    def chosen(k): return not only or k in only

    STAT = []; PIECES = []
    def session(files, steps, mb=16, pieces=False):
        n = mb * 2048
        cf, e2k, st = P1.installed_full(mem, n)
        def put(m):
            for nm, d in dict(files, **{'BIN/SPELL.PRG': PRG}).items():
                os.makedirs(os.path.dirname(os.path.join(m, nm)), exist_ok=True)
                open(os.path.join(m, nm), 'wb').write(d)
        img, _ = P2.mac(V.image(cf, n), put)
        if pieces:
            img, np_ = scatter(img, '/LIB/ENGLISH.DIC'); PIECES[:] = [np_]
        P1.load_image(cf, img)
        b = V.Elf2K(cf, keys=b'', later=list(steps) + [('LTOS> ', b'MON\r')]); b.rtc = P3.clock()
        f0 = b.u.feed; STAT.clear()
        def feed():                                 # $? (K_STAT) as each next line is typed
            k = len(b.u.later); f0()
            if len(b.u.later) < k: STAT.append(b.c.M[0x033F])
        b.u.feed = feed
        st = b.boot_rom(int(os.environ.get('SPCAP', 3_000_000_000)))
        t = b.text().replace('\r', '')
        if '-v' in sys.argv: print(t[-2500:])
        return st, t

    def out_of(t, cmd):
        part = t.split('LTOS> ' + cmd + '\n', 1)[1] if ('LTOS> ' + cmd + '\n') in t else ''
        return part.split('LTOS> ')[0].rstrip('\n').split('\n') if part else None

    doc = ("Dear Craig,\n"
           "This leter is about the recieve and teh LTOS and NASA systems.\n"
           ".ce\n"
           ".sp mispeled words on a dot line are not checked\n"
           "Don't worry: Craig's 3rd computer runs Stellar and RCBASIC.\n"
           "And Nicodemas begat Gr\xc3\xa1inne's 'quoted' wordz, x and I.\n"
           "Elf2K zzyzzx recieve again Fooble.\n").encode('latin-1')
    user = b'Fooble\r\nstellar\r\n'

    if chosen(1):
        files = {'LIB/ENGLISH.DIC': ENG, 'BIBLE/KJV.DIC': KJV, 'CFG/WORDS.TXT': user, 'DOCS/LETTER.TXT': doc}
        st, t = session(files, [('LTOS> ', b'SPELL /DOCS/LETTER.TXT\r')])
        said, n = model(doc, [ENG, KJV], user)
        want = packed(said) + ['%d words; %d not in the word lists.' % (n, len(said)),
                               'Your own words go in /CFG/WORDS.TXT, one a line.']
        got = out_of(t, 'SPELL /DOCS/LETTER.TXT')
        e = [] if got == want else ['got  %r' % got, 'want %r' % want]
        if st != 'stop': e.append('the end: %s' % st)
        report('the words in no list, once each, with their lines; the counts', e)

    if chosen(6):
        files = {'LIB/ENGLISH.DIC': ENG, 'CFG/WORDS.TXT': user, 'DOCS/LETTER.TXT': doc}
        st, t = session(files, [('LTOS> ', b'SPELL /DOCS/LETTER.TXT\r')], pieces=True)
        said, n = model(doc, [ENG], user)
        want = packed(said) + ['%d words; %d not in the word lists.' % (n, len(said)),
                               'Your own words go in /CFG/WORDS.TXT, one a line.']
        got = out_of(t, 'SPELL /DOCS/LETTER.TXT')
        e = [] if got == want else ['got  %r' % got, 'want %r' % want]
        report('ENGLISH.DIC in %s pieces on the card: the same words said' % (PIECES or ['?'])[0], e)

    if chosen(2):
        files = {'LIB/ENGLISH.DIC': ENG, 'DOCS/A.TXT': b'And Enoch begat Methuselah.\n'}
        st, t = session(files, [('LTOS> ', b'SPELL DOCS/A.TXT\r')])
        said, n = model(b'And Enoch begat Methuselah.\n', [ENG], b'')
        got = out_of(t, 'SPELL DOCS/A.TXT')
        want = packed(said) + ['%d words; %d not in the word lists.' % (n, len(said))] + \
            (['Your own words go in /CFG/WORDS.TXT, one a line.'] if said else [])
        e = [] if got == want else ['got  %r' % got, 'want %r' % want]
        if not any(w == 'begat' for w, _ in said): e.append('the model has no begat: %r' % said)
        report('no KJV.DIC: begat said (a relative path)', e)

    if chosen(3):
        st, t = session({'DOCS/A.TXT': b'hello\n'}, [('LTOS> ', b'SPELL /DOCS/A.TXT\r')])
        got = out_of(t, 'SPELL /DOCS/A.TXT')
        e = [] if got == ['SPELL: /LIB/ENGLISH.DIC is not on this card.'] else ['got %r' % got]
        if STAT[1:2] != [1]: e.append('$? %r' % STAT)
        report('no ENGLISH.DIC: said, $? = 1', e)

    if chosen(4):
        st, t = session({'LIB/ENGLISH.DIC': ENG}, [('LTOS> ', b'SPELL NONE.TXT\r'), ('LTOS> ', b'SPELL\r')])
        e = []
        if out_of(t, 'SPELL NONE.TXT') != ['SPELL: no such file.']: e.append('got %r' % out_of(t, 'SPELL NONE.TXT'))
        u = out_of(t, 'SPELL')
        if not u or not u[0].startswith('Usage:  SPELL name'): e.append('usage %r' % u)
        report('no such file: said; no name: the usage', e)

    if chosen(5):
        ws = [b'qz' + bytes([97 + i // 676, 97 + i // 26 % 26, 97 + i % 26]) + b'xq' for i in range(300)]
        long_ = b'\n'.join(b' '.join(ws[k:k + 5]) for k in range(0, 300, 5)) + b'\n'
        st, t = session({'LIB/ENGLISH.DIC': ENG, 'L.TXT': long_},
                        [('LTOS> ', b'SPELL L.TXT\r'), ('Q stops --', b'q')])
        e = []
        lines = (out_of(t, 'SPELL L.TXT') or [])
        if '-- more: a key goes on, Q stops --' not in t: e.append('no pause')
        if any('words;' in l for l in lines): e.append('Q did not stop it')
        if st != 'stop': e.append('the end: %s' % st)
        report('a long list: a pause after 22 lines; Q stops', e)

    print('\nSPELL: %s' % ('ALL PASS' if ok else 'FAIL'))
    return ok


if __name__ == '__main__':
    sys.exit(0 if main() else 1)
