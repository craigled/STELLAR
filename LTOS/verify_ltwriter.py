# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""LTOS + LTWRITER (NANO's code with word wrap and more: enano.asm with LTW = 1, ltwc.inc) in the simulator.

  1. word wrap at WIDTH=20 (/CFG/LTWRITER.CFG): a sentence typed, ^O: the lines broken at the last space before the
     margin, as a model of WCHAR breaks them; a word longer than the line kept whole;
  2. Alt-J (Esc j): a paragraph of short and long lines filled again to WIDTH; an outline after a blank line left as
     it was; Alt-J again on the outline's first item: that item only (the next one starts an item);
  3. no /CFG: WIDTH 72 - a long line typed breaks before column 73; the title says LTWRITER.

  23. Enter on an outline line: the line's own number + 1 - 1. after an A. B. list goes on 2. 3. (not 4.);
      IV. -> V.; c) -> d).
  24. Alt-N: a blank line starts a new list, and its first label keeps its number (1. 3. -> 1. 2.; III. VII. ->
      III. IV.; 5) 9) -> 5) 6)).
  25. A long outline item typed (WIDTH=30): each wrap starts the new line under the item's text (3 spaces after
      "1. "), and Enter on the wrapped line gives the item's next label (2.).
  26. Tab on an item with another line: the label a level down and the other line to the new text's column;
      Shift-Tab back; ^Z after Tab: both lines as they were, in one step.
  27. Alt-I of a file too big for the part (6,000 bytes, CR LF): put in a piece at a time (LTWRITE7.OVL), CR left
      out, between a document's two lines.
  28. Alt-I of a 5,000-byte file at line 200 of a 300-line document (its part not the first).
  30. Alt-K, lines deleted by number: 20-119 of 300 60-character lines (several parts); 5 alone, then typing and ^Z
      (the undo log starts again); 3-999 past the end; all of them; line 5 of 3, 9-4, 0, N at the question and ^C:
      nothing deleted; a document with CR LF and a last line with no line end. ^K of over 512 bytes marked: said so.
  31. Esc, a pause, then a capital: the same as the small letter (Alt-I, as ^G writes it): A D I J K L M N O V Z;
      Alt-/ Alt-\\; ESC A-D sent at once are still the arrows; Esc twice, then a letter: typed.
  29. A new name opened and left four times: no file made, the root has no more deleted entries than after one open
      (ATTACH counts it as laid out); then opened, typed and saved.

    python3 LTOS/verify_ltwriter.py [-v] [scenario numbers]
