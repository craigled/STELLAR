# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""IDE.PRG on the web Elf2K under Node (websteps.cjs: keys typed when a text has come), in a folder /PROJ of a
card made on the Mac:

 1. IDE HELLO.C: the list (HELLO.C chosen, RPN.MK, GUESS.SC, OLD.BAS); ^B builds (CC + ASM): FAILED, "HELLO.C
    line 3" and CC's words; ^J: NANO at line 3, ^K cuts the bad line, ^O ^X: back in IDE; ^B: worked; ^R: HELLO
    runs ("hi") and a key comes back; Enter on OLD.BAS: not text, said; ^A NEW.C: NANO makes it, IDE comes back
    on it; ^X: the prompt, FSCK clean.
 2. A MAKEFILE project (/MK): ^B runs MAKE -o /_IDE.OUT: FAILED at P.C line 2; ^O shows the output (MAKE's
    command, CC's words); IDE.CFG RUN=P: ^R after a good build runs P.
 3. GUESS.SC with a mistake: ^B (SC) FAILED, "GUESS.SC line 2".
 ...
 8. The order (/SORT: a MAKEFILE and 25 .C files, dated over 5 days): by name, the MAKEFILE first, "8 more
    below"; PgDn: "1 more above", "7 more below"; ^S: newest first, the file chosen still chosen; ^X and IDE
    again: still newest first; /BIG (98 files): End - "IDE lists 96 files at most".

 9. GOOD.SC (Tiny Stellar C) with no mistake: ^B worked, GOOD.STL is tsc.py's byte for byte, the only new file;
    "Saved: GOOD.STL", "Size:  n bytes of code, n of data". (1 and 2: the same rows for a .PRG: its real size, its
    addresses.)

11. After ^B worked, "Move X.PRG to /BIN ...? (Y/N)": Y moves it ("is in /BIN now") and it runs from another folder;
    built again: "/BIN has a X.PRG already": N leaves both, Y replaces it; after a failed build and ^D: not asked.
    STD.LIB's exit(n), CC and ASM on the card: $? in a script is n, nothing after it runs.
12. The same for an .STL, a program in parts (its .OVL files to /LIB, old ones replaced, it runs from the root), one
    whose /BIN copy is protected (said, not asked), and in /BIN itself (not asked).

13. ^K, compile all, in /ALL (good and bad .C, .SC and .ASM files, and others): Enter: each compiled in turn, one that
    fails does not stop the rest, "Compiled: 3, failed: 3 ..." on row 22, Build: the first mistake, ^J goes to it; ".sc": those
    alone; "c": all right; CC's own .ASM not assembled twice; a wrong word, Esc and a folder with none said; and 96 files.

14. The file just saved stays in the list: NANO's save moves it to the folder's end. /MANY (60 files, IDE's list once took the
    first 48 only): edited, saved, still there and chosen, there after ^X and IDE; /MORE (98): there when IDE comes back.

    python3 LTOS/verify_ide.py [-v] [scenario numbers]
"""
import json, os, re, shutil, subprocess, sys, tempfile, glob
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import verify_phase0 as V
import verify_phase1 as P1
import verify_phase2 as P2
import build

HELLO = b'void main() {\n    print("hi\\r\\n");\n    oops;\n}\n'
GOOD = b'u16 n;\nvoid main() {\n    n = 6 * 7;\n    printu(n);\n}\n'
GUESS = b'void main() {\n    u16 = 3;\n}\n'
P_BAD = b'void main() {\n    nope;\n    print("P ran\\r\\n");\n}\n'
MKF = b'P.PRG: P.C\n\tCC P\n\tASM P\n'
PARTC = b'''u16 n;
overlay 1 u16 sq(u16 x) { return x * x; }
overlay 3 void say(u16 x) { printu(x); print("p "); }
void main() {
    n = sq(3);
    say(n);
}
'''
MESSY = b'u16 n;\nu16 sq(u16 x) {\nreturn x * x;\n   }\nvoid main() {\n  n = sq(3);\nprintu(n);   \n}\n'
TIDY = b'u16 n;\nu16 sq(u16 x) {\n    return x * x;\n}\nvoid main() {\n    n = sq(3);\n    printu(n);\n}\n'
PROGS = ('ltide', 'enano', 'cc', 'asm', 'sc', 'make', 'sh', 'echo', 'type', 'fsck', 'cd', 'attach', 'cfmt', 'dbg', 'dbgp', 'mv', 'rm', 'protect')


def steps(img, st, keep=True, clock=None, times=False, **more):    # times: also when each step's text had come (cycles)
    node = shutil.which('node') or sorted(glob.glob(os.path.expanduser('~/.nvm/versions/node/*/bin/node')))[-1]
    d = tempfile.mkdtemp()
    a, b = os.path.join(d, 'in.img'), os.path.join(d, 'out.img')
    open(a, 'wb').write(img)
    r = subprocess.run([node, os.path.join(HERE, 'websteps.cjs'), a, b if keep else ''],
                       input=json.dumps([[w, k.decode('latin-1') if isinstance(k, bytes) else k] + ([s] if s else [])
                                         for w, k, s in [(x + (None,))[:3] for x in st]]),
                       capture_output=True, text=True, env=dict(os.environ, **({'WEBSTEPS_CLOCK': clock} if clock else {}), **more))
    if r.returncode: raise SystemExit(r.stderr)
    got = json.loads(r.stdout)
    if got.get('cpu') and '-v' in sys.argv:
        c = got['cpu']; print('stuck: P=%d X=%d idle=%s %s' % (c['P'], c['X'], c['idle'], ' '.join('R%X=%04X' % (i, v) for i, v in enumerate(c['R']))))
    out = open(b, 'rb').read() if keep else None
    shutil.rmtree(d)
    text = got['text'].replace('Starting up...', '')              # (left by a step IDE's screen was drawn over: startup.inc)
    return (text, got['stuck'], out) + ((got['at'],) if times else ())


def plain(t):
    return re.sub(r'\x1b\[[0-9;?]*[A-Za-z]', ' ', t)


def saved_prg(t, name, prg):
    """The rows 6 and 7 of a build that worked: Saved: NAME, Size: the file's bytes and its addresses."""
    if not prg: return ['no %s' % name]
    lo, n = prg[0] << 8 | prg[1], prg[2] << 8 | prg[3]
    want = '\x1b[6;42HSaved: %s\x1b[7;42HSize:  %d bytes, $%04X-$%04X\x1b' % (name, len(prg), lo - 6, lo + n - 1)
    return [] if want in t else ['not shown: %r; got %r' % (want, re.findall(r'Saved[^\r]{0,90}', t))]


def main():
    v = '-v' in sys.argv
    pick = [int(x) for x in sys.argv[1:] if x.isdigit()]
    chosen = lambda k: not pick or k in pick
    ok = True
    def report(label, e):
        nonlocal ok
        print('%s: %s' % (label, 'OK' if not e else 'FAIL')); [print('    ' + x) for x in e[:12]]; ok &= not e

    kimg, _ = build.kernel()
    mem, _, _ = build.build(kimg)
    n = 16384
    cf, e2k, st = P1.installed(mem, n)
    def put(m):
        for f in ('BIN', 'LIB', 'PROJ', 'MK', 'DB', 'GF/SUB'): os.makedirs(os.path.join(m, f), exist_ok=True)
        for f, d in (('GF/X.C', HELLO), ('GF/X.ASM', b'; CC made it\n'), ('GF/Y.ASM', b'; my own\n'), ('GF/SUB/S.C', HELLO)):
            open(os.path.join(m, f), 'wb').write(d)
        import verify_dbg
        open(os.path.join(m, 'DB', 'G.C'), 'w').write(verify_dbg.G_C)
        for p in PROGS:
            nm = {'ltide': 'IDE', 'enano': 'NANO'}.get(p, p.upper())
            open(os.path.join(m, 'BIN', nm + '.PRG'), 'wb').write(build.prg(p))
        open(os.path.join(m, 'LIB', 'NANO.OVL'), 'wb').write(build.enano_ovl())
        open(os.path.join(m, 'LIB', 'CC.LIB'), 'wb').write(open(os.path.join(HERE, 'cc.lib'), 'rb').read())
        open(os.path.join(m, 'LIB', 'CC1.OVL'), 'wb').write(build.cc_ovl())      # (CC's end part)
        for f, d in (('MESSY.C', MESSY), ('HELLO.C', HELLO), ('GUESS.SC', GUESS), ('RPN.MK', b'X: Y\n'), ('OLD.BAS', b'\x01\x02'),
                     ('NOTES.TXT', b'not listed\n')):
            open(os.path.join(m, 'PROJ', f), 'wb').write(d)
        for f, d in (('MAKEFILE', MKF), ('P.C', P_BAD), ('IDE.CFG', b'# IDE\nRUN=P\n')):
            open(os.path.join(m, 'MK', f), 'wb').write(d)
    img, _ = P2.mac(V.image(cf, n), put)

    def files(img, names):
        got = {}
        def rd(m):
            for x in names:
                p = os.path.join(m, x)
                got[x] = open(p, 'rb').read() if os.path.exists(p) else None
        P2.mac(img, rd)
        return got

    if chosen(1):
        t, stuck, out = steps(img, [
            ('LTOS> ', 'CD PROJ\r'), ('/PROJ> ', 'IDE HELLO.C\r'),
            ('Quit', '\x02'),                                   # ^B: CC fails
            ('FAILED', ''), ('Quit', '\x0a'),                     # ^J: NANO at line 3
            ('NANO 1.1', '\x03'), ('Line 3', '\x0b\x0f'),        # ^C (where), ^K the line, ^O
            ('bytes to', '\x18'),                                 # ^X: IDE again
            ('Quit', '\x02'), ('worked', ''), ('Quit', '\x12'),   # ^B: it builds; ^R: HELLO runs
            ('a key to go back', ' '), ('Quit', '\x18'),         # ^X; IDE OLD.BAS: Enter on it
            ('/PROJ> ', 'IDE OLD.BAS\r'), ('Quit', '\r'),
            ('own form', '\x01'), ('New file', 'NEW.C\r'),            # ^A NEW.C: NANO, then back
            ('NANO 1.1', 'int x;\x0f'), ('bytes to', '\x18'),
            ('Quit', '\x18'), ('/PROJ> ', 'FSCK\r'), ('/PROJ> ', '')])
        p = plain(t)
        if v: print(p[-6000:])
        e = []
        if stuck: e.append('stuck at %r: %r' % (stuck, p[-800:]))
        for w in ('HELLO.C', 'GUESS.SC', 'RPN.MK', 'OLD.BAS', 'HELLO.C line 3:', 'own form', 'FAILED', 'worked', 'hi',
                  'No problems found.'):
            if w not in p: e.append('%r not shown' % w)
        if 'NOTES.TXT' in p: e.append('NOTES.TXT listed')
        got = files(out, ['PROJ/HELLO.C', 'PROJ/HELLO.PRG', 'PROJ/NEW.C', '_IDE.SH', '_IDE.DAT', '_IDE.OUT'])
        if v: print(got['_IDE.SH'], got['_IDE.OUT'])
        if got['PROJ/HELLO.C'] != HELLO.replace(b'    oops;\n', b''): e.append('HELLO.C: %r' % got['PROJ/HELLO.C'])
        if not got['PROJ/HELLO.PRG']: e.append('no HELLO.PRG')
        if e: e.append('/_IDE.SH %r' % got['_IDE.SH'])
        if got['PROJ/NEW.C'] != b'int x;': e.append('NEW.C: %r' % got['PROJ/NEW.C'])
        if got['_IDE.DAT'] is None or len(got['_IDE.DAT']) != 197: e.append('/_IDE.DAT: %r' % got['_IDE.DAT'])
        e += saved_prg(t, 'HELLO.PRG', got['PROJ/HELLO.PRG'])
        bld = [x.replace('\r', '') for x in re.findall(r'IDE: building[^\n]*\n(.*?)\.*\x1b', t, re.S)]   # the steps, as they start (less ASM's own dots)
        if bld != ['CC HELLO ...\n', 'CC HELLO ...\nASM HELLO ...\n']: e.append('the steps shown: %r' % bld)
        fl, wk = p[:p.find('worked')], p[p.find('worked'):]          # the build's time: only when it worked
        m = re.search(r'Time: +(\d+) seconds?', wk)
        if 'Time:' in fl: e.append('a time shown for the failed build')
        if not m or int(m.group(1)) > 600: e.append('no build time under Build: worked (%r)' % wk[:300])
        report('IDE HELLO.C: ^B FAILED at HELLO.C line 3 (no time), ^J NANO there, fixed; ^B worked, its time shown; ^R ran it; ^A NEW.C; '
               '^X; FSCK clean', e)

    if chosen(2):
        t, stuck, out = steps(img, [
            ('LTOS> ', 'CD MK\r'), ('/MK> ', 'IDE\r'),
            ('Quit', '\x02'), ('FAILED', ''), ('Quit', '\x0f'),     # ^B: MAKE fails; ^O: the output
            ('a key to go back', ' '), ('Quit', '\x0a'),           # ^J: NANO at P.C line 2
            ('NANO 1.1', '\x03'), ('Line 2', '\x0b\x0f'), ('bytes to', '\x18'),
            ('Quit', '\x02'), ('worked', ''), ('Quit', '\x12'),     # ^B, then ^R: RUN=P
            ('a key to go back', ' '), ('Quit', '\x18'), ('/MK> ', '')])
        p = plain(t)
        if v: print(p[-6000:])
        e = []
        if stuck: e.append('stuck at %r: %r' % (stuck, p[-800:]))
        for w in ('(MAKEFILE)', 'P.C line 2:', 'IDE build', 'P ran', 'worked'):
            if w not in p: e.append('%r not shown' % w)
        got = files(out, ['_IDE.OUT', 'MK/P.PRG'])
        e += saved_prg(t, 'P.PRG', got['MK/P.PRG'])
        bld = [x.replace('\r', '') for x in re.findall(r'IDE: building[^\n]*\n(.*?)\.*\x1b', t, re.S)]
        if bld != ['CC P ...\n', 'CC P ...\nASM P ...\n']: e.append('the steps shown: %r' % bld)
        o = (got['_IDE.OUT'] or b'').decode('latin-1')
        if 'ASM P' not in o: e.append('/_IDE.OUT: %r' % o)
        report('a MAKEFILE: ^B MAKE -o, FAILED at P.C line 2; ^O the output; ^J, fixed; ^B worked; ^R RUN=P', e)

    if chosen(3):
        t, stuck, out = steps(img, [
            ('LTOS> ', 'CD PROJ\r'), ('/PROJ> ', 'IDE GUESS.SC\r'),
            ('Quit', '\x02'), ('FAILED', ''), ('Quit', '\x18'), ('/PROJ> ', '')])
        p = plain(t)
        if v: print(p[-3000:])
        e = []
        if stuck: e.append('stuck at %r: %r' % (stuck, p[-800:]))
        if 'GUESS.SC line 2:' not in p: e.append('no "GUESS.SC line 2:"')
        report('GUESS.SC: ^B (SC) FAILED at GUESS.SC line 2', e)

    if chosen(4):
        t, stuck, out = steps(img, [
            ('LTOS> ', 'CD PROJ\r'), ('/PROJ> ', 'IDE MESSY.C\r'),
            ('Quit', '\x06'), ('a key to go back', ' '),         # ^F: CFMT -w
            ('Quit', '\x14'), ('Back', '\x0e\r'),                # ^T: the functions; Down, Enter
            ('NANO 1.1', '\x03'), ('Line 5', '\x18'),
            ('Quit', '\x18'), ('/PROJ> ', '')])
        p = plain(t)
        if v: print(p[-4000:])
        e = []
        if stuck: e.append('stuck at %r: %r' % (stuck, p[-800:]))
        for w in ('MESSY.C laid out: 8 lines.', 'the functions in MESSY.C', '2  u16 sq(u16 x) {', '5  void main() {'):
            if w not in p: e.append('%r not shown' % w)
        got = files(out, ['PROJ/MESSY.C', '_IDE.SH'])
        if v: print(got['_IDE.SH'])
        if got['PROJ/MESSY.C'] != TIDY: e.append('MESSY.C: %r' % got['PROJ/MESSY.C'])
        report('^F: CFMT -w lays MESSY.C out; ^T: its functions (lines 2, 5), Down Enter: NANO at line 5', e)

    if chosen(5):
        t, stuck, out = steps(img, [
            ('LTOS> ', 'CD DB\r'), ('/DB> ', 'IDE G.C\r'),
            ('Quit', '\x04'), ('stop at line', '15\r'),             # ^D 15: CC -g, ASM, DBG -i -b 15 G
            ('dbg> ', 'p stk\r'), ('dbg> ', 'b\r'), ('dbg> ', 'd\r'), ('dbg> ', 'g\r'),
            ('a key to go back', ' '),                             # it ended (K_MAIN): back to IDE
            ('Quit', '\x04'), ('stop at line', '\r'),               # ^D Enter: at main(); q: back to IDE
            ('dbg> ', 'q\r'), ('a key to go back', ' '),
            ('Quit', '\x14'), ('Back', '\x1b'), ('Quit', '\x18'),  # (IDE as before)
            ('/DB> ', 'G\r'), ('/DB> ', 'FSCK\r'), ('/DB> ', '')])   # K_MAIN as before: G ends at the prompt
        p = plain(t)
        if v: print(p[-5000:])
        e = []
        if stuck: e.append('stuck at %r: %r' % (stuck, p[-800:]))

        i = 0
        for w in ('IDE: building', 'CC -g G ...', 'ASM G ...', 'Line 15 (main)', 'stk = 0 0 0 0', 'Line 15 (main)', '5', 'a key to go back',
                  'Build: worked', 'Line 10 (main)', 'dbg> q', 'a key to go back', 'the functions in G.C', '/DB> G',
                  '5', '/DB> FSCK', 'No problems found.'):
            j = p.find(w, i)
            if j < 0: e.append('%r not shown (after %r)' % (w, p[max(0, i - 80):i])); break
            i = j + len(w)
        got = files(out, ['_IDE.SH', 'DB/G.PRG'])
        if v: print(got['_IDE.SH'])
        if b'CC -g G' not in (got['_IDE.SH'] or b'') or b'-d' not in got['_IDE.SH']: e.append('/_IDE.SH %r' % got['_IDE.SH'])
        report('^D: asks a line; CC -g + ASM, then DBG -i -b 15 G: stops at line 15; the end and q go back to IDE; '
               'G alone ends at the prompt (K_MAIN as before); FSCK clean', e)

    if chosen(6):
        t, stuck, out = steps(img, [
            ('LTOS> ', 'CD GF\r'), ('/GF> ', 'IDE\r'),
            ('Quit', '\x07'), ('Back', '\x0e\x0e\r'),             # ^G: / .. SUB - Down Down Enter: SUB
            ('Quit', '\x18'), ('/GF/SUB> ', 'IDE\r'),                # ^X: the prompt is in SUB too
            ('Quit', '\x07'), ('Back', '\x0e\r'),                   # ^G: .. - back in /GF
            ('Quit', '\x07'), ('Back', '\r'),                       # ^G: / - the root
            ('Quit', '\x07'), ('Back', '\x1b'),                     # ^G Esc: back, nothing changed
            ('Quit', '\x18'), ('LTOS> ', 'FSCK\r'), ('LTOS> ', '')])
        p = plain(t)
        if v: print(p[-6000:])
        e = []
        if stuck: e.append('stuck at %r: %r' % (stuck, p[-800:]))
        first = p[p.find('IDE  /GF'):p.find('the folders in')]
        if 'X.C' not in first or 'Y.ASM' not in first or 'X.ASM' in first: e.append('the list in /GF: %r' % first[:400])
        i = 0
        for w in ('the folders in /GF', '/', '..', 'SUB', 'IDE  /GF/SUB', 'S.C', '/GF/SUB> ', 'IDE  /GF/SUB',
                  'the folders in /GF/SUB', 'IDE  /GF ', 'the folders in /GF', 'IDE  / ', 'the folders in /',
                  'IDE  / ', 'LTOS> FSCK', 'No problems found.'):
            j = p.find(w, i)
            if j < 0: e.append('%r not shown (after %r)' % (w, p[max(0, i - 80):i])); break
            i = j + len(w)
        report('^G: the folders (/ .. SUB), Enter: IDE there and the prompt too; .., /, Esc; X.ASM (from X.C) '
               'not listed, Y.ASM listed; FSCK clean', e)

    if chosen(7):
        e, secs = [], []
        for clock in ('10:20:00', '23:59:58', '10:59:59'):                # the same build: across midnight, an hour
            t, stuck, out = steps(img, [('LTOS> ', 'CD PROJ\r'), ('/PROJ> ', 'IDE HELLO.C\r'), ('Quit', '\x02'),
                                         ('FAILED', ''), ('Quit', '\x18'), ('/PROJ> ', '')], keep=False, clock=clock)
            p = plain(t)
            if stuck: e.append('%s: stuck at %r' % (clock, stuck))
            if 'Time:' in p: e.append('%s: a time for a failed build' % clock)
        img2, _ = P2.mac(img, lambda m: open(os.path.join(m, 'PROJ', 'HELLO.C'), 'wb').write(HELLO.replace(b'    oops;\n', b'')))
        for clock in ('10:20:00', '23:59:58', '10:59:59'):
            t, stuck, out = steps(img2, [('LTOS> ', 'CD PROJ\r'), ('/PROJ> ', 'IDE HELLO.C\r'), ('Quit', '\x02'),
                                          ('worked', ''), ('Quit', '\x0c'), ('Quit', '\x18'), ('/PROJ> ', '')], keep=False, clock=clock)
            p = plain(t)
            m = re.findall(r'Time: +(\d+) seconds?', p)
            if stuck: e.append('%s: stuck at %r' % (clock, stuck))
            if len(m) < 2 or len(set(m)) != 1: e.append('%s: %r' % (clock, m))
            else: secs.append(int(m[0]))
        if v: print('seconds:', secs)
        if len(secs) == 3 and (max(secs) - min(secs) > 1 or not 3 <= secs[0] <= 600): e.append('times %r' % secs)
        report('the build\'s time (Elf2K seconds): the same from 10:20:00, across midnight and across an hour (%s); '
               'none for a failed build; ^L keeps it' % '/'.join(map(str, secs)), e)

    if chosen(8):
        import datetime
        perm = [12, 3, 25, 7, 18, 1, 22, 9, 14, 5, 20, 11, 2, 16, 8, 24, 6, 23, 10, 19, 4, 15, 21, 13, 17]  # F01's rank ...
        base = datetime.datetime(2026, 12, 1, 9, 0)
        def put8(m):
            os.makedirs(os.path.join(m, 'SORT'), exist_ok=True)
            os.makedirs(os.path.join(m, 'BIG'), exist_ok=True)
            open(os.path.join(m, 'SORT', 'MAKEFILE'), 'wb').write(b'X: Y\n')
            for i, r in enumerate(perm):                        # rank r: 5 hours a rank, over 5 days
                f = os.path.join(m, 'SORT', 'F%02d.C' % (i + 1))
                open(f, 'wb').write(b'int x;\n')
                t = (base + datetime.timedelta(hours=5 * r, minutes=2 * i)).timestamp()
                os.utime(f, (t, t))
            for i in range(98):
                open(os.path.join(m, 'BIG', 'B%02d.C' % (i + 1)), 'wb').write(b'int x;\n')
        img8, _ = P2.mac(img, put8)
        t, stuck, out = steps(img8, [
            ('LTOS> ', 'CD SORT\r'), ('/SORT> ', 'IDE\r'),
            ('Quit', '\x1b[6~'), ('more below', '\x13'),          # PgDn; ^S
            ('Quit', '\x18'), ('/SORT> ', 'IDE\r'),               # ^X, IDE again: the order kept
            ('Quit', '\x13'), ('Quit', '\x18'),                   # ^S: by name again
            ('/SORT> ', 'CD /BIG\r'), ('/BIG> ', 'IDE\r'), ('Quit', '\x1b[F'),   # End
            ('at most', '\x18'), ('/BIG> ', 'FSCK\r'), ('/BIG> ', '')])
        p = plain(t)
        if v: print(p[-9000:])
        e = []
        if stuck: e.append('stuck at %r: %r' % (stuck, p[-800:]))
        names = lambda seg: re.findall(r'(MAKEFILE|F\d\d\.C|B\d\d\.C)\s+\d+ bytes', seg)
        shots = [m.start() for m in re.finditer(r'IDE  /(SORT|BIG) ', p)]
        segs = [p[a:(shots[k + 1] if k + 1 < len(shots) else len(p))] for k, a in enumerate(shots)]
        byname = ['MAKEFILE'] + ['F%02d.C' % i for i in range(1, 26)]
        newest = ['MAKEFILE'] + ['F%02d.C' % (i + 1) for i in sorted(range(25), key=lambda i: -perm[i])]
        if len(segs) < 5: e.append('%d screens' % len(segs))
        else:
            s0, s1, s2, s3, s4 = segs[:5]
            if 'by name' not in s0[:60] or names(s0)[:18] != byname[:18]: e.append('by name: %r' % names(s0)[:18])
            if '8 more below (Down, PgDn)' not in s0: e.append('no "8 more below"')
            if '1 more above' not in s0 or '7 more below' not in s0: e.append('PgDn: no "1 more above" / "7 more below"')
            if 'newest first' not in s1[:60] or names(s1)[:18] != newest[:18]: e.append('newest first: %r' % names(s1)[:18])
            if '> F18.C' not in s1: e.append('F18.C (chosen by PgDn) not still chosen after ^S')
            if 'newest first' not in s2[:60]: e.append('IDE again: not newest first')
            if 'by name' not in s3[:60] or names(s3)[:18] != byname[:18]: e.append('^S again: %r' % names(s3)[:18])
            if '78 more below' not in s4 or 'IDE lists 96 files at most' not in s4: e.append('/BIG: %r' % s4[-400:])
            if names(s4)[:18] != ['B%02d.C' % i for i in range(1, 19)]: e.append('/BIG order %r' % names(s4)[:18])
        if 'No problems found.' not in p: e.append('FSCK')
        report('the order: by name (MAKEFILE first), "N more below/above", PgDn; ^S newest first, the file kept '
               'chosen, kept for next time; 98 files: "96 at most"; FSCK clean', e)

    if chosen(9):
        sys.path.insert(0, os.path.join(HERE, '..', 'SC'))
        import tsc
        img9, _ = P2.mac(img, lambda m: (os.makedirs(os.path.join(m, 'SCP')),
                                         open(os.path.join(m, 'SCP', 'GOOD.SC'), 'wb').write(GOOD)))
        t, stuck, out = steps(img9, [
            ('LTOS> ', 'CD SCP\r'), ('/SCP> ', 'IDE GOOD.SC\r'), ('Quit', '\x02'), ('worked', ''),
            ('Quit', '\x18'), ('/SCP> ', 'DIR\r'), ('/SCP> ', 'FSCK\r'), ('/SCP> ', '')])
        p = plain(t)
        if v: print(p[-5000:])
        e = []
        if stuck: e.append('stuck at %r: %r' % (stuck, p[-800:]))
        names = []
        P2.mac(out, lambda m: names.extend(sorted(x for x in os.listdir(os.path.join(m, 'SCP')) if not x.startswith('.'))))
        got = files(out, ['SCP/GOOD.STL', '_IDE.OUT'])
        print('    the folder after ^B: %s; SC said %r' % (' '.join(names), got['_IDE.OUT']))
        if names != ['GOOD.SC', 'GOOD.STL']: e.append('the folder: %r' % names)
        if got['SCP/GOOD.STL'] != tsc.compile_text(GOOD.decode()): e.append('GOOD.STL is not tsc.py\'s')
        if not re.search(r'\x1b\[6;42HSaved: GOOD\.STL\x1b\[7;42HSize:  \d+ bytes of code, \d+ of data\x1b', t):
            e.append('Saved:/Size: %r' % re.findall(r'Saved[^\r]{0,90}', t))
        if not re.search(r'IDE: building[^\n]*\nSC GOOD \.\.\.\r?\n\x1b', t): e.append('"SC GOOD ..." not shown')
        if 'No problems found.' not in p: e.append('FSCK')
        report('GOOD.SC: ^B (SC) worked: GOOD.STL is tsc.py\'s byte for byte; its Saved: and Size: rows; FSCK clean', e)

    if chosen(10):
        def putp(m):
            os.makedirs(os.path.join(m, 'PRT')); os.makedirs(os.path.join(m, 'LIB'), exist_ok=True)
            open(os.path.join(m, 'LIB', 'OVL.LIB'), 'wb').write(build.ovl_lib())
            open(os.path.join(m, 'PRT', 'BG.C'), 'wb').write(PARTC)
            open(os.path.join(m, 'PRT', 'S.C'), 'wb').write(b'void main() { print("s"); }\n')
        imga, _ = P2.mac(img, putp)
        t, stuck, out = steps(imga, [
            ('LTOS> ', 'CD PRT\r'), ('/PRT> ', 'IDE BG.C\r'), ('Quit', '\x02'), ('worked', ''),
            ('Quit', '\x0c'), ('Quit', '\x04'), ('Esc: no', '6\r'), ('dbg> ', 'g\r'), ('IDE', ' '),
            ('Quit', '\x18'), ('/PRT> ', 'IDE S.C\r'), ('Quit', '\x02'), ('worked', ''), ('Quit', '\x18'),
            ('/PRT> ', 'FSCK\r'), ('/PRT> ', '')])
        p = plain(t)
        if v: print(p[-6000:])
        e = ['stuck at %r: %r' % (stuck, p[-800:])] if stuck else []
        got = files(out, ['PRT/BG.PRG', 'PRT/BG1.OVL', 'PRT/BG3.OVL', '_IDE.OUT'])
        sys.path[:0] = [os.path.join(HERE, '..', 'SC')]
        import tsn, asmparts
        fs, sy = asmparts.assemble(tsn.compile_text(PARTC.decode(), False, 'BG'))
        want = '\x1b[9;42HParts: main  %5d of 11264\x1b[10;49H1     %5d of 4096\x1b[11;49H3     %5d of 4096\x1b' % (sy['_BEND'] - 0x3000, len(fs[1]), len(fs[3]))
        if t.count(want) < 2: e.append('not shown twice (^B, ^L): %r; got %r' % (want, re.findall(r'Parts:[^\r]{0,90}', t)))
        if not re.search(r'\x1b\[6;42HSaved: BG\.PRG\x1b\[7;42HSize:  \d+ bytes, \$2FFA-', t): e.append('Saved: %r' % re.findall(r'Saved[^\r]{0,60}', t))
        if 'Line 6 (main)' not in p or '9p' not in p: e.append('^D line 6: %r' % p[p.find('dbg>') - 300:][:600])
        if 'Parts:' in t[t.rfind('Saved: S.PRG'):]: e.append('Parts: still there for S.C')
        if 'No problems found.' not in p: e.append('FSCK')
        report('BG.C, a program in parts: ^B shows how full each part is, ^L too; ^D stops at line 6 (DBGP); then S.C: no parts; FSCK clean', e)

    if chosen(11):
        X1 = b'extern "STD.LIB"; extern void exit(u16 n);\nvoid f() { print("one\\r\\n"); exit(3); print("never\\r\\n"); }\nvoid main() { f(); }\n'
        X2 = b'void main() {\n    print("two\\r\\n");\n}\n'
        def putb(m):
            os.makedirs(os.path.join(m, 'MVE'))
            open(os.path.join(m, 'LIB', 'STD.LIB'), 'wb').write(open(os.path.join(HERE, 'std.lib'), 'rb').read())
            for f, d in (('X.C', X1), ('BAD.C', HELLO), ('NEW.TXT', X2), ('T.SH', b'X\necho status $?\nX || echo failed\n')):
                open(os.path.join(m, 'MVE', f), 'wb').write(d)
        imgb, _ = P2.mac(img, putb)
        t, stuck, out = steps(imgb, [
            ('LTOS> ', 'CD MVE\r'), ('/MVE> ', 'IDE BAD.C\r'), ('Quit', '\x02'), ('FAILED', ''), ('Quit', '\x18'),
            ('/MVE> ', 'IDE X.C\r'), ('Quit', '\x02'), ('worked', ''), ('Quit', 'y'),
            ('X.PRG is in /BIN now', ''), ('Quit', '\x18'), ('/MVE> ', 'T\r'), ('/MVE> ', '')])
        p = plain(t)
        if v: print(p[-5000:])
        e = ['stuck at %r: %r' % (stuck, p[-800:])] if stuck else []
        if '(Y/N)' in p[:p.find('IDE X.C')]: e.append('asked after a failed build')
        if 'Move X.PRG to /BIN, to run it from any folder? (Y/N)' not in p: e.append('not asked')
        g1 = files(out, ['MVE/X.PRG', 'BIN/X.PRG', '_IDE.SH'])
        if g1['MVE/X.PRG'] or not g1['BIN/X.PRG']: e.append('X.PRG not moved: %r' % g1['_IDE.SH'])
        r = p[p.rfind('/MVE> T'):].replace('\r', '')
        if 'one\nstatus 3\none\nfailed\n' not in r or 'never' in r: e.append('exit(3): %r' % r)
        imgc, _ = P2.mac(out, lambda m: open(os.path.join(m, 'MVE', 'X.C'), 'wb').write(X2))
        t, stuck, out = steps(imgc, [
            ('LTOS> ', 'CD MVE\r'), ('/MVE> ', 'IDE X.C\r'), ('Quit', '\x04'), ('Esc: no', '2\r'), ('dbg> ', 'g\r'),
            ('a key to go back', ' '), ('Quit', '\x02'), ('worked', ''), ('Quit', 'n'), ('@3', '\x18'), ('/MVE> ', '')])
        p = plain(t)
        if v: print(p[-5000:])
        if stuck: e.append('stuck at %r: %r' % (stuck, p[-800:]))
        ask = '/BIN has a X.PRG already. Replace it with this one? (Y/N)'
        if p.count(ask) != 1 or p.find(ask) < p.find('a key to go back'): e.append('asked %d times (^D, ^B), want once, after ^B' % p.count(ask))
        g2 = files(out, ['MVE/X.PRG', 'BIN/X.PRG'])
        if g2['BIN/X.PRG'] != g1['BIN/X.PRG'] or not g2['MVE/X.PRG']: e.append('N: something moved')
        t, stuck, out = steps(out, [
            ('LTOS> ', 'CD MVE\r'), ('/MVE> ', 'IDE X.C\r'), ('Quit', '\x02'), ('worked', ''), ('Quit', 'Y'),
            ('X.PRG is in /BIN now', ''), ('Quit', '\x12'), ('a key to go back', ' '), ('Quit', '\x18'),
            ('/MVE> ', 'CD /\r'), ('LTOS> ', 'X\r'), ('LTOS> ', 'FSCK\r'), ('LTOS> ', '')])
        p = plain(t)
        if v: print(p[-5000:])
        if stuck: e.append('stuck at %r: %r' % (stuck, p[-800:]))
        g3 = files(out, ['MVE/X.PRG', 'BIN/X.PRG'])
        if g3['MVE/X.PRG'] or g3['BIN/X.PRG'] != g2['MVE/X.PRG']: e.append('Y: not replaced')
        if p.count('two') < 2 or 'No problems found.' not in p: e.append('^R, X at the root or FSCK: %r' % p[-900:])
        report('^B worked: "Move X.PRG to /BIN?" Y: moved, runs elsewhere; built again: N leaves both, Y replaces; not asked after '
               'FAILED or ^D; exit(3): $? is 3; FSCK clean', e)

    if chosen(12):
        def putd(m):
            os.makedirs(os.path.join(m, 'MW'))
            open(os.path.join(m, 'LIB', 'OVL.LIB'), 'wb').write(build.ovl_lib())
            for f, d in (('MW/BG.C', PARTC), ('MW/GOOD.SC', GOOD), ('MW/P.C', b'void main() { print("p"); }\n'), ('BIN/IN.C', b'void main() { }\n'),
                         ('LIB/BG1.OVL', b'old'), ('BIN/P.PRG', b'keep')):
                open(os.path.join(m, f), 'wb').write(d)
        imgd, _ = P2.mac(img, putd)
        t, stuck, out = steps(imgd, [
            ('LTOS> ', 'PROTECT /BIN/P.PRG\r'), ('LTOS> ', 'CD MW\r'),
            ('/MW> ', 'IDE GOOD.SC\r'), ('Quit', '\x02'), ('worked', ''), ('Quit', 'y'), ('GOOD.STL is in /BIN now', ''), ('Quit', '\x18'),
            ('/MW> ', 'IDE BG.C\r'), ('Quit', '\x02'), ('worked', ''), ('Quit', 'y'), ('BG.PRG is in /BIN now', ''), ('Quit', '\x18'),
            ('/MW> ', 'IDE P.C\r'), ('Quit', '\x02'), ('worked', ''), ('Quit', 'y'), ('@3', '\x18'),
            ('/MW> ', 'CD /BIN\r'), ('/BIN> ', 'IDE IN.C\r'), ('Quit', '\x02'), ('worked', ''), ('Quit', 'y'), ('@3', '\x18'),
            ('/BIN> ', 'CD /\r'), ('LTOS> ', 'BG\r'), ('LTOS> ', 'FSCK\r'), ('LTOS> ', '')])
        p = plain(t)
        if v: print(p[-7000:])
        e = ['stuck at %r: %r' % (stuck, p[-800:])] if stuck else []
        g = files(out, ['MW/GOOD.STL', 'BIN/GOOD.STL', 'MW/BG.PRG', 'BIN/BG.PRG', 'MW/BG1.OVL', 'MW/BG3.OVL', 'LIB/BG1.OVL', 'LIB/BG3.OVL',
                        'MW/P.PRG', 'BIN/P.PRG', 'BIN/IN.PRG'])
        for k in ('MW/GOOD.STL', 'MW/BG.PRG', 'MW/BG1.OVL', 'MW/BG3.OVL'):
            if g[k] is not None: e.append('%s still there' % k)
        for k in ('BIN/GOOD.STL', 'BIN/BG.PRG', 'LIB/BG1.OVL', 'LIB/BG3.OVL', 'MW/P.PRG', 'BIN/IN.PRG'):
            if not g[k] or g[k] == b'old': e.append('%s: %r' % (k, g[k]))
        if g['BIN/P.PRG'] != b'keep': e.append('the protected /BIN/P.PRG changed')
        if '/BIN has a P.PRG already, and it is protected: this one stays here.' not in p: e.append('protected: not said')
        if p.count('(Y/N)') != 2: e.append('asked %d times, want 2' % p.count('(Y/N)'))
        if '9p' not in p[p.rfind('LTOS> BG'):] or 'No problems found.' not in p: e.append('BG at the root, FSCK: %r' % p[-700:])
        report('GOOD.STL and BG.PRG with its parts (/LIB) moved, BG runs from the root; a protected one said, in /BIN not asked; FSCK clean', e)

    if chosen(13):
        ASMG = b'        ORG 2FFAH\n        DW 3000H,1,3000H\nX:      SEP 5\n        END\n'
        SRC = {'A.C': b'void main() { print("a"); }\n', 'B.C': HELLO, 'D.SC': GOOD, 'F.SC': GUESS, 'H.ASM': ASMG, 'J.ASM': b'        ORG 3000H\n        FOO 5\n        END\n',
               'N.H': b'const N = 1;\n', 'T.BAS': b'\x01', 'R.TXT': b'x'}
        def pute(m):
            os.makedirs(os.path.join(m, 'ALL')); os.makedirs(os.path.join(m, 'NONE')); os.makedirs(os.path.join(m, 'FULL'))
            for f, d in SRC.items(): open(os.path.join(m, 'ALL', f), 'wb').write(d)
            open(os.path.join(m, 'NONE', 'N.H'), 'wb').write(b'\n')
            for i in range(98): open(os.path.join(m, 'FULL', 'LONGNM%02d.ASM' % i), 'wb').write(ASMG)
        imge, _ = P2.mac(img, pute)
        runs = {'all': [('LTOS> ', 'CD ALL\r'), ('/ALL> ', 'IDE\r'), ('Quit', '\x0b'), ('Esc: no', '\r'), ('Compiled:', ''), ('Quit', '\x0a'),
                        ('NANO 1.1', '\x03'), ('Line 3', '\x18'), ('Quit', '\x0b'), ('Esc: no', '.sc\r'), ('Compiled:', ''), ('Quit', '\x18'),
                        ('/ALL> ', 'RM B.C\r'), ('/ALL> ', 'IDE\r'), ('Quit', '\x0b'), ('Esc: no', 'c\r'), ('Compiled:', ''), ('Quit', '\x18'),
                        ('/ALL> ', 'FSCK\r'), ('/ALL> ', '')],
                'words': [('LTOS> ', 'CD NONE\r'), ('/NONE> ', 'IDE\r'), ('Quit', '\x0b'), ('Esc: no', 'bas\r'), ('or Enter for all three.', '\x0b'),
                          ('Esc: no', '\x1b'), ('@2', '\x0b'), ('Esc: no', '*.c\r'), ('No such file here to compile.', '\x18'), ('/NONE> ', '')],
                '98': [('LTOS> ', 'CD FULL\r'), ('/FULL> ', 'IDE\r'), ('Quit', '\x0b'), ('Esc: no', 'asm\r'), ('Compiled:', '', 3000), ('Quit', '\x18'), ('/FULL> ', '')]}
        import concurrent.futures
        with concurrent.futures.ThreadPoolExecutor(3) as ex: got = dict(zip(runs, ex.map(lambda k: steps(imge, runs[k]), runs)))
        e = []
        for k, (t, stuck, out) in got.items():
            if v: print('----', k, plain(t)[-6000:])
            if stuck: e.append('%s: stuck at %r: %r' % (k, stuck, plain(t)[-800:]))
        t, stuck, out = got['all']; p = plain(t)
        said = re.findall(r'Compiled: [^\x1b\r]*', t)
        if said != ['Compiled: 3, failed: 3 B.C F.SC J.ASM', 'Compiled: 1, failed: 1 F.SC', 'Compiled: 1, failed: 0', 'Compiled: 1, failed: 0']: e.append('said %r' % said)
        if 'B.C line 3:' not in p or 'FAILED' not in p: e.append('the first mistake: %r' % re.findall(r'\S+ line \d+:', p))
        if '(Y/N)' in p: e.append('asked to move a program')
        if 'No problems found.' not in p: e.append('FSCK')
        g = files(out, ['ALL/A.PRG', 'ALL/D.STL', 'ALL/H.PRG', 'ALL/B.PRG', 'ALL/F.STL', 'ALL/J.PRG'])
        if [bool(x) for x in g.values()] != [True] * 3 + [False] * 3: e.append('made: %s' % [k for k, x in g.items() if x])
        t, stuck, out = got['98']
        if 'Compiled: 96, failed: 0 (the 96 listed only)' not in t: e.append('98 files: %r' % re.findall(r'Compiled: [^\x1b\r]*', t))
        g = files(out, ['FULL/LONGNM%02d.PRG' % i for i in range(98)])
        if sum(map(bool, g.values())) != 96: e.append('98 files: %d made' % sum(map(bool, g.values())))
        g = files(out, ['_IDE.SH'])['_IDE.SH']
        if len(g) > 1535: e.append('the script: %d bytes, past its 1.5 KB' % len(g))
        report('^K: compile all, a kind alone, the first mistake kept, the counts right; wrong words said; 96 long names', e)

    if chosen(14):
        def put14(m):
            for d, n in (('MANY', 60), ('MORE', 98)):
                os.makedirs(os.path.join(m, d), exist_ok=True)
                for i in range(n): open(os.path.join(m, d, 'P%02d.C' % (i + 1)), 'wb').write(b'int x;\n')
        img14, _ = P2.mac(img, put14)
        save = [('NANO 1.1', ''), ('@1', '// hello '), ('@1', '\x0f'), ('Wrote', '\x18')]
        def one(d): return steps(img14, [('LTOS> ', 'CD %s\r' % d), ('/%s> ' % d, 'IDE P05.C\r'), ('Quit', '\r')] + save +
                                 [('Quit', '\x18'), ('/%s> ' % d, 'IDE\r'), ('Quit', '\x18'), ('/%s> ' % d, 'FSCK\r'), ('/%s> ' % d, '')])
        import concurrent.futures
        with concurrent.futures.ThreadPoolExecutor(2) as ex: got = dict(zip(('MANY', 'MORE'), ex.map(one, ('MANY', 'MORE'))))
        e = []
        for d, (t, stuck, out) in got.items():
            p = plain(t)
            if v: print('----', d, p[-7000:])
            if stuck: e.append('%s: stuck at %r: %r' % (d, stuck, p[-600:])); continue
            shots = [m.start() for m in re.finditer(r'IDE  /%s ' % d, p)]
            segs = [p[a:b] for a, b in zip(shots, shots[1:] + [len(p)])]
            if len(segs) != 3: e.append('%s: %d screens' % (d, len(segs))); continue
            if '> P05.C' not in segs[1]: e.append('%s, back from NANO: %r' % (d, segs[1][:500]))
            if d == 'MANY' and 'P05.C' not in segs[2]: e.append('MANY, IDE again: %r' % segs[2][:500])
            if '%d more below' % (42 if d == 'MANY' else 78) not in segs[0]: e.append('%s: how many: %r' % (d, segs[0][-300:]))
            if not files(out, [d + '/P05.C'])[d + '/P05.C'].startswith(b'// hello '): e.append(d + ': not saved')
            if 'No problems found.' not in p: e.append(d + ': FSCK')
        if build.assemble('ltide')[1]['PEND'] > 0x5E00: e.append('IDE.PRG runs into its list ($5E00)')
        report('a file edited and saved stays in the list (60 files; 98: past the 96 listed), after ^X and IDE too', e)

    print('\nIDE: %s' % ('ALL PASS' if ok else 'FAIL'))
    return ok


if __name__ == '__main__':
    sys.exit(0 if main() else 1)
