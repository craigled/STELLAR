# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""LTOS + NANO (a small nano, in 1802 code) in the simulator: a document longer than memory, a part at a time.

  * NANO BIG.TXT (20 KB from the Mac: ATTACH copies it into its run of sectors): ^C, ^B, ^T, ^_ 300, ^V ^Y -
    each place checked by ^C's "Line n col c, bytes a-b of f"; ^X: the file as it was, fsck clean;
  * edits in three parts (AAA at the top, two lines cut and one typed in part 2, ZZZ at the end), ^O, ^X: the
    Mac reads exactly the model's text, fsck clean;
  * typing past a part's room: it is written and a part starts at the cursor's line - nothing lost;
  * ^W across the parts, and a text that is not there;
  * HUGE.TXT (59,000 bytes): an X at part 2's top moves 52 KB up the card;
  * NANO alone: the name asked for; ^X with a change: N leaves it as it was;
  * a long line shown whole (wrapped), Down by screen rows, the mark: Shift + arrows, ^^ / Alt-A, ^K, Alt-6, ^U;
  * curly quotes and dashes from the Mac (UTF-8 E2 80 xx): shown as ' " - (they were ???); ^X: the file as it was;
    an edit and ^O: saved as plain ASCII, any other UTF-8 (an e-acute) kept as it was.

    python3 LTOS/verify_enano.py [-v] [scenario numbers, 1-12]
