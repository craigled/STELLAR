# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""A command that fails leaves "> NAME" alone (hold.inc), in the simulator: each program given a missing file, wrong
options or none, its output sent onto a file with something in it - the file is the same after, byte for byte, and the
message is on the screen. Then onto its own input, >>, NUL, a new name, from a script; the answers that are not
failures ("Nothing due then") empty the file; and good output still goes to the file. fsck is clean.

    python3 LTOS/verify_hold.py [-v] [k/n] [card image]    (k/n: the k-th (from 0) of n parts, to run side by side;
                          a card with LTOS on it, not changed: a copy with these programs, in place of a new install)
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

PROGS = {'HEX': 'hexd'}                                             # (the others: their own names)
NAMES = '''SORT UNIQ NL TR HEAD TAIL TYPE HEX DEROFF EROFF SPELL WC CAT GREP FILE SED AWK DIFF DIR TREE FIND CAL PRIMEGEN MAN HELP
VERSE SEARCH CSV2CLC SAY MEMVERSE SNAP CONTACTS TODO LTPLAN STELLAR NOTE'''.split()
FAILS = '''SORT NOPE.TXT|SORT|SORT -z A.TXT|SORT BIG.TXT|SORT D|SORT X/Y/Z.TXT|UNIQ NOPE.TXT|UNIQ|UNIQ -z A.TXT|NL NOPE.TXT|NL|NL -z A.TXT
TR a b NOPE.TXT|TR|TR a|SED p NOPE.TXT|SED|SED q9z A.TXT|SED -f NOPE.TXT A.TXT|AWK 1 NOPE.TXT|AWK|AWK '{' A.TXT|AWK -f NOPE.AWK A.TXT
GREP x NOPE.TXT|GREP|GREP x|WC NOPE.TXT|WC|HEAD NOPE.TXT|HEAD|TAIL NOPE.TXT|TAIL|CAT NOPE.TXT|CAT|TYPE NOPE.TXT|TYPE|TYPE D|HEX NOPE.TXT|HEX
DIFF A.TXT NOPE.TXT|DIFF NOPE.TXT A.TXT|DIFF A.TXT|DIFF|EROFF NOPE.TXT|EROFF|DEROFF NOPE.TXT|DEROFF|FILE|SPELL NOPE.TXT|SPELL
DIR NOPEDIR/|DIR -x|TREE NOPEDIR|TREE -z|FIND|MAN NOPE|HELP NOPE|CAL 13 2026|CAL x|PRIMEGEN|PRIMEGEN x|VERSE|VERSE JOHN 3:16|SEARCH|SEARCH LOVE
CONTACTS -z|CONTACTS -b NOPE.TXT -l|TODO -l zork|TODO -z zork -q|NOTE -l zork|LTPLAN -c NOPE|LTPLAN -r NOPE|LTPLAN -l NOPE|SNAP -l NOPE.TXT|CSV2CLC NOPE.CSV|CSV2CLC
SAY -s x|MEMVERSE|NOSUCH A.TXT'''.replace('\n', '|').split('|')
A, BIG = b'one\ntwo\nthree\n', b''.join(b'line number %05d of a file too big to sort in memory\n' % i for i in range(400))
SCR = b'SORT A.TXT\nSORT NOPE.TXT > S1.TXT\nSORT A.TXT > S2.TXT\nX=$(SORT NOPE.TXT)\necho "[$X]"\n'
# (command, the file, what is in it after: None = as it was; words on the screen)
MORE = [('SORT BIG.TXT > BIG.TXT', 'BIG.TXT', None, 'Too big to sort'), ('SED q9z A.TXT > A.TXT', 'A.TXT', None, 'bad script'),
        ('SORT NOPE.TXT >> M1.TXT', 'M1.TXT', None, 'There is no file'), ('SORT A.TXT >> M2.TXT', 'M2.TXT', b'old\none\nthree\ntwo\n', ''),
        ('SORT NOPE.TXT > NEW.TXT', 'NEW.TXT', b'', 'There is no file'), ('SORT NOPE.TXT > NUL', 'M1.TXT', None, 'There is no file'),
        ('SORT A.TXT > A2.TXT', 'A2.TXT', b'one\nthree\ntwo\n', ''), ('GREP zebra A.TXT > M3.TXT', 'M3.TXT', b'', ''),
        ('SCR', 'S1.TXT', None, 'one\nthree\ntwo'), ('SCR', 'S2.TXT', b'one\nthree\ntwo\n', 'There is no file'),
        ('TODO -l 2031-01-01 > M5.TXT', 'M5.TXT', b'', 'Nothing due then'), ('LTPLAN -l > M6.TXT', 'M6.TXT', b'', 'No projects yet'),
        ('SNAP -l > M7.TXT', 'M7.TXT', b'', 'No versions yet')]


