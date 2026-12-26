# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""verify_awk2c.py - AWK2C.PRG (awk.asm with AWK2C = 1) and AWK2C.LIB (awk2clib.py), in the web Elf2K under Node:
  1. AWK2C NAME on the card makes NAME.C from each example's NAME.AWK; AWK runs the same programs;
  2. each NAME.C made into NAME.PRG on the Mac (tsn.py + a18: what CC + ASM make, line for line - verify_cc.py),
     run on the card: its output must be AWK's, line for line;
  3. one on the Elf2K itself: AWK2C, CC (with /LIB/AWK2C.LIB), ASM, run (slow: -q leaves it out);
  4. AWK2C's own mistakes.

    python3 LTOS/verify_awk2c.py        (-q: not step 3)
"""
import os, sys, re, tempfile
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE); sys.path.insert(0, os.path.join(HERE, '..', 'SC'))
import build, awk2clib, tsn
import verify_phase0 as V, verify_phase1 as P1, verify_phase2 as P2, verify_search as VS

DATA = {'T.TXT': 'a 5\nb 7\nc -2\nbob 12\nann 3\n',
        'U.TXT': 'x 1\ny 2\n',
        'C.CSV': 'name,qty,price\npen,3,120\ncup,10,45\n',
        'TAB.TXT': 'one\t1\ntwo words\t2\n'}

# (name, the program, the words after the name - for AWK2C (flags) and for running)
EX = [
    ('SUM', '{ s += $2 }\nEND { print "total", s }\n', '', 'T.TXT'),
    ('FLDS', '{ print NR, NF, $1, $NF; x = $2 + NR; print x, $0 }\n', '', 'T.TXT'),
    ('PAT', '/^b/ || $2 > 6 { print $0 }\n$1 == "ann" { print "found", NR }\n!/o/ && NR > 3\n', '', 'T.TXT'),
    ('PRF', '{ printf "%-5s|%3d|%x|%05d|%c|%s%%\\n", $1, $2, $2, $2, $1, substr($1, 1, 1) }\n', '', 'T.TXT'),
    ('LOOP', 'BEGIN { for (i = 1; i <= 9; i++) { if (i % 2) continue; if (i > 6) break; print i }\n'
             '  while (j < 3) j++\n  do { k += 2 } while (k < 7)\n  print j, k, i\n}\n', '', ''),
    ('STRF', '{ print length($1), length(), substr($0, 2, 3), index($0, "b"), toupper($1) tolower("ABC") }\n', '', 'T.TXT'),
    ('NXT', 'NR == 2 { next }\nNR == 4 { exit }\n{ print }\nEND { print "end", NR }\n', '', 'T.TXT'),
    ('CSV', 'NR > 1 { t += $2 * $3; print $1, $2 * $3 }\nEND { print "sum", t }\n', '-F,', 'C.CSV'),
    ('VOPT', 'BEGIN { print x + 1, x "!" }\n', '-v x=41', ''),
    ('MATH', 'BEGIN { a = -7; print a / 2, a % 3, 10 / 3, "x" "y", ("a" < "b"), (10 < 9), 2 * 3 + 4, -a\n'
             '  b = 100000; print b * b, b - 200000; c = "3x"; print c + 1, (c == 3), (c == "3x"), (1 == 1) }\n', '', ''),
    ('FILES', 'FNR == 1 { print FILENAME, NR }\nEND { print NR, FNR }\n', '', 'T.TXT U.TXT'),
    ('ESC', 'BEGIN { print "tab\\there \\"q\\" back\\\\ end"; OFS = "-"; print "a", "b" }\n', '', ''),
    ('MAX', '$2 > max { max = $2; who = $1 }\nEND { print who, max; print max ~ /^1/, who !~ /b/ }\n', '', 'T.TXT'),
    ('TABF', '{ print $2 ":" $1 }\n', '-Ft', 'TAB.TXT'),
    ('INC', '{ n++; m += ++k; print n, m, k--, k }\nEND { print n-- - --n }\n', '', 'U.TXT'),
]

# AWK2C's own mistakes: (command, files on the card, what it must say)
BAD = [('AWK2C', {}, 'AWK2C [-F c] [-v x=val] NAME'),
       ('AWK2C NOPE', {}, 'cannot find the program file'),
       ('AWK2C CTRL', {'CTRL.AWK': 'BEGIN { print "a\x01b" }\n'}, 'a text C cannot hold')]


# JUNK.PRG: $3040-$6BFF and $7700-$7BFF filled with $A5, as an earlier program may leave them (OPENF was not cleared, so a
# program run after ASM or AWK took its first file as open already and read nothing)
JUNK = bytes.fromhex('3000001E3000F830BFF840AFF8A55F1F9FFB6C3A06F877BFF8A55F1F9FFB7C3A12C00309')


def card(files):
    kimg, _ = build.kernel(); mem, _, _ = build.build(kimg)
    cf, e2k, st = P1.installed(mem, 16384, b'F')
    def put(m):
        for name, data in files.items():
            p = os.path.join(m, *name.split('/')); os.makedirs(os.path.dirname(p), exist_ok=True)
            open(p, 'wb').write(data if isinstance(data, bytes) else data.encode('latin-1'))
    return P2.mac(V.image(cf, 16384), put)[0]


def main():
    quick = '-q' in sys.argv
    ok = True
    def report(what, errs):
        nonlocal ok
        print('%s: %s' % (what, 'OK' if not errs else 'FAIL'))
        for x in errs: print('    ' + x)
        ok = ok and not errs
    text, names, missing, clash = awk2clib.make()
    report('AWK2C.LIB: %d lines, %d names (ASM takes 900), in %d files' % (text.count('\n'), names, len(awk2clib.files(text))),
           (['not defined: ' + ' '.join(missing)] if missing else []) + (['names CC uses: ' + ' '.join(clash)] if clash else [])
           + (['too many names'] if names > 700 else []))
    awk2clib.main()
    a2c, awk = build.prg('awk2c'), build.prg('awk')
    _, syms = build.assemble('awk2c', os.path.join(HERE, 'out', 'awk2c.asm'))
    report('AWK2C.PRG fits: $3000-$%04X, its variables to $%04X (the steps from $%04X)' % (syms['PEND'], syms['CEND'], syms['STEPB']),
           [] if syms['CEND'] <= syms['STEPB'] else ['its variables run into the steps'])

    # 1: AWK2C and AWK on the card
    files = dict(DATA); files['BIN/AWK2C.PRG'] = a2c; files['BIN/AWK.PRG'] = awk
    for n, prog, fl, args in EX: files[n + '.AWK'] = prog
    for c, f, _ in BAD: files.update(f)
    cmds = []
    for n, prog, fl, args in EX: cmds += [('AWK2C %s %s' % (fl, n)).replace('  ', ' '), ('AWK %s -f %s.AWK %s' % (fl, n, args)).replace('  ', ' ').strip()]
    cmds += [c for c, _, _ in BAD]
    res, out = VS.webrun(card(files), cmds, keep=True)
    cs = {}
    def rd(m):
        for n, _, _, _ in EX:
            p = os.path.join(m, n + '.C')
            cs[n] = open(p, 'rb').read().decode('latin-1') if os.path.exists(p) else None
    P2.mac(out, rd)
    e = ['stuck at %s' % res['_stuck']] if res.get('_stuck') else []
    for n, _, fl, _ in EX:
        c = ('AWK2C %s %s' % (fl, n)).replace('  ', ' ')
        if cs[n] is None or res.get(c) != ['Saved %s.C, %d bytes.' % (n, len(cs[n]))]: e.append('%s: %r' % (c, res.get(c)))
    report('AWK2C NAME makes NAME.C (%d programs)' % len(EX), e)
    e = []
    for c, _, msg in BAD:
        if msg not in '\n'.join(res.get(c, [])): e.append('%s: %r, wanted %r' % (c, res.get(c), msg))
    report("AWK2C's mistakes said", e)

    # 2: each .C -> .PRG on the Mac (tsn + a18), run
    tsn.EXTDIRS.insert(0, os.path.join(HERE, 'out'))
    d = tempfile.mkdtemp()
    files = dict(DATA); e = []
    for n, _, _, _ in EX:
        if cs[n] is None: continue
        try:
            asm = tsn.compile_text(cs[n]); prg, sy = tsn.assemble(asm, os.path.join(d, n))
            # ASM leaves the last variables (DS: AWSP .. OPENF, if no "text" comes after them) out of the file; a18 + tsn put
            # zeros there - cut, to be as ASM's
            k = 6 + sy['AWSP' if re.search(r'OPENF:\s+DS\s+1\s+_BSS:', asm) else '_BSS'] - 0x3000
            files[n + '.PRG'] = prg[:2] + bytes([(k - 6) >> 8, (k - 6) & 255]) + prg[4:k]
            print('    %-6s %5d bytes of C, .PRG %5d bytes, to $%04X' % (n, len(cs[n]), len(prg), sy['_BEND']))
        except (tsn.Error, SystemExit) as x: e.append('%s: %s' % (n, x))
    report('each NAME.C compiles (tsn + a18 = CC + ASM)', e)
    files['JUNK.PRG'] = JUNK                                          # each after a program that leaves RAM full of $A5
    rcmds = [c for n, _, _, args in EX for c in ('JUNK', ('%s %s' % (n, args)).strip())]
    if not quick:
        for n, t in awk2clib.files(): files['LIB/' + n] = t
        files['LIB/CC.LIB'] = open(os.path.join(HERE, 'cc.lib'), 'rb').read()
        files['BIN/CC.PRG'] = build.prg('cc'); files['BIN/ASM.PRG'] = build.prg('asm'); files['LIB/CC1.OVL'] = build.cc_ovl()
        files['BIN/AWK2C.PRG'] = a2c
        files['CHAIN.AWK'] = '$2 > max { max = $2; who = $1 }\nEND { print who, max }\n'      # (no text in it: OPENF not in the file)
        rcmds += ['AWK2C CHAIN', 'CC CHAIN', 'ASM CHAIN', 'JUNK', 'CHAIN T.TXT']
    res2, _ = VS.webrun(card(files), rcmds)
    e = ['stuck at %s' % res2['_stuck']] if res2.get('_stuck') else []
    for n, _, fl, args in EX:
        c = ('%s %s' % (n, args)).strip()
        w = res.get(('AWK %s -f %s.AWK %s' % (fl, n, args)).replace('  ', ' ').strip())
        if res2.get(c) != w: e.append('%s: %r, AWK %r' % (c, res2.get(c), w))
        else: print('    %-6s %d lines, the same' % (n, len(w)))
    report("each program's output is AWK's", e)
    if not quick:
        w = ['bob 12']
        e = [] if res2.get('CHAIN T.TXT') == w else ['CHAIN T.TXT: %r, wanted %r; CC %r ASM %r' % (
            res2.get('CHAIN T.TXT'), w, res2.get('CC CHAIN'), res2.get('ASM CHAIN'))]
        report('on the Elf2K itself: AWK2C, CC, ASM, run', e)
    print('\nAWK2C: %s' % ('ALL PASS' if ok else 'FAIL'))
    return 0 if ok else 1


if __name__ == '__main__':
    sys.exit(main())