"""
import os, re, subprocess, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import verify_phase0 as V
import verify_phase1 as P1
import verify_phase2 as P2
import verify_phase3 as P3
import verify_phase5 as P5
import build


def wrap_typed(text, width):
    """The text typed key by key into an empty file, as WCHAR breaks it -> bytes."""
    out = bytearray()
    for ch in text.encode():
        out.append(ch)
        if ch == 32: continue
        ls = out.rfind(b'\n') + 1
        line = out[ls:]
        sp = line.rfind(b' ')
        if sp < 0 or len(line) <= width or not line[:sp].strip(b' '): continue
        out[ls + sp] = 10
    return bytes(out)


def wrap_outline(line, typed, width):
    """WCHAR's wraps, typed at the end of an outline item's line: each new line starts with the item's text's column
    of spaces (LTWRITER.OV7) -> bytes."""
    col = len(re.match(r' *(\S+[.)] |[-*] )?', line).group(0))
    out = bytearray(line.encode())
    for ch in typed.encode():
        out.append(ch)
        if ch == 32: continue
        ls = out.rfind(b'\n') + 1
        cur = out[ls:]
        sp = cur.rfind(b' ')
        if sp < 0 or len(cur) <= width or not cur[:sp].strip(b' '): continue
        out[ls + sp:ls + sp + 1] = b'\n' + b' ' * col
    return bytes(out)


def item(d, i):
    """ITEMQ: does the line at d[i:] start an item?"""
    if i >= len(d): return False
    if d[i:i + 1] in (b' ', b'-', b'*', b'.'): return True
    n = 0
    while i + n < len(d) and n < 5 and chr(d[i + n]).isalnum(): n += 1
    if n == 0 or n >= 5: return False
    return d[i + n:i + n + 1] in (b'.', b')') and d[i + n + 1:i + n + 2] == b' '


def refill(d, start, width):
    """HREFL's fill from the paragraph's start -> (the bytes, where the cursor ends)."""
    d = bytearray(d); p = start; col = 0; last = None
    if p < len(d) and d[p] == 10: return bytes(d), p + 1
    while p < len(d):
        if d[p] == 10:
            q = p + 1
            if q >= len(d) or d[q] == 10 or item(d, q): return bytes(d), q
            d[p] = 32
        if d[p] == 32: last = p
        col += 1
        if col > width and last is not None:
            d[last] = 10; col = p - last; last = None
        p += 1
    return bytes(d), p


def main():
    ok = True
    kimg, ksyms = build.kernel()
    mem, syms, boot = build.build(kimg)
    PRG = build.prg('ltwriter'); OVL = build.ltwriter_ovl()
    OVS = build.ltwriter_ovs(); HLP = build.ltwriter_hlp()
    def report(label, e):
        nonlocal ok
        print('%s: %s' % (label, 'OK' if not e else 'FAIL')); [print('    ' + x) for x in e]; ok &= not e
    only = [int(a) for a in sys.argv[1:] if a.isdigit()]
    def chosen(k): return not only or k in only
    def clean(t): return re.sub(r'\x1b\[[0-9;?]*[A-Za-z]', ' ', t)

    CARD = {}
    def session(files, steps, mb=16, cap=int(os.environ.get("ENCAP", 4_000_000_000)), rtc=None, card=False):
        """The card (LTOS, LTWRITER.PRG and .OVL in /BIN) with these files; steps from the LTOS> prompt; then MON.
        -> the end, the screen's text, fsck's code, the files the Mac reads."""
        n = mb * 2048
        if n not in CARD: CARD[n] = V.image(P1.installed_full(mem, n)[0], n)          # (installed once: the same card for all)
        cf = P1.CV.CF(sectors=n); P1.load_image(cf, CARD[n])
        def put(m):
            os.makedirs(os.path.join(m, 'BIN'), exist_ok=True); os.makedirs(os.path.join(m, 'LIB'), exist_ok=True)
            open(os.path.join(m, 'BIN', 'LTWRITER.PRG'), 'wb').write(PRG)
            open(os.path.join(m, 'LIB', 'LTWRITER.OVL'), 'wb').write(OVL)
            for c, d in [(str(i + 1), d) for i, d in enumerate(OVS)] + [('H', HLP)]:
                open(os.path.join(m, 'LIB', 'LTWRITE%s.OVL' % c), 'wb').write(d)
            for nm, d in files.items():
                os.makedirs(os.path.dirname(os.path.join(m, nm)), exist_ok=True)
                if not nm.endswith('/'): open(os.path.join(m, nm), 'wb').write(d)
        img, _ = P2.mac(V.image(cf, n), put)
        P1.load_image(cf, img)
        b = V.Elf2K(cf, keys=b'', later=list(steps) + [('LTOS> ', b'MON\r')]); b.rtc = rtc or P3.clock()
        if card: return img
        st = b.boot_rom(cap)
        img = V.image(cf, n)
        rc, _ = P2.fsck_free(img)
        _, fl = P2.mac(img, P5.walk)
        if '-v' in sys.argv: print(clean(b.text())[-3000:])
        return st, clean(b.text()), rc, fl

    def check_end(e, st, rc, t):
        if st != 'stop' or rc: e.append('the end %s, fsck %d: %r' % (st, rc, t[-300:]))

    if chosen(1):
        typed = 'The quick brown fox jumps over the lazy dog and a supercalifragilistic word'
        want = wrap_typed(typed, 20)
        st, t, rc, fl = session({'CFG/LTWRITER.CFG': b'WIDTH=20\n'}, [
            ('LTOS> ', b'LTWRITER W.TXT\r'), (' LTWRITER ', typed.encode() + b'\x13'), ('bytes to W.TXT', b'\x11')])
        e = []; check_end(e, st, rc, t)
        if fl.get('W.TXT') != want: e.append('W.TXT %r, want %r' % (fl.get('W.TXT'), want))
        report('WIDTH=20, a sentence typed: %r' % want, e)

    if chosen(2):
        para = (b'Short line one\nand a second short one that runs on a bit longer than the margin allows\n'
                b'then a third.\n\n1. The first item\n2. The second item\n')
        w1, c1 = refill(para, 0, 30)                    # the paragraph; the cursor on the blank line
        w2, c2 = refill(w1, c1, 30)                     # past the blank line
        w2, c3 = refill(w2, c2, 30)                     # "1. The first item" alone (the next line starts an item)
        st, t, rc, fl = session({'CFG/LTWRITER.CFG': b'WIDTH=30\n', 'P.TXT': para}, [
            ('LTOS> ', b'LTWRITER P.TXT\r'), (' LTWRITER ', b'\x1bj\x1bj\x1bj\x13'), ('bytes to P.TXT', b'\x11')])
        e = []; check_end(e, st, rc, t)
        if fl.get('P.TXT') != w2: e.append('P.TXT %r, want %r' % (fl.get('P.TXT'), w2))
        report('WIDTH=30, Alt-J three times: the paragraph filled, the blank line passed, the outline items kept: %r' % w2, e)

    if chosen(3):
        typed = ' '.join('word%02d' % i for i in range(16))        # 111 characters
        want = wrap_typed(typed, 72)
        st, t, rc, fl = session({}, [
            ('LTOS> ', b'LTWRITER L.TXT\r'), (' LTWRITER ', typed.encode() + b'\x13'), ('bytes to L.TXT', b'\x11')])
        e = []; check_end(e, st, rc, t)
        if fl.get('L.TXT') != want: e.append('L.TXT %r, want %r' % (fl.get('L.TXT'), want))
        if ' LTWRITER ' not in t: e.append('no LTWRITER title')
        report('no /CFG: WIDTH 72, a 111-character line typed: broken once, before column 73', e)

    if chosen(4):
        st, t, rc, fl = session({}, [
            ('LTOS> ', b'LTWRITER U.TXT\r'), (' LTWRITER ', b'one two three\x1a\x1a\x1bz X\x13'), ('bytes to U.TXT', b'\x11')])
        e = []; check_end(e, st, rc, t)
        if fl.get('U.TXT') != b'one two  X': e.append('U.TXT %r' % fl.get('U.TXT'))
        report('undo typing a word at a time: "one two three", ^Z ^Z, Alt-Z, " X": "one two  X"', e)

    if chosen(5):
        st, t, rc, fl = session({'E.TXT': b'abc\ndef\n'}, [
            ('LTOS> ', b'LTWRITER E.TXT\r'),
            (' LTWRITER ', b'\x04\x04\x1a\x1a' b'\x14\x18\x1a' b'\x14\x05\x7f\x1a' b'\x14\x05\r\x1a\x1bz' b'\x13'),
            ('bytes to E.TXT', b'\x11')])
        e = []; check_end(e, st, rc, t)
        if fl.get('E.TXT') != b'abc\n\ndef\n': e.append('E.TXT %r' % fl.get('E.TXT'))
        report('undo Delete x2, ^K, Backspace, Enter; redo the Enter: "abc\\n\\ndef\\n"', e)

    if chosen(6):
        para = b'Short line one\nand a second short one that runs on a bit longer than the margin allows\nthen a third.\n'
        st, t, rc, fl = session({'CFG/LTWRITER.CFG': b'WIDTH=20\n', 'J.TXT': para}, [
            ('LTOS> ', b'LTWRITER J.TXT\r'),
            (' LTWRITER ', b'\x1bj\x1a' b'\x1b/aaa bbb ccc ddd eee fff\x1a\x1a' b'\x13'), ('bytes to J.TXT', b'\x11')])
        e = []; check_end(e, st, rc, t)
        want = para + b'aaa bbb ccc ddd eee '
        if fl.get('J.TXT') != want: e.append('J.TXT %r, want %r' % (fl.get('J.TXT'), want))
        report('undo Alt-J (the paragraph as it was) and a word wrap (^Z twice: "ff", then "f" and the break)', e)

    if chosen(7):
        st, t, rc, fl = session({'R.TXT': b'the cat and the dog and the end\n'}, [
            ('LTOS> ', b'LTWRITER R.TXT\r'),
            (' LTWRITER ', b'\x12the\ra\rYNY'), ('Replaced 2', b'\x14\x12AND\r&\rA'), ('Replaced 2', b'\x1a\x1bz\x13'),
            ('bytes to R.TXT', b'\x11')])
        e = []; check_end(e, st, rc, t)
        if fl.get('R.TXT') != b'a cat & the dog & a end\n': e.append('R.TXT %r' % fl.get('R.TXT'))
        report('^R the -> a: Y N Y; ^R AND -> &: A (all); ^Z, Alt-Z: "a cat & the dog & a end"', e)

    if chosen(8):
        st, t, rc, fl = session({'O.TXT': b'1. Apples\n'}, [
            ('LTOS> ', b'LTWRITER O.TXT\r'),
            (' LTWRITER ', b'\x05\rPears\r\tRed\r\rPlums\r\rEnd\x13'), ('bytes to O.TXT', b'\x11')])
        e = []; check_end(e, st, rc, t)
        want = b'1. Apples\n2. Pears\n    A. Red\n3. Plums\nEnd\n'
        if fl.get('O.TXT') != want: e.append('O.TXT %r, want %r' % (fl.get('O.TXT'), want))
        report('outline Enter: the next number; Tab: a level down (A.); Enter on an empty item: a level up, '
               'at the top the label goes', e)

    if chosen(9):
        st, t, rc, fl = session({'N.TXT': b'Notes\n1. One\n    a. Sub\n3. Three\n    c) y\n        iv. z\n'
                                          b'        ix. w\n7. Seven\n'}, [
            ('LTOS> ', b'LTWRITER N.TXT\r'),
            (' LTWRITER ', b'\x1bn'), ('Renumbered 5', b'\x0e\x0e\x1b[Z\x1bn'), ('Renumbered 2', b'\x0b'),
            ('every key', b' '), (' LTWRITER ', b'\x14\x05\rx\x13'), ('bytes to N.TXT', b'\x11')])
        e = []; check_end(e, st, rc, t)
        want = b'Notes\nx\n1. One\n2. Sub\n3. Three\n    a) y\n        i. z\n        ii. w\n4. Seven\n'
        if fl.get('N.TXT') != want: e.append('N.TXT %r, want %r' % (fl.get('N.TXT'), want))
        report('Alt-N: 5 labels made right (3. c) iv. ix. 7.); Shift-Tab a. -> 2.; Alt-N again; ^G help; '
               'plain Enter on a plain line', e)

    if chosen(10):
        st, t, rc, fl = session({'CFG/LTWRITER.CFG': b'WIDTH=72\n', 'DOCS/D.TXT': b'Hello world\n'}, [
            ('LTOS> ', b'LTWRITER /DOCS/D.TXT\r'), (' LTWRITER ', b'\x05 more\x1bp'),
            ('go back to LTWRITER', b' '), (' LTWRITER ', b'\x11')])
        e = []; check_end(e, st, rc, t)
        if fl.get('DOCS/D.TXT') != b'Hello world more\n': e.append('D.TXT %r' % fl.get('DOCS/D.TXT'))
        prn = fl.get('DOCS/D.PRN') or b''
        if b'Hello world more' not in prn: e.append('D.PRN %r' % prn[:200])
        if '_LTW.SH' in fl: e.append('/_LTW.SH left on the card (the -k start deletes it)')
        report('Alt-P: written, then EROFF /DOCS/D.TXT > /DOCS/D.PRN, PRINT (no elf2k-term: said), a key, '
               'LTWRITER again', e)

    if chosen(11):
        want = b".ce\nTitle\n.he 'My notes'''\n.fo ''- % -''\n.ll 60\nHello world\n"
        st, t, rc, fl = session({'L.TXT': b'Title\nHello world\n'}, [
            ('LTOS> ', b'LTWRITER L.TXT\r'),
            (' LTWRITER ', b'\x1blc\x0e\x1blHMy notes\r\x1bln\x1blm60\r\x1blw'),
            ('words,', b'\x13'), ('bytes to L.TXT', b'\x11')])
        e = []; check_end(e, st, rc, t)
        if fl.get('L.TXT') != want: e.append('L.TXT %r, want %r' % (fl.get('L.TXT'), want))
        w = 'This part: %d words, %d lines, %d bytes' % (len(want.split()), want.count(b'\n'), len(want))
        if w not in t: e.append('no %r' % w)
        report('Alt-L: C .ce, H .he, N .fo, M .ll 60 (each above the line); W: %s' % w, e)

    if chosen(12):
        st, t, rc, fl = session({}, [
            ('LTOS> ', b'LTWRITER T.TXT\r'), (' LTWRITER ', b'Dated \x1bd.\x13'), ('bytes to T.TXT', b'\x11')])
        e = []; check_end(e, st, rc, t)
        if fl.get('T.TXT') != b'Dated 16 October 2026.': e.append('T.TXT %r' % fl.get('T.TXT'))
        report('Alt-D: the clock\'s date typed (16 October 2026)', e)

    if chosen(13):
        st, t, rc, fl = session({'K.TXT': b'a\nb\nc\nd\ne\n'}, [
            ('LTOS> ', b'LTWRITER K.TXT\r'), (' LTWRITER ', b'\x0e\x0e\x1bm2'), ('Bookmark set', b'\x14\x1b3'),
            ('No bookmark', b'\x1b2X\x13'), ('bytes to K.TXT', b'\x11')])
        e = []; check_end(e, st, rc, t)
        if fl.get('K.TXT') != b'a\nb\nXc\nd\ne\n': e.append('K.TXT %r' % fl.get('K.TXT'))
        report('Alt-M 2 on line 3, ^T, Alt-3 (none), Alt-2: back to line 3', e)

    if chosen(14):
        cfg = b'WIDTH=72\nLAST=/A.TXT\nRECENT=/B.TXT\nRECENT=/C.TXT\n'
        st, t, rc, fl = session({'CFG/LTWRITER.CFG': cfg, 'A.TXT': b'a\n', 'B.TXT': b'b\n', 'C.TXT': b'c\n',
                                 'D.TXT': b'd\n'}, [
            ('LTOS> ', b'LTWRITER D.TXT\r'), (' LTWRITER ', b'\x11'), ('LTOS> ', b'LTWRITER\r'),
            ('/D.TXT): ', b'3\r'), (' LTWRITER ', b'Z\x13'), ('bytes to B.TXT', b'\x11')])
        e = []; check_end(e, st, rc, t)
        want = b'LAST=/B.TXT\nRECENT=/D.TXT\nRECENT=/A.TXT\nWIDTH=72\nRECENT=/C.TXT\n'
        if fl.get('CFG/LTWRITER.CFG') != want: e.append('LTWRITER.CFG %r, want %r' % (fl.get('CFG/LTWRITER.CFG'), want))
        if fl.get('B.TXT') != b'Zb\n': e.append('B.TXT %r' % fl.get('B.TXT'))
        for k in ('1  /D.TXT', '2  /A.TXT', '3  /B.TXT', '4  /C.TXT'):
            if k not in t: e.append('the list has no %r' % k)
        report('recent documents: D opened (A -> RECENT=); LTWRITER alone lists 4, 3 opens /B.TXT', e)

    if chosen(15):
        tpl = b'Dear \n\nYours sincerely,\nCraig\n'
        st, t, rc, fl = session({'CFG/TEMPLATE/LETTER.TXT': tpl}, [
            ('LTOS> ', b'LTWRITER -t LETTER NEW.TXT\r'), (' LTWRITER ', b'X\x13'), ('bytes to NEW.TXT', b'\x11')])
        e = []; check_end(e, st, rc, t)
        if fl.get('NEW.TXT') != b'X' + tpl: e.append('NEW.TXT %r' % fl.get('NEW.TXT'))
        if fl.get('CFG/TEMPLATE/LETTER.TXT') != tpl: e.append('the template changed')
        report('-t LETTER NEW.TXT: the new file starts as /CFG/TEMPLATE/LETTER.TXT', e)

    if chosen(16):
        base = P3.clock(); n = [0]
        def ticking(r):                         # the minute changes at every reading of it
            if r == 2: n[0] += 1; return n[0] % 60
            return base(r)
        st, t, rc, fl = session({'CFG/LTWRITER.CFG': b'AUTOSAVE=1\n', 'S.TXT': b'x\n'}, [
            ('LTOS> ', b'LTWRITER S.TXT\r'), (' LTWRITER ', b'ab'), ('bytes to S.TXT', b'\x11')], rtc=ticking)
        e = []; check_end(e, st, rc, t)
        if not (fl.get('S.TXT') or b'').startswith(b'a'): e.append('S.TXT %r' % fl.get('S.TXT'))
        report('AUTOSAVE=1: written without ^O once the minute changed; ^X leaves without asking', e)

    if chosen(17):
        st, t, rc, fl = session({'A.TXT': b'one\ntwo\n', 'I.TXT': b'XY\n'}, [
            ('LTOS> ', b'LTWRITER A.TXT\r'), (' LTWRITER ', b'\x1bi'), ('Put in: ', b'I.TXT\r'),
            ('Put in 3 bytes', b'z\x1bi'), ('Put in: ', b'NO.TXT\r'), ('No such file', b'\x13'),
            ('bytes to A.TXT', b'\x11')])
        e = []; check_end(e, st, rc, t)
        if fl.get('A.TXT') != b'XY\nzone\ntwo\n': e.append('A.TXT %r' % fl.get('A.TXT'))
        report('Alt-I: a file put in at the cursor; a missing one said', e)

    if chosen(18):
        st, t, rc, fl = session({'A.TXT': b'hello world\n'}, [
            ('LTOS> ', b'LTWRITER A.TXT\r'), (' LTWRITER ', b'\x1ba' + b'\x1b[C' * 5 + b'\x1bo'),
            ('Write to: ', b'W.TXT\r'), ('Wrote 5 bytes', b'\x1ba\x1b[C\x1bo'), ('Write to: ', b'W.TXT\r'),
            ('There already', b'\x11')])
        e = []; check_end(e, st, rc, t)
        if fl.get('W.TXT') != b'hello': e.append('W.TXT %r' % fl.get('W.TXT'))
        if fl.get('A.TXT') != b'hello world\n': e.append('A.TXT %r' % fl.get('A.TXT'))
        report('Alt-O: the marked text written to a new file; not over one there', e)

    if chosen(19):
        bib = {k.lstrip('/'): v for k, v in build.bible_files() if 'SEARCH' not in k and 'WRD' not in k}
        bib['CFG/'] = b''
        st, t, rc, fl = session(dict(bib, **{'A.TXT': b'one\ntwo\n'}), [
            ('LTOS> ', b'LTWRITER A.TXT\r'), (' LTWRITER ', b'\x1b[B\x1bv'), ('Verse (JOHN 3:16): ', b'JOHN 3:16\r'),
            ('Put in ', b'\x13'), ('bytes to A.TXT', b'\x11')], mb=16)
        e = []; check_end(e, st, rc, t)
        a = fl.get('A.TXT') or b''
        if not (a.startswith(b'one\nJohn 3:16 For God so loved') and a.endswith(b'everlasting\nlife.\ntwo\n')):
            e.append('A.TXT %r' % a)
        if '_LTW.SH' in fl: e.append('/_LTW.SH left on the card (the -k start deletes it)')
        report('Alt-V: VERSE run by the shell, the verse put in at the cursor\'s line on the way back', e)

    if chosen(20):
        st, t, rc, fl = session({'CFG/': b'', 'A.TXT': b'one\n'}, [
            ('LTOS> ', b'LTWRITER A.TXT\r'), (' LTWRITER ', b'\x1bv'), ('Verse (JOHN 3:16): ', b'JOHN 3:16\r'),
            ('Empty file (no VERSE?)', b'\x11')])
        e = []; check_end(e, st, rc, t)
        if fl.get('A.TXT') != b'one\n': e.append('A.TXT %r' % fl.get('A.TXT'))
        report('Alt-V without VERSE: said, nothing put in', e)

    if chosen(21):
        files = {'LIB/ENGLISH.DIC': build.spell_files()[0][1], 'BIN/SPELL.PRG': build.prg('spell'),
                 'DOCS/S.TXT': b'A leter here.\n', 'CFG/': b''}
        st, t, rc, fl = session(files, [
            ('LTOS> ', b'LTWRITER /DOCS/S.TXT\r'), (' LTWRITER ', b'x\x1bs'), ('go back to LTWRITER', b' '),
            (' LTWRITER ', b'\x11')])
        e = []; check_end(e, st, rc, t)
        if 'leter (1)' not in t: e.append('SPELL did not say leter (1): %r' % t[-600:])
        if fl.get('DOCS/S.TXT') != b'xA leter here.\n': e.append('S.TXT %r (written first?)' % fl.get('DOCS/S.TXT'))
        if '_LTW.SH' in fl: e.append('/_LTW.SH left on the card (the -k start deletes it)')
        report('Alt-S: written, SPELL run on it by the shell, a key back to LTWRITER', e)

    if chosen(22):
        doc = b'Dear Bob,\nThis leter is long enough to count.\nMore wordz here.\n'
        for how in ('DOCS/L.TXT', '/DOCS/L.TXT'):
            files = {'LIB/ENGLISH.DIC': build.spell_files()[0][1], 'BIN/SPELL.PRG': build.prg('spell'),
                     'DOCS/L.TXT': doc, 'A.TXT': b'', 'CFG/LTWRITER.CFG': b'LAST=/A.TXT\nWIDTH=72\nRECENT=/A.TXT\n'}
            st, t, rc, fl = session(files, [
                ('LTOS> ', b'LTWRITER ' + how.encode() + b'\r'), (' LTWRITER ', b'\x1bs'), ('go back to LTWRITER', b' '),
                (' LTWRITER ', b'\x11')])
            e = []; check_end(e, st, rc, t)
            if 'leter (2)' not in t or 'wordz (3)' not in t: e.append('SPELL said: %r' % t[t.find('SPELL'):][:300])
            if '_LTW.SH' in fl: e.append('/_LTW.SH left on the card')
            report('Alt-S on %s from the root, LAST= another file: SPELL checks this one' % how, e)

    if chosen(23):
        st, t, rc, fl = session({'L.TXT': b'A. Apples\nB. Pears\n\n1. One\n'}, [
            ('LTOS> ', b'LTWRITER L.TXT\r'),
            (' LTWRITER ', b'\x0e\x0e\x0e\x05\rTwo\rThree\r\r\rIV. Four\rFive\r\r\r    c) Sea\rDee\x13'),
            ('bytes to L.TXT', b'\x11')])
        e = []; check_end(e, st, rc, t)
        want = (b'A. Apples\nB. Pears\n\n1. One\n2. Two\n3. Three\n\nIV. Four\nV. Five\n\n'
                b'    c) Sea\n    d) Dee\n')
        if fl.get('L.TXT') != want: e.append('L.TXT %r, want %r' % (fl.get('L.TXT'), want))
        report('Enter: the line\'s own number + 1 (a new list after A. B.: 1. 2. 3.; IV. V.; c) d))', e)

    if chosen(24):
        st, t, rc, fl = session({'M.TXT': b'A. Apples\nD. Pears\n\n1. One\n3. Two\n\nIII. a\nVII. b\n\n    5) x\n    9) y\n'}, [
            ('LTOS> ', b'LTWRITER M.TXT\r'), (' LTWRITER ', b'\x1bn'), ('Renumbered 4', b'\x13'),
            ('bytes to M.TXT', b'\x11')])
        e = []; check_end(e, st, rc, t)
        want = b'A. Apples\nB. Pears\n\n1. One\n2. Two\n\nIII. a\nIV. b\n\n    5) x\n    6) y\n'
        if fl.get('M.TXT') != want: e.append('M.TXT %r, want %r' % (fl.get('M.TXT'), want))
        report('Alt-N: a blank line starts a new list, its first label keeps its number (A. B. / 1. 2. / III. IV. / 5) 6))', e)

    if chosen(25):
        typed = ' and a long sentence that runs on well past the margin, twice over at least'
        want = wrap_outline('1. Apples', typed, 30) + b'\n2. Pears\n'
        st, t, rc, fl = session({'CFG/LTWRITER.CFG': b'WIDTH=30\n', 'W.TXT': b'1. Apples\n'}, [
            ('LTOS> ', b'LTWRITER W.TXT\r'), (' LTWRITER ', b'\x05' + typed.encode() + b'\rPears\x13'),
            ('bytes to W.TXT', b'\x11')])
        e = []; check_end(e, st, rc, t)
        if fl.get('W.TXT') != want: e.append('W.TXT %r, want %r' % (fl.get('W.TXT'), want))
        report('WIDTH=30, a long item typed: wrapped under its text (3 spaces); Enter on its last line: 2.', e)

    if chosen(26):
        orig = b'1. One\n2. Two is a long item\n   that goes on here\n3. Three\n'
        tabbed = b'1. One\n    A. Two is a long item\n       that goes on here\n3. Three\n'
        st, t, rc, fl = session({'A.TXT': orig, 'B.TXT': tabbed, 'C.TXT': orig}, [
            ('LTOS> ', b'LTWRITER A.TXT\r'), (' LTWRITER ', b'\x0e\t\x13'), ('bytes to A.TXT', b'\x11'),
            ('LTOS> ', b'LTWRITER B.TXT\r'), (' LTWRITER ', b'\x0e\x1b[Z\x13'), ('bytes to B.TXT', b'\x11'),
            ('LTOS> ', b'LTWRITER C.TXT\r'), (' LTWRITER ', b'\x0e\t\x1ax\x13'), ('bytes to C.TXT', b'\x11')])
        e = []; check_end(e, st, rc, t)
        if fl.get('A.TXT') != tabbed: e.append('Tab: A.TXT %r' % fl.get('A.TXT'))
        if fl.get('B.TXT') != orig: e.append('Shift-Tab: B.TXT %r' % fl.get('B.TXT'))
        want = b'1. One\n2. xTwo is a long item\n   that goes on here\n3. Three\n'
        if fl.get('C.TXT') != want: e.append('Tab, ^Z, x: C.TXT %r, want %r' % (fl.get('C.TXT'), want))
        report('Tab and Shift-Tab move the item\'s other line to its text\'s column; ^Z undoes both lines at once (the cursor at the label\'s end)', e)

    if chosen(27):
        big = b''.join(b'big line %04d of the inserted file\r\n' % i for i in range(160))[:6000]
        want = b'top\n' + big.replace(b'\r', b'') + b'bottom\n'
        st, t, rc, fl = session({'D.TXT': b'top\nbottom\n', 'BIG.TXT': big}, [
            ('LTOS> ', b'LTWRITER D.TXT\r'), (' LTWRITER ', b'\x0e\x1bi'), ('Put in: ', b'BIG.TXT\r\x13'),
            ('Wrote %d bytes' % len(want), b'\x11')])
        e = []; check_end(e, st, rc, t)
        if fl.get('D.TXT') != want: e.append('D.TXT %d bytes %r..., want %d' % (len(fl.get('D.TXT') or b''), (fl.get('D.TXT') or b'')[:80], len(want)))
        report('Alt-I a 6,000-byte file (CR LF): a piece at a time, CR left out, between "top" and "bottom"', e)

    if chosen(28):
        doc = b''.join(b'doc line %03d\n' % i for i in range(1, 301))
        big = b''.join(b'inserted %04d\n' % i for i in range(358))[:5000]
        lines = doc.split(b'\n')
        want = b'\n'.join(lines[:199]) + b'\n' + big + b'\n'.join(lines[199:])
        st, t, rc, fl = session({'D.TXT': doc, 'BIG.TXT': big}, [
            ('LTOS> ', b'LTWRITER D.TXT\r'), (' LTWRITER ', b'\x1f'), ('Go to line: ', b'200\r'),
            ('Line 200', b'\x1bi'), ('Put in: ', b'BIG.TXT\r\x13'), ('Wrote %d bytes' % len(want), b'\x11')])
        e = []; check_end(e, st, rc, t)
        got = fl.get('D.TXT') or b''
        if got != want:
            i = next((k for k in range(min(len(got), len(want))) if got[k] != want[k]), min(len(got), len(want)))
            e.append('D.TXT %d bytes, want %d; differs at %d: %r / %r' % (len(got), len(want), i, got[i-20:i+30], want[i-20:i+30]))
        report('Alt-I a 5,000-byte file at line 200 of 300 (a later part): the document right around it', e)

    if chosen(29):
        def dead(img):                                  # the root's deleted entries (FAT16, maybe partitioned)
            import struct
            off = struct.unpack_from('<I', img, 0x1C6)[0] * 512 if img[0x1C2] else 0
            bps, spc, res, nf, rootn = struct.unpack_from('<HBHBH', img, off + 11)
            spf = struct.unpack_from('<H', img, off + 22)[0]
            r = off + (res + nf * spf) * bps
            return sum(1 for i in range(rootn) if img[r + 32 * i] == 0xE5)
        def opens(k, last=b''):
            steps = []
            for i in range(k):
                steps += [('LTOS> ', b'LTWRITER E0.TXT\r'), (' LTWRITER ', b'\x11')]
            if last: steps += [('LTOS> ', b'LTWRITER E0.TXT\r'), (' LTWRITER ', last + b'\x13'), ('bytes to E0.TXT', b'\x11')]
            got = {}
            orig = V.image
            def keep(cf, n):
                got['img'] = orig(cf, n); return got['img']
            V.image = keep
            try: st, t, rc, fl = session({}, steps)
            finally: V.image = orig
            return st, t, rc, fl, dead(got['img'])
        e = []
        st, t, rc, fl, d1 = opens(1); check_end(e, st, rc, t)
        st, t, rc, fl, d4 = opens(4); check_end(e, st, rc, t)
        if 'E0.TXT' in fl: e.append('E0.TXT %r after 4 opens, nothing saved' % fl.get('E0.TXT'))
        if d4 != d1: e.append('deleted root entries: %d after one open, %d after four' % (d1, d4))
        st, t, rc, fl, d5 = opens(3, b'hello there')
        check_end(e, st, rc, t)
        if fl.get('E0.TXT') != b'hello there': e.append('E0.TXT %r after typing' % fl.get('E0.TXT'))
        report('a new name opened again and again, nothing saved: no file, no deleted entries left each time (%d, %d); then typed and saved' % (d1, d4), e)

    if chosen(30):
        import random
        r = random.Random(30); words = b'the quick brown fox jumps over a lazy dog and runs home before it rains'.split()
        def doc(n, w):
            out = []
            for i in range(1, n + 1):
                l = b'L%03d' % i
                while len(l) < w: l += b' ' + r.choice(words)
                out.append(l[:w].rstrip() + b'\n')
            return out
        big = doc(300, 60); few = doc(12, 20); e = []
        def one(name, data, steps, want):
            """steps after the document is open: the last of them leaves the cursor anywhere; then ^O if want changed, ^X"""
            st, t, rc, fl = session({'D.TXT': data}, [('LTOS> ', b'LTWRITER D.TXT\r'), (' LTWRITER ', b'')] + steps)
            check_end(e, st, rc, t)
            got = fl.get('D.TXT')
            if got != want:
                k = next((k for k in range(min(len(got), len(want))) if got[k] != want[k]), min(len(got), len(want)))
                e.append('%s: %d bytes, want %d; differs at %d: %r / %r' % (name, len(got), len(want), k, got[k-20:k+30], want[k-20:k+30]))
            return t
        def ask(a, b=b'\x1bk'): return [('', b), ('(first-last): ', a)]
        DONE = [('Lines deleted', b'\x13'), ('Wrote ', b''), (' D.TXT', b'\x11')]
        J = b''.join
        one('20-119 of 300', J(big), ask(b'20-119\r') + [('Delete lines 20 to 119?', b'y')] + DONE, J(big[:19] + big[119:]))
        one('250 to 290, from the end', J(big), ask(b'250 to 290\r', b'\x1b/\x1bk') + [('Delete lines 250 to 290?', b'Y')] + DONE, J(big[:249] + big[290:]))
        one('3-999', J(big), ask(b'3-999\r') + [('999?', b'y')] + DONE, J(big[:2]))
        one('1-300, all', J(big), ask(b'1-300\r') + [('300?', b'y')] + DONE, b'')
        one('5, X typed, Y typed, ^Z', J(few), ask(b'5\r') + [('5 to 5?', b'y'), ('Lines deleted', b'X \x1a\x13'), ('Wrote ', b''), (' D.TXT', b'\x11')], J(few[:4] + few[5:]))
        one('twice: 2-3, then 4-5 of what is left', J(few), ask(b'2-3\r') + [('3?', b'y'), ('Lines deleted', b'\x1bk'), ('(first-last): ', b'4-5\r'), ('5?', b'y')] + DONE,
            J((few[:1] + few[3:])[:3] + (few[:1] + few[3:])[5:]))
        one('the last line, with no line end', J(few)[:-1], ask(b'11-12\r') + [('12?', b'y')] + DONE, J(few[:10]))
        t = one('nothing: 50 of 12, 9-4, 0, 70000, N, ^C', J(few), ask(b'50\r') + [('50 to 50?', b'y'), ('Line not found', b'\x1bk'), ('(first-last): ', b'9-4\r'),
            ('Type them so', b'\x1bk'), ('(first-last): ', b'0\r'), ('Type them so', b'\x1bk'), ('(first-last): ', b'70000\r'), ('Type them so', b'\x1bk'),
            ('(first-last): ', b'2-3\r'), ('2 to 3?', b'n\x1bk'), ('(first-last): ', b'\x03'), (' D.TXT', b'\x11')], J(few))
        if 'Save the changes' in t: e.append('nothing deleted, but "Save the changes" asked')
        st, t, rc, fl = session({'D.TXT': J(big)}, [('LTOS> ', b'LTWRITER D.TXT\r'), (' LTWRITER ', b'\x1ba' + b'\x0e' * 12 + b'\x18'), ('512 bytes at most', b'\x11')])
        check_end(e, st, rc, t)
        if fl.get('D.TXT') != J(big): e.append('^K of too much changed the text')
        report('Alt-K: 20-119 of 300 lines, from the end, past the end, all, one line, twice, no last line end; 50 of 12, 9-4, 0, '
               '70000, N, ^C: nothing deleted; ^K over 512 bytes: said so', e)

    if chosen(31):                                      # (the web Elf2K: websteps.cjs can pause between two keys)
        import glob, json, tempfile
        node = (sorted(glob.glob(os.path.expanduser('~/.nvm/versions/node/*/bin/node'))) or ['node'])[-1]
        f = tempfile.NamedTemporaryFile(suffix='.img', delete=False); f.write(session({'C.TXT': b'one\ntwo\nthree\n'}, [], card=True)); f.close()
        def typed(keys):
            steps = [['LTOS> ', 'LTWRITER C.TXT\r'], ['Line 1 ', '\x0e'], ['Line 2 ', '']] + [['@0.5', k] for k in keys] + [['@3', '']]
            r = subprocess.run([node, os.path.join(build.HERE, 'websteps.cjs'), f.name, ''], input=json.dumps(steps), stdout=subprocess.PIPE, universal_newlines=True)
            t = json.loads(r.stdout)['text']; return clean(t[t.rindex('Line 2 ', 0, t.index('Line 2 ') + 7):])
        e = []
        for k, want in [('a', 'Mark'), ('d', ' 20'), ('i', 'Put in: '), ('j', 'one two three'), ('k', '(first-last): '), ('l', 'Layout: '), ('m', 'Bookmark: '),
                        ('n', 'numbers are right'), ('o', 'Mark the text first'), ('v', 'Verse ('), ('z', 'Nothing to redo')]:
            small, cap = typed(['\x1b', k]), typed(['\x1b', k.upper()])
            if want not in small: e.append('Esc %s: no %r: %r' % (k, want, small[-150:]))
            if cap != small: e.append('Esc %s: not as Esc %s: %r' % (k.upper(), k, cap[-150:]))
        for keys, want in [(['\x1b', '\\'], 'Line 1 '), (['\x1b', '/'], 'Line 4 '), (['\x1bB'], 'Line 3 '), (['\x1b[A'], 'Line 1 '), (['\x1b', '\x1b', 'Q'], 'Col 2  Modified')]:
            if want not in typed(keys): e.append('%r: no %r' % (keys, want))
        os.remove(f.name)
        report('Esc, a pause, then A D I J K L M N O V Z: as the small letters; Alt-\\ Alt-/; ESC B and ESC [ A at once: arrows; Esc Esc Q: typed', e)

    if chosen(32):                                      # the keys all LTOS's apps share (2026-12-30), and undo of them
        L = [b'line %02d\n' % i for i in range(1, 21)]
        st, t, rc, fl = session({'A.TXT': b''.join(L), 'B.TXT': b'second\n'}, [
            ('LTOS> ', b'LTWRITER A.TXT\r'), (' LTWRITER ', b'\x1b\x1b'), ('^Q leaves', b'\x02\x1b[C\x1b[C\x1b\x1b'),
            ('Line 1  Col 3 ', b'\x14\x03'), ('Copied', b'\x07' b'3\r\x16'), ('Line 4  Col 1 ', b'\x1a'), ('Line 3  Col 1 ', b'\x18\x18\x16\x16\x14\x14'),
            ('Line 23  Col 1 ', b'\x11'), ('Save the changes?', b'\x1b\x1b'), ('Line ', b'\x0f'), ('Open: ', b'B.TXT\r'), ('Save the changes?', b'y'),
            (' LTWRITER ', b'\x02\x05\x03'), ('Copied', b'\x05\x16\x13'), ('bytes to B.TXT', b'\x11')])
        e = []; check_end(e, st, rc, t)
        want = b''.join(L[:2] + L[2:4] * 2 + L[4:])
        if fl.get('A.TXT') != want: e.append('A.TXT %r, want %r' % (fl.get('A.TXT'), want))
        if fl.get('B.TXT') != b'secondsecond\n': e.append('B.TXT %r' % fl.get('B.TXT'))
        report('the shared keys: Esc Esc drops the mark, never leaves; ^C ^V a line, ^Z; ^X ^X ^V ^V; ^T ^T; ^Q Esc; ^O B.TXT (Y saves); ^B ^E ^C ^V', e)

    print('\nLTOS + LTWRITER: %s' % ('ALL PASS' if ok else 'FAIL'))
    return ok


if __name__ == '__main__':
    sys.exit(0 if main() else 1)