"""
import os, re, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import verify_phase0 as V
import verify_phase1 as P1
import verify_phase2 as P2
import verify_phase3 as P3
import verify_phase5 as P5
import build


def main():
    ok = True
    kimg, ksyms = build.kernel()
    mem, syms, boot = build.build(kimg)
    E = build.assemble('enano')[1]
    RLIM = E['TEND'] - E['TS'] - 1536
    def report(label, e):
        nonlocal ok
        print('%s: %s' % (label, 'OK' if not e else 'FAIL')); [print('    ' + x) for x in e]; ok &= not e
    only = [int(a) for a in sys.argv[1:] if a.isdigit()]       # scenario numbers: just those
    def chosen(k): return not only or k in only
    def clean(t): return re.sub(r'\x1b\[[0-9;?]*[A-Za-z]', ' ', t)

    def session(files, steps, mb=16, cap=int(os.environ.get("ENCAP", 8_000_000_000))):
        """The card with these files in the root; steps: [(text to wait for, keys)], from the LTOS> prompt; then
        MON. -> the end, the screen's text, fsck's code, the files the Mac reads."""
        n = mb * 2048
        cf, e2k, st = P1.installed_full(mem, n)
        def put(m):                                             # ('DOCS/A.TXT': in a folder; 'CFG/': a folder)
            for nm, d in files.items():
                os.makedirs(os.path.dirname(os.path.join(m, nm)), exist_ok=True)
                if not nm.endswith('/'): open(os.path.join(m, nm), 'wb').write(d)
        img, _ = P2.mac(V.image(cf, n), put)
        P1.load_image(cf, img)
        b = V.Elf2K(cf, keys=b'', later=list(steps) + [('LTOS> ', b'MON\r')]); b.rtc = P3.clock()
        st = b.boot_rom(cap)
        img = V.image(cf, n)
        rc, _ = P2.fsck_free(img)
        _, fl = P2.mac(img, P5.walk)
        if '-v' in sys.argv: print(clean(b.text())[-3000:])
        return st, clean(b.text()), rc, fl

    def where(line, col, a, b, f): return 'Line %d col %d, bytes %d-%d of %d ]' % (line, col, a, b, f)
    def cut1(d, start):
        """A part's end, as NANO cuts it: after the last LF within RLIM bytes (or the end)."""
        if len(d) - start <= RLIM: return len(d)
        return d.rindex(b'\n', start, start + RLIM) + 1
    def last_start(d):
        s = max(0, len(d) - RLIM)
        if s == 0: return 0
        i = d.index(b'\n', s)
        return i + 1 if i + 1 < len(d) else s
    def diff(got, want):
        got = got or b''
        i = next((k for k in range(min(len(got), len(want))) if got[k] != want[k]), min(len(got), len(want)))
        return '%d bytes, want %d; first difference at %d: %r / %r' % (len(got), len(want), i, got[max(0, i - 30):i + 30],
                                                                      want[max(0, i - 30):i + 30])

    lines = [b'Line %04d of the long document.\n' % i for i in range(1, 641)]
    BIG = b''.join(lines)                                   # 640 lines of 32: 20,480
    N = len(BIG)
    ln = lambda d, off: d[:off].count(b'\n') + 1
    c1 = cut1(BIG, 0); c2 = cut1(BIG, c1); ls = last_start(BIG)
    p300 = 299 * 32; s300 = next(s for s in (0, c1, c2, cut1(BIG, c2)) if s <= p300 < cut1(BIG, s))

    if chosen(1):
        # ---- moving around, no edits
        st, t, rc, fl = session({'BIG.TXT': BIG}, [
            ('LTOS> ', b'NANO BIG.TXT\r'), ('NANO 1.2', b'\x1bc'),
            (where(1, 1, 0, c1, N), b'\x1b/\x1bc'),
            (where(641, 1, ls, N, N), b'\x14\x1bc'),
            (where(1, 1, 0, c1, N), b'\x1f300\r\x1bc'),
            (where(300, 1, s300, cut1(BIG, s300), N), b'\x1b[B\x1b[B\x1b[C\x1bc'),
            (where(302, 2, s300, cut1(BIG, s300), N), b'\x11')])
        e = []
        if st != 'stop': e.append('the end: %s %r' % (st, t[-400:]))
        if rc: e.append('fsck %d' % rc)
        if fl.get('BIG.TXT') != BIG: e.append('BIG.TXT changed: ' + diff(fl.get('BIG.TXT'), BIG))
        report('NANO BIG.TXT (20,480 bytes, parts of up to %d): ^C line 1, ^B line 641 (the last part), ^T line 1, '
               '^_ 300, Down Down Right: line 302 col 2 - each with its part\'s bytes; ^X: the file as it was, '
               'fsck clean' % RLIM, e)

    if chosen(2):
        # ---- edits in three parts: AAA at the top; at line 300 two lines cut, BBB typed; ZZZ at the end; ^O
        d = b'AAA' + BIG
        at = d.index(b'Line 0300')
        nl = d.index(b'\n', at) + 1; nl = d.index(b'\n', nl) + 1
        d = d[:at] + b'BBB\n' + d[nl:]
        want = d + b'ZZZ'
        st, t, rc, fl = session({'BIG.TXT': BIG}, [
            ('LTOS> ', b'NANO BIG.TXT\r'), ('NANO 1.2', b'AAA\x1bc'),
            ('Line 1 col 4,', b'\x1f300\r\x1bc'),
            ('Line 300 col 1,', b'\x18\x18BBB\r\x1bc'),
            ('Line 301 col 1,', b'\x1b/ZZZ\x1bc'),
            ('col 4, bytes', b'\x13'), ('bytes to BIG.TXT', b'\x11')])
        e = []
        if st != 'stop': e.append('the end: %s %r' % (st, t[-400:]))
        if rc: e.append('fsck %d' % rc)
        if fl.get('BIG.TXT') != want: e.append('BIG.TXT: ' + diff(fl.get('BIG.TXT'), want))
        report('edits in three parts: AAA at the top (part 1 grows: the rest moves up the card), two lines cut and BBB '
               'at line 300 (shrinks: moves down), ZZZ at the end; ^O, ^X: the Mac reads the model\'s %d bytes, fsck '
               'clean' % len(want), e)

    if chosen(3):
        # ---- typing past a part's room: written, a part from the cursor's line - nothing lost
        typed = b''.join(b'%-40s\r' % (b'typed line %02d' % i) for i in range(40))     # 40 x 41: 1,640 > 1,536
        want = typed.replace(b'\r', b'\n') + BIG
        steps = [('LTOS> ', b'NANO BIG.TXT\r'), ('NANO 1.2', b'\x1bc')]
        prev = where(1, 1, 0, c1, N)
        for i in range(40):
            steps.append((prev, typed[41 * i:41 * i + 41] + b'\x1bc')); prev = 'Line %d col 1,' % (i + 2)
        steps += [(prev, b'\x13'), ('bytes to BIG.TXT', b'\x11')]
        st, t, rc, fl = session({'BIG.TXT': BIG}, steps)
        e = []
        if st != 'stop': e.append('the end: %s %r' % (st, t[-400:]))
        if rc: e.append('fsck %d' % rc)
        if fl.get('BIG.TXT') != want: e.append('BIG.TXT: ' + diff(fl.get('BIG.TXT'), want))
        report('40 lines typed at the top of a full part (1,640 bytes, room for 1,536): it is written and a part starts '
               'at the cursor\'s line; ^O: the Mac reads them all, then the document; fsck clean', e)

    if chosen(4):
        # ---- ^W: across the parts; then a text that is nowhere (the cursor goes back)
        st, t, rc, fl = session({'BIG.TXT': BIG}, [
            ('LTOS> ', b'NANO BIG.TXT\r'), ('NANO 1.2', b'\x17line 0500\r\x1bc'),
            ('Line 500 col 1,', b'\x17nowhere\r'), ('Not found', b'\x1bc'),
            ('Line 500 col 1,', b'\x17of the\r\x1bc'), ('Line 500 col 11,', b'\x11')])
        e = []
        if st != 'stop' or rc: e.append('the end %s, fsck %d: %r' % (st, rc, t[-300:]))
        if fl.get('BIG.TXT') != BIG: e.append('BIG.TXT changed')
        report('^W "line 0500" from the top: found in a later part (line 500); ^W "nowhere": Not found, the cursor where '
               'it was; ^W "of the": the next on the same line', e)

    if chosen(5):
        # ---- 59,000 bytes: an X at part 2's top moves the rest up the card; ^B, END, ^O
        HUGE = b''.join(b'%05d the quick brown fox jumps over it\n' % i for i in range(1, 3000))[:59000]
        h1 = cut1(HUGE, 0)
        want = HUGE[:h1] + b'X' + HUGE[h1:] + b'END'
        l2 = ln(HUGE, h1)
        st, t, rc, fl = session({'HUGE.TXT': HUGE}, [
            ('LTOS> ', b'NANO HUGE.TXT\r'), ('NANO 1.2', b'\x1f%d\r\x1bc' % l2),
            ('Line %d col 1,' % l2, b'X\x1b/END\x1bc'), ('col 4, bytes', b'\x13'), ('bytes to HUGE.TXT', b'\x11')],
            cap=30_000_000_000)
        e = []
        if st != 'stop' or rc: e.append('the end %s, fsck %d: %r' % (st, rc, t[-300:]))
        if fl.get('HUGE.TXT') != want: e.append('HUGE.TXT: ' + diff(fl.get('HUGE.TXT'), want))
        report('HUGE.TXT (59,000 bytes): ^_ to part 2\'s first line, X there (the rest moves up the card), ^B, END, ^O: '
               'the Mac reads the model\'s %d bytes, fsck clean' % len(want), e)

    if chosen(6):
        # ---- NANO alone: the name asked for; CR LF read as LF; ^X N leaves a file as it was
        st, t, rc, fl = session({'CRLF.TXT': b'one\r\ntwo\r\n'}, [
            ('LTOS> ', b'NANO\r'), ('File name: ', b'note.txt\r'), ('NANO 1.2', b'Hello there\x13'),
            ('bytes to NOTE.TXT', b'\x11'),
            ('LTOS> ', b'NANO CRLF.TXT\r'), ('NANO 1.2', b'\x1b[B\x05!\x1bc'), ('Line 2 col 5,', b'\x13'),
            ('bytes to CRLF.TXT', b'\x11'),
            ('LTOS> ', b'NANO NOTE.TXT\r'), ('NANO 1.2', b'more\x11'), ('Save the changes?', b'n')])
        e = []
        if st != 'stop' or rc: e.append('the end %s, fsck %d: %r' % (st, rc, t[-300:]))
        if fl.get('NOTE.TXT') != b'Hello there': e.append('NOTE.TXT %r (files %r)' % (fl.get('NOTE.TXT'), sorted(fl)))
        if fl.get('CRLF.TXT') != b'one\ntwo!\n': e.append('CRLF.TXT %r' % fl.get('CRLF.TXT'))
        report('NANO alone: "File name:" note.txt, "Hello there", ^O: NOTE.TXT; CRLF.TXT (CR LF) Down End "!" ^O: '
               'LF line ends; NANO NOTE.TXT, a change, ^X N: as it was; fsck clean', e)

    if chosen(7):
        # ---- a long line shown whole (wrapped on the screen), Down by screen rows, the mark: cut, paste, copy
        LONGL = b''.join(b'w%03d ' % i for i in range(1, 41))        # 200 characters: rows of 75 (15 words) each
        DOC = b'abcdefghij\n' + LONGL + b'\nend\n'
        want = b'defghijabc\n' + LONGL + b'\nend\nend'
        st, t, rc, fl = session({'LONG.TXT': DOC}, [
            ('LTOS> ', b'NANO LONG.TXT\r'), ('NANO 1.2', b'\x0b'), ('Press a key.', b'x\x1b[B\x1b[B\x1bc'),
            ('Line 2 col 76,', b'\x14\x1e\x1b[1;2C\x1b[1;2C\x1b[1;2C\x18\x05\x15\x1bc'),
            ('Line 1 col 11,', b'\x1b/\x1b[A\x1ba\x1b[C\x1b[C\x1b[C\x1b6\x1b/\x15\x13'),
            ('bytes to LONG.TXT', b'\x11')])
        e = []
        if st != 'stop' or rc: e.append('the end %s, fsck %d: %r' % (st, rc, t[-300:]))
        if 'w040' not in t or 'w016' not in t: e.append('the long line not all on the screen')
        if 'every key' not in t or 'begin marking: then move' not in t: e.append('no key chart at ^K')
        if fl.get('LONG.TXT') != want: e.append('LONG.TXT %r' % fl.get('LONG.TXT'))
        report('^K: the key chart; a 200-character line shown whole (wrapped); Down Down: its second row (col 76); ^^ Shift-Right x3 ^X: '
               '"abc" cut, ^E ^U: pasted at the line\'s end; Alt-/ Up Alt-A Right x3 Alt-6: "end" copied, Alt-/ ^U, ^S: the '
               'Mac reads the model\'s text, fsck clean', e)

    if chosen(8):
        # ---- curly quotes and dashes (UTF-8 E2 80 xx): one ASCII character each
        Q = ('It\u2019s \u2018one\u2019 and \u201ctwo\u201d \u2013 a dash \u2014 caf\u00e9.\nline two\n').encode()
        A = b'It\'s \'one\' and "two" - a dash - caf\xc3\xa9.\nline two\n'
        st, t, rc, fl = session({'Q.TXT': Q}, [('LTOS> ', b'NANO Q.TXT\r'), ('NANO 1.2', b'\x11')])
        e = []
        if st != 'stop' or rc: e.append('the end %s, fsck %d: %r' % (st, rc, t[-300:]))
        if 'It\'s \'one\' and "two" - a dash - caf??.' not in t: e.append('the screen: %r' % t[t.find('It'):][:60])
        if fl.get('Q.TXT') != Q: e.append('^X, no change: Q.TXT %r' % fl.get('Q.TXT'))
        st, t, rc, fl = session({'Q.TXT': Q}, [('LTOS> ', b'NANO Q.TXT\r'), ('NANO 1.2', b'X\x13'),
                                               ('bytes to Q.TXT', b'\x11')])
        if st != 'stop' or rc: e.append('the end %s, fsck %d: %r' % (st, rc, t[-300:]))
        if fl.get('Q.TXT') != b'X' + A: e.append('X, ^O: Q.TXT %r' % fl.get('Q.TXT'))
        report('curly quotes and dashes from the Mac shown as \' " - (not ???), the e-acute as before; ^X: the file as it '
               'was; X, ^O: saved in plain ASCII (the e-acute kept), fsck clean', e)

    if chosen(9):
        # ---- /CFG/NANO.CFG: the last file offered at "File name"; Enter opens it; written only on a change
        st, t, rc, fl = session({'CFG/': b'', 'DOCS/A.TXT': b'alpha\n'}, [
            ('LTOS> ', b'CD /DOCS\r'), ('/DOCS> ', b'NANO A.TXT\r'), ('NANO 1.2', b'\x11'),
            ('/DOCS> ', b'CD /\r'), ('LTOS> ', b'NANO\r'), ('File name (Enter: /DOCS/A.TXT): ', b'\r'),
            ('alpha', b'!\x13'), ('bytes to A.TXT', b'\x11'),
            ('LTOS> ', b'NANO NOTE.TXT\r'), ('NANO 1.2', b'Hi\x13'), ('bytes to NOTE.TXT', b'\x11'),
            ('LTOS> ', b'NANO\r'), ('File name (Enter: /NOTE.TXT): ', b'\x03')])
        e = []
        if st != 'stop' or rc: e.append('the end %s, fsck %d: %r' % (st, rc, t[-300:]))
        if fl.get('DOCS/A.TXT') != b'!alpha\n': e.append('DOCS/A.TXT %r' % fl.get('DOCS/A.TXT'))
        if fl.get('CFG/NANO.CFG') != b'LAST=/NOTE.TXT\n': e.append('CFG/NANO.CFG %r' % fl.get('CFG/NANO.CFG'))
        st, t, rc, fl = session({'DOCS/A.TXT': b'alpha\n'}, [            # no /CFG: as before, nothing written
            ('LTOS> ', b'NANO /DOCS/A.TXT\r'), ('NANO 1.2', b'\x11'), ('LTOS> ', b'NANO\r'), ('File name: ', b'\x03')])
        if st != 'stop' or rc: e.append('no /CFG: the end %s, fsck %d: %r' % (st, rc, t[-300:]))
        if any(k.startswith('CFG') for k in fl): e.append('no /CFG: %r' % sorted(fl))
        report('NANO.CFG: NANO A.TXT in /DOCS, then NANO in the root offers /DOCS/A.TXT, Enter opens it; NANO NOTE.TXT '
               'makes it LAST=/NOTE.TXT; no /CFG folder: "File name:" as before, nothing written; fsck clean', e)

    if chosen(10):
        # ---- NANO.CFG's settings: TAB=8, INDENT=1, LINES=CRLF (other lines kept when LAST= is written)
        cfg = b'TAB=8\nINDENT=1\nLINES=CRLF\nLAST=/OLD.TXT\n'
        big = b''.join(b'line %05d of a file in more than one part\n' % i for i in range(300))     # 12,900 bytes
        st, t, rc, fl = session({'CFG/NANO.CFG': cfg, 'LF.TXT': b'one\ntwo\n', 'BIG.TXT': big}, [
            ('LTOS> ', b'NANO T.TXT\r'), ('NANO 1.2', b'  x\ry\tz\x13'), ('bytes to T.TXT', b'\x11'),
            ('LTOS> ', b'NANO LF.TXT\r'), ('NANO 1.2', b'\x1b/!\x13'), ('bytes to LF.TXT', b'\x11'),
            ('LTOS> ', b'NANO BIG.TXT\r'), ('NANO 1.2', b'\x1b/X\x13'), ('bytes to BIG.TXT', b'\x11')])
        e = []
        if st != 'stop' or rc: e.append('the end %s, fsck %d: %r' % (st, rc, t[-300:]))
        if fl.get('T.TXT') != b'  x\r\n  y     z': e.append('T.TXT %r' % fl.get('T.TXT'))
        if fl.get('LF.TXT') != b'one\r\ntwo\r\n!': e.append('LF.TXT %r' % fl.get('LF.TXT'))
        b2 = fl.get('BIG.TXT') or b''
        if b2.replace(b'\r\n', b'\n') != big + b'X' or b'\r\n' not in b2: e.append('BIG.TXT %d bytes: %r' % (len(b2), b2[-80:]))
        if fl.get('CFG/NANO.CFG') != b'LAST=/BIG.TXT\nTAB=8\nINDENT=1\nLINES=CRLF\n':
            e.append('CFG/NANO.CFG %r' % fl.get('CFG/NANO.CFG'))
        report('NANO.CFG TAB=8 INDENT=1 LINES=CRLF: "  x" Enter "y" Tab "z": "  x" CR LF "  y     z"; LF.TXT written CR LF; '
               'BIG.TXT (12,900 bytes, parts) ^B X ^O: the same text with CR LF where written, fsck clean; LAST= first, '
               'the other lines kept', e)

    if chosen(11):
        # ---- NANO +n name: opens at line n (^_ n Enter put in the key ring at the start)
        st, t, rc, fl = session({'BIG.TXT': BIG, 'DOCS/A.TXT': b'one\ntwo\nthree\n'}, [
            ('LTOS> ', b'NANO +300 BIG.TXT\r'), ('NANO 1.2', b'\x1bc'),
            (where(300, 1, s300, cut1(BIG, s300), N), b'\x11'),
            ('LTOS> ', b'NANO   +3   /DOCS/A.TXT\r'), ('NANO 1.2', b'\x1bc'),
            (where(3, 1, 0, 14, 14), b'X\x13'), ('bytes to', b'\x11')])
        e = []
        if st != 'stop' or rc: e.append('the end %s, fsck %d: %r' % (st, rc, t[-400:]))
        if fl.get('BIG.TXT') != BIG: e.append('BIG.TXT changed')
        if fl.get('DOCS/A.TXT') != b'one\ntwo\nXthree\n': e.append('DOCS/A.TXT %r' % fl.get('DOCS/A.TXT'))
        report('NANO +300 BIG.TXT: ^C line 300 (its part read); NANO +3 /DOCS/A.TXT (spaces, a path): X typed at line 3', e)

    if chosen(12):
        # ---- C mode (.C .SC .ASM .H): Enter keeps the indent, 4 more after '{'; '}' first on a line: 4 off
        keys = b'void f() {\rif (a) {\rb;\r}\rc;\r}\r'
        cmode = b'void f() {\n    if (a) {\n        b;\n    }\n    c;\n}\n'
        flat = b'void f() {\nif (a) {\nb;\n}\nc;\n}\n'
        def run(cfg, names):
            files = {'CFG/NANO.CFG': cfg} if cfg else {'CFG/': b''}
            steps = []
            for nm in names: steps += [('LTOS> ', b'NANO ' + nm.encode() + b'\r'), ('NANO 1.2', keys + b'\x13'), ('bytes to', b'\x11')]
            return session(files, steps)
        e = []
        st, t, rc, fl = run(None, ['T.C', 'T.SC', 'T.TXT'])
        if st != 'stop' or rc: e.append('the end %s, fsck %d: %r' % (st, rc, t[-400:]))
        for nm, w in (('T.C', cmode), ('T.SC', cmode), ('T.TXT', flat)):
            if fl.get(nm) != w: e.append('%s %r' % (nm, fl.get(nm)))
        st, t, rc, fl = run(b'CMODE=0\n', ['U.C'])
        if st != 'stop' or rc: e.append('CMODE=0: the end %s, fsck %d: %r' % (st, rc, t[-400:]))
        if fl.get('U.C') != flat: e.append('CMODE=0: U.C %r' % fl.get('U.C'))
        report('C mode: T.C and T.SC laid out as typed (indent kept, +4 after {, } back 4); T.TXT as typed; '
               'NANO.CFG CMODE=0: U.C as typed; fsck clean', e)

    if chosen(13):
        # ---- the keys all LTOS's apps share (2026-12-30): ^B marks, ^C ^X ^V, the whole line with no mark, ^T ^T, ^G, ^F, Esc stays, ^O
        L = [b'line %02d\n' % i for i in range(1, 21)]
        A = b''.join(L)
        st, t, rc, fl = session({'A.TXT': A, 'B.TXT': b'second\n'}, [
            ('LTOS> ', b'NANO A.TXT\r'), ('NANO 1.2', b'\x1b'), ('^Q leaves', b'\x02\x1b[C\x1b[C\x1b'),        # Esc: never leaves; the mark dropped
            ('Line 1  Col 3 ', b'\x14\x03'), ('Copied', b'\x07' b'3\r\x16'),                                # ^T: the top; ^C: line 1 copied, pasted above line 3
            ('Line 4  Col 1 ', b'\x14\x18' b'\x07' b'3\r\x18\x18\x16\x16\x14\x14'),                     # line 1 cut; the copy back; ^X ^X: 2 lines; ^T ^T: the end
            ('Line 23  Col 1 ', b'\x06line 05\r'), ('Search wrapped', b'\x11'), ('Save the changes?', b'\x1b'), ('Line ', b'\x0f'), ('Open: ', b'\x1b'), ('Line ', b'\x0f'), ('Open: ', b'B.TXT\r'),
            ('Save the changes?', b'y'), ('NANO 1.2', b'\x05!\x13'), ('bytes to B.TXT', b'\x11')])
        e = []
        # the model of the same keys
        m = L[:]; m = m[:2] + [L[0]] + m[2:]; m = m[1:]; clip = m[2:4]; m = m[:2] + clip + clip + m[4:]
        if st != 'stop' or rc: e.append('the end %s, fsck %d: %r' % (st, rc, t[-500:]))
        if fl.get('A.TXT') != b''.join(m): e.append('A.TXT %r, want %r' % (fl.get('A.TXT'), b''.join(m)))
        if fl.get('B.TXT') != b'second!\n': e.append('B.TXT (^O) %r' % fl.get('B.TXT'))
        # a marked piece: ^B, move, ^C ^V; ^B, move, ^X, ^V ^V; ^C with a mark leaves the text and "Modified" alone
        st, t, rc, fl = session({'A.TXT': A}, [
            ('LTOS> ', b'NANO A.TXT\r'), ('NANO 1.2', b'\x02\x1b[C\x1b[C\x1b[C\x1b[C\x03'), ('Copied', b'\x05\x16'),
            ('Col 12 ', b'\x0e\x01\x02\x05\x18'), ('Line 2  Col 1 ', b'\x16\x16\x13'), ('bytes to A.TXT', b'\x03'), ('Copied', b'\x11')])
        if st != 'stop' or rc: e.append('marks: the end %s, fsck %d: %r' % (st, rc, t[-500:]))
        w = b'line 01line\n' + b'line 02line 02\n' + b''.join(L[2:])
        if fl.get('A.TXT') != w: e.append('marks: A.TXT %r' % (fl.get('A.TXT') or b'')[:60])
        report('the shared keys: Esc drops the mark and never leaves; ^C ^X with nothing marked: the line; ^V; ^T ^T the end; ^G ^F; ^Q Esc; '
               '^O Esc, ^O B.TXT (Y: saved, then B.TXT open); ^B ... ^C, ^B ... ^X, ^V ^V; ^C alone changes nothing', e)

    print('\nLTOS + NANO: %s' % ('ALL PASS' if ok else 'FAIL'))
    return ok


if __name__ == '__main__':
    sys.exit(0 if main() else 1)