def main():
    v = '-v' in sys.argv; k, n = 0, 1; given = None
    for a in sys.argv[1:]:
        if re.fullmatch(r'\d+/\d+', a): k, n = map(int, a.split('/'))
        elif a != '-v': given = a
    ok = True
    def report(label, e):
        nonlocal ok
        print('%s: %s' % (label, 'OK' if not e else 'FAIL')); [print('    ' + str(x)[:400]) for x in e]; ok &= not e
    path = os.path.join(tempfile.mkdtemp(), 'c.img')
    if given:
        import ltinstall as LI
        open(path, 'wb').write(open(given, 'rb').read()); c = LI.ImageCard(path, 'copy')
        on = {x.rsplit('/', 1)[-1]: x for x in ('/' + x.replace(os.sep, '/').upper() for x in X.files(open(path, 'rb').read()))}
        for m in NAMES: c.put(on.get(m + '.PRG', '/BIN/%s.PRG' % m), build.c_prg('note') if m == 'NOTE' else build.prg(PROGS.get(m, m.lower())), True)
        for i, d in enumerate(build.ltplan_ovl()): c.put(on.get('LTPLAN%d.OVL' % i, '/LIB/LTPLAN%d.OVL' % i), d, True)
        c.save()
    else:
        kimg, _ = build.kernel(); mem, _, _ = build.build(kimg)
        cf, _, _ = P1.installed_full(mem, 16384); open(path, 'wb').write(V.image(cf, 16384))
    fails = list(enumerate(FAILS))[k::n]; more = MORE if k == 0 else []
    old = lambda i: b''.join(b'old line %03d of file %d\n' % (j, i) for j in range(60))
    f = {'/T%d.TXT' % i: old(i) for i, _ in fails}
    f.update({'/A.TXT': A, '/BIG.TXT': BIG, '/D/IN.TXT': b'in\n', '/DOCS/A.TXT': A, '/SCR.SH': SCR, '/S1.TXT': b'old\n', '/TODO.TXT': b'2032-01-01 a task\n'})
    f.update({'/M%d.TXT' % i: b'old\n' for i in range(1, 8)})
    im = CS.Image(path, check=False); CS.run(im.open(lambda *a: None)); CS.run(im.walk(lambda *a: None))
    CS.run(im.write(['/D', '/DOCS'], list(f.items()), lambda *a: None))
    cmds = ['%s > T%d.TXT' % (c, i) for i, c in fails] + [m[0] for m in more] + ['FSCK']
    t, stuck, img = I.steps(open(path, 'rb').read(), [('LTOS> ', c + '\r') for c in cmds] + [('LTOS> ', '')]); t = t.replace('\r', '')
    if v: print(t)
    def shown(c):
        i = t.find('> ' + c + '\n'); return t[i + len(c) + 3:t.find('LTOS> ', i + 3)].strip() if i >= 0 else '(not run)'
    now = {a.replace(os.sep, '/').upper(): d for a, d in X.files(bytes(img)).items()}
    e = ['stuck at %r: %r' % (stuck, t[-200:])] if stuck else []
    for i, c in fails:
        d, s = now.get('T%d.TXT' % i), shown('%s > T%d.TXT' % (c, i))
        if d != old(i): e.append('%s: the file is %r' % (c, (d or b'')[:80]))
        if not s or s == '(not run)': e.append('%s: nothing on the screen (%r)' % (c, s))
    report('%d commands that fail: the file as it was, the reason on the screen' % len(fails), e)
    if more:
        e = []
        for c, name, want, words in more:
            want = (f['/' + name] if want is None else want); d = now.get(name)
            if d != want: e.append('%s: %s is %r, want %r' % (c, name, (d or b'-')[:80], want[:80]))
            if words not in shown(c) or (not words and shown(c)): e.append('%s: on the screen %r, want %r' % (c, shown(c)[:100], words))
        report('onto its own input, >>, NUL, a new name, a script, answers that empty the file, good output', e)
    if k == 0:                                                      # MAN and HELP must still use /HELP.IDX (2.5 s; without it 20 s and more)
        t2, st2, _i, at = I.steps(open(path, 'rb').read(), [('LTOS> ', 'MAN NOPE\r'), ('LTOS> ', 'HELP NOPE\r'), ('LTOS> ', '')], times=True)
        s = [round((at[j + 1] - at[j]) / 375000, 1) for j in (0, 1)] if len(at) > 2 else [99, 99]
        report('MAN and HELP with a name that is not there: %s and %s s (less than 8)' % tuple(s), [] if max(s) < 8 and not st2 else [s, st2])
    rc, _f = P2.fsck_free(bytes(img))
    report('fsck clean on the Mac and in LTOS', ([] if rc == 0 else ['fsck_msdos %d' % rc]) + ([] if 'No problems found' in shown('FSCK') else [shown('FSCK')]))
    print('HOLD: %s' % ('ALL PASS' if ok else 'FAILURES')); return ok


if __name__ == '__main__': sys.exit(0 if main() else 1)
