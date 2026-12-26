# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""Pipes (PIPE.PRG, the kernel's M1X and MAIN) in the simulator: "A | B | C" gives what the same commands give one by
one through files, at the prompt, in a folder, into a file, in a script ($(...), if, echo, set -e), in MAKE; a | in quotes is
text; a command that fails stops the pipe, GREP finding nothing does not; a line that cannot be a pipe runs nothing; the
two files are gone after and never in DIR's list; fsck is clean.

    python3 LTOS/verify_pipe.py [-v] [card image]     (a card with this LTOS on it, not changed)
"""
import os, re, sys, tempfile
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE); sys.path.insert(0, os.path.join(HERE, '..', 'tools'))
import verify_phase0 as V
import verify_phase1 as P1
import verify_phase2 as P2
import verify_xfer as X
import verify_ide as I
import cardsync as CS
import build

A = b'pear\napple\nfig\napple\nPlum\nfig\napple\n'
BIG = b''.join(b'%05d the quick brown fox jumps over the lazy dog\n' % (i * 7919 % 400) for i in range(400))      # 20,000 bytes
SCR = b'''X=apple
CAT A.TXT | GREP $X | WC
echo "one | two" | TR a-z A-Z
N=$(CAT A.TXT | GREP apple | HEAD -1)
echo "[$N]"
if CAT A.TXT | GREP zebra; then echo yes; else echo no; fi
if CAT A.TXT | GREP fig > F.TXT; then echo found; fi
for I in 1 2; do ECHO round $I | TR a-z A-Z; done
SORT NOPE.TXT | WC || echo it failed
CAT A.TXT | SORT -z | WC
echo status $?
echo 'cost $5 # x' | CAT
echo end
'''
MKF = b'all:\n\tSORT A.TXT | UNIQ > M.TXT\n\tECHO made\n'
SCRWANT = ['ONE | TWO', '[apple]', 'no', 'found', 'ROUND 1', 'ROUND 2', 'The pipe stopped: command 1 failed.', 'it failed',
           'The pipe stopped: command 2 failed.', 'status 1', 'cost $5 # x', 'end']


def nums(s): return [int(x) for x in re.findall(r'\d+', s)]


def main():
    v = '-v' in sys.argv; given = [a for a in sys.argv[1:] if a != '-v']; ok = True
    def report(label, e):
        nonlocal ok
        print('%s: %s' % (label, 'OK' if not e else 'FAIL')); [print('    ' + str(x)[:500]) for x in e]; ok &= not e
    path = os.path.join(tempfile.mkdtemp(), 'c.img')
    if given: open(path, 'wb').write(open(given[0], 'rb').read())
    else:
        kimg, _ = build.kernel(); mem, _, _ = build.build(kimg)
        cf, _, _ = P1.installed_full(mem, 16384); open(path, 'wb').write(V.image(cf, 16384))
    im = CS.Image(path, check=False); CS.run(im.open(lambda *a: None)); CS.run(im.walk(lambda *a: None))
    f = {'/A.TXT': A, '/BIG.TXT': BIG, '/SCR.SH': SCR, '/D/IN.TXT': A, '/OLD.TXT': b'old\n', '/MAKEFILE': MKF, '/KEEP.TXT': b'keep\n'}
    CS.run(im.write(['/D'], list(f.items()), lambda *a: None))
    lines = A.decode().split('\n')[:-1]; big = BIG.decode().split('\n')[:-1]
    # (command, what it must show; None: looked at below)
    C = [('CAT A.TXT | SORT | UNIQ', ['Plum', 'apple', 'fig', 'pear']), ('CAT A.TXT|SORT|UNIQ -c|GREP apple', ['      3 apple']),
         ('CAT A.TXT | GREP apple | WC', None), ('CAT A.TXT | GREP zebra', []), ('CAT A.TXT | GREP zebra | WC', None),
         ('CAT BIG.TXT | SED s/fox/cat/ | TAIL -2', [x.replace('fox', 'cat') for x in big[-2:]]),
         ('CAT BIG.TXT | GREP 0039 | SORT', sorted(x for x in big if '0039' in x)),
         ("CAT A.TXT | AWK '{print NR \"|\" $1}' | HEAD -2", ['1|pear', '2|apple']),
         ('GREP "a|b" A.TXT', []), ('ECHO "a | b"', ['a | b']), ("ECHO 'x | y' | TR a-z A-Z", ['X | Y']),
         ('CAT A.TXT | HEAD -3 > O.TXT', []), ('CAT A.TXT | HEAD -1 >> KEEP.TXT', []), ('CAT A.TXT | WC > NUL', []),
         ('DIR *.TMP | CAT', None), ('DIR | GREP _PIPE', []), ('DIR | TYPE', None), ('DIR P*.PRG | GREP PIPE', None),
         ('SORT NOPE.TXT | WC > OLD.TXT', None), ('ZORK | WC', None), ('CAT A.TXT | ZORK | WC', None),
         ('CAT A.TXT |', None), ('| WC', None), ('CAT A.TXT || WC', None), ('CAT A.TXT > Q.TXT | WC', None), ('PIPE', None),
         ('CAT A.TXT | SCR | WC', None), ('CAT A.TXT | HEAD -5 | HEAD -4 | HEAD -3 | HEAD -2 | HEAD -1', ['pear']),
         ('CD D', []), ('CAT IN.TXT | SORT | HEAD -1', ['Plum']), ('CAT IN.TXT | SORT > S.TXT', []), ('CD /', []),
         ('SCR', None), ('MAKE', None), ('CAT A.TXT | HEAD -1', ['pear']), ('DIR *.TMP', None), ('FSCK', None)]
    st = []
    for c, _ in C:
        st.append(('LTOS /D> ' if c.startswith('CAT IN') or c == 'CD /' else 'LTOS> ', c + '\r'))
        if c == 'DIR | TYPE': st.append(('-- more', 'Q'))
    t, stuck, img, at = I.steps(open(path, 'rb').read(), st + [('LTOS> ', '')], times=True)
    t = t.replace('\r', '')
    if v: print(t)
    got = {}; pos = 0
    for c, _ in C:
        i = t.find('> ' + c + '\n', pos)
        if i < 0: got[c] = ['(not run)']; continue
        pos = i + len(c) + 3; j = re.compile(r'^LTOS[^\n>]*> ', re.M).search(t, pos); j = j.start() if j else len(t)
        got[c] = [x for x in t[pos:j].split('\n') if x.strip()]
    e = ['stuck at %r: %r' % (stuck, t[-300:])] if stuck else []
    for c, w in C:
        if w is not None and got[c] != w: e.append('%s: %r, want %r' % (c, got[c][:6], w[:6]))
    def has(c, *ws):
        s = '\n'.join(got[c])
        for w in ws:
            if w not in s: e.append('%s: %r not in %r' % (c, w, s[:300]))
    g = got['CAT A.TXT | GREP apple | WC']
    if len(g) != 2 or nums(g[-1]) != [3, 3, 18] or 'PIPE' in g[-1]: e.append('WC: %r' % g)
    if nums((got['CAT A.TXT | GREP zebra | WC'] or ['-'])[-1]) != [0, 0, 0]: e.append('WC of nothing: %r' % got['CAT A.TXT | GREP zebra | WC'])
    has('DIR P*.PRG | GREP PIPE', 'PIPE     PRG'); has('DIR | TYPE', '-- more')
    has('SORT NOPE.TXT | WC > OLD.TXT', 'There is no file', 'command 1 failed')
    has('ZORK | WC', 'Unknown command: ZORK', 'command 1 failed'); has('CAT A.TXT | ZORK | WC', 'Unknown command: ZORK', 'command 2 failed')
    for c in ('CAT A.TXT |', '| WC', 'CAT A.TXT || WC'):
        if got[c] != ['A command is missing beside the | (quotes make it text: "a | b").']: e.append('%s: %r' % (c, got[c]))
    has('CAT A.TXT > Q.TXT | WC', 'Only the last'); has('PIPE', 'PIPE is run by')
    has('CAT A.TXT | SCR | WC', 'A script cannot be', 'command 2 failed')
    for c in ('DIR *.TMP', 'DIR *.TMP | CAT'):
        if any('_PIPE' in x for x in got[c]): e.append('%s: %r' % (c, got[c]))
    report('at the prompt: %d lines' % len(C), e)
    e = []; s = got['SCR']; k = 0
    for w in SCRWANT:
        if w not in s[k:]: e.append('%r is not there, in its place: %r' % (w, s)); break
        k = s.index(w, k) + 1
    if not any(nums(x) == [3, 3, 18] for x in s): e.append('WC in the script: %r' % s)
    has('MAKE', 'made')
    report('in a script: $X, echo, $(...), if, for, ||, $ and # kept; MAKE', e)
    e = []; now = {a.replace(os.sep, '/').upper(): d for a, d in X.files(bytes(img)).items()}
    srt = ''.join(x + '\n' for x in sorted(lines)).encode(); unq = b'Plum\napple\nfig\npear\n'
    for n, w in {'O.TXT': b'pear\napple\nfig\n', 'KEEP.TXT': b'keep\npear\n', 'OLD.TXT': b'old\n', 'F.TXT': b'fig\nfig\n', 'D/S.TXT': srt,
                 'M.TXT': unq, 'A.TXT': A, 'BIG.TXT': BIG, 'Q.TXT': None}.items():
        if now.get(n) != w: e.append('%s: %r, want %r' % (n, now.get(n), w))
    e += ['left behind: ' + n for n in now if '_PIPE' in n]
    rc = P2.fsck_free(bytes(img))[0]
    if rc: e.append('fsck_msdos %d' % rc)
    report('the files: > and >> on the last command, a failed one leaves OLD.TXT, nothing left behind, fsck clean', e)
    for i in (0, 2, 6): print('   %5.1f s  %s' % ((at[i + 1] - at[i]) / 375000, C[i][0]))
    print('\nPipes: %s' % ('ALL PASS' if ok else 'FAIL'))
    return ok


if __name__ == '__main__':
    sys.exit(0 if main() else 1)
