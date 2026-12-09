# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""AWK (awk.asm) in the simulator, against the Mac's own awk (/usr/bin/awk) on the same files.

  Every program is run by AWK on an LTOS card and by awk on the Mac; what they print must be the same, byte for
  byte - except where AWK is meant to differ: whole numbers (7/2 is 3), and its own messages for what it cannot
  do yet (checked against the text AWK should say). Also: a screen at a time (a key goes on, Q stops), names by
  DIR's rules (*.TXT, a folder), and the time a 500-line file takes (instructions / 93,000 a second: measured on the Elf2K, 2026-10-23).

    python3 LTOS/verify_awk.py [-v]
"""
import os, sys, subprocess, tempfile
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import verify_phase0 as V
import verify_phase1 as P1
import verify_phase2 as P2
import verify_phase3 as P3
import build

FILES = {
    'A.TXT': b'one two three\nfour five\n\nsix\n',
    'S.TXT': b'apples 3 10\npears 5 -2\nplums 12 7\n',
    'C.CSV': b'name,qty,price\r\nbolt,100,3\r\nnut,,2\r\n',
    'T.TXT': b'a\tb c\td\n  lead  trail  \nx\n',
    'N.TXT': b'10\n9\n010\n-3\n+4\n 7 \nabc\n12abc\n\n',
    'D.TXT': b'3.5\n1e2\n-0.5\n',
    'DOCS/NOTE.TXT': b'Lot went to Sodom\nAbraham stayed\nlot of words\n',
    'LONG.TXT': b''.join(b'line %d of %d\n' % (i, 30) for i in range(1, 31)),
    'BIG.TXT': b''.join(b'item%d %d %d some more words here\n' % (i, i % 37, i * 7 % 101) for i in range(500)),
    # phase 2: programs in files (-f)
    'P.AWK': b'# a program in a file\nBEGIN { n = 0 }\n{ n++\n  if ($2 > 4) print $1, "big"\n  else print $1, "small" }\nEND { printf "%d lines\\n", n }\n',
    'L.AWK': b'BEGIN {\n  for (i = 1; i <= 5; i++) {\n    s = s i\n    if (i == 3) continue\n    printf "%s;", s\n  }\n  print ""\n  while (1) { k++; if (k > 3) break }\n  print k\n  do { j++ } while (j < 4)\n  print j\n}\n',
    'I.AWK': b'BEGIN {\n  print index("hello", "ll"), index("hello", "z"), index("hello", ""), index("", "a")\n  print substr("hello", 0, 2) "|" substr("hello", -1, 3) "|" substr("hello", 2)\n  print substr("hello", 10) "|" substr("hello", 2, -1) "|" substr("hello", 1, 100)\n  print substr("hello", 2, 3), index("hello", "ll"), toupper("abc"), tolower("XyZ")\n}\n',
    'F.AWK': b'BEGIN {\n  printf "[%5s][%-5s][%.2s][%c][%c][%X][%%][%3d]\\n", "ab", "ab", "abc", 65, "hey", 3054, -7\n  printf "%05d|%-05d|%.3d|%+d|%+d\\n", -42, 7, 5, 3, -3\n  printf "%5.1s|%-3c|%x\\n", "xyz", "q", 0\n}\n',
    'R.AWK': b'/e+/ {print "1", $1}\n/l?u/ {print "2", $1}\n/[0-9][0-9]/ {print "3", $0}\n/^[a-o]*s /\n/p[a-z]+s/ {print "4", $1}\n$2 ~ "^1" {print "5", $2}\n',
    'W.AWK': b'{ for (i = 1; i <= NF; i++) { w = $i\r\n    if (length(w) > 3) printf "%-6s|", toupper(w) }\r\n  print "" }\r\n',
}

# programs AWK and awk must print the same for
SAME = [
    "AWK '{print $2}' A.TXT",
    "AWK 'BEGIN {print 1+2}'",
    "AWK '{s += $3} END {print s}' S.TXT",
    "AWK '/p/' S.TXT",
    "AWK '!/p/' S.TXT",
    "AWK '{print NR \": \" $0}' A.TXT",
    "AWK -F, '{print $1, $3}' C.CSV",
    "AWK -F, 'NR > 1 {s += $2 * $3} END {print s}' C.CSV",
    "AWK -F , '{print NF \":\" $2 \"|\"}' C.CSV",
    "AWK 'NF > 0 {n++} END {print n}' A.TXT",
    "AWK '$2 > 4 {print $1}' S.TXT",
    "AWK '$1 ~ \"pl\"' S.TXT",
    "AWK '$1 !~ /p/ {print $1}' S.TXT",
    "AWK 'NR >= 2 && NR <= 3' S.TXT",
    "AWK 'NR == 1 || NR == 3 {print NR, $1}' S.TXT",
    "AWK '{print $NF, $(NF-1)}' S.TXT",
    "AWK 'length($0) > 9' S.TXT",
    "AWK '{print length, length()}' A.TXT",
    "AWK 'END {print NR}' A.TXT",
    "AWK 'END {print $0, NF}' S.TXT",
    "AWK '{x = x $1} END {print x}' S.TXT",
    "AWK '{print $2 * $3, $2 - $3, $3 % $2}' S.TXT",
    "AWK 'BEGIN {print -7 % 3, 7 % -3, 2 * -3, 6 / 3, -8 / 2}'",
    "AWK 'BEGIN {x = 5; print x++, x, ++x, x--, --x}'",
    "AWK 'BEGIN {a = b = 3; print a, b; a += 2; b -= 1; print a * b}'",
    "AWK 'BEGIN {a = 7; a *= 3; print a; a %= 4; print a; a /= 1; print a}'",
    "AWK 'BEGIN {print 1 \" \" -1; print \"a\" 1 + 2 \"b\"}'",
    "AWK 'BEGIN {print !0, !1, !\"\", !\"a\", !x, !\"0\"}'",
    "AWK 'BEGIN {print 2147483647, -2147483647, 100000 * 1000}'",
    "AWK '$2 == 5' S.TXT",
    "AWK '$1 < \"q\"' S.TXT",
    "AWK '$2 < $3' S.TXT",
    "AWK '{print FILENAME, FNR, NR}' A.TXT S.TXT",
    "AWK 'BEGIN {FS = \",\"} {print $2}' C.CSV",
    "AWK 'BEGIN {OFS = \"-\"} {print $1, $2}' S.TXT",
    "AWK '{print \"a\\tb\\\"c\\\\d\"}' S.TXT",
    "AWK '{print $5 \"|\" ($5 == 0) ($5 == \"\")}' A.TXT",
    "AWK 'BEGIN {print (x == 0), (x == \"\"), length(x)}'",
    "AWK -F'\\t' '{print NF \":\" $2}' T.TXT",
    "AWK -Ft '{print NF}' T.TXT",
    "AWK '{print NF \"[\" $1 \"]\"}' T.TXT",
    "AWK '{ n = n + 1 } ; END { print n }' A.TXT",
    "AWK '$1 > 9' N.TXT",
    "AWK '$1 == 7 {print \"seven\"} $1 {print \"t\", $1}' N.TXT",
    "AWK '{print $1 + 0, -$1}' N.TXT",
    "AWK '{print ($1 < \"9\")}' N.TXT",
    "AWK '{s += $1} END {print s}' N.TXT",
    "AWK 'BEGIN {s = 0} {s += $2} END {print s, NR}' BIG.TXT",
    "AWK 'NR % 100 == 0 {print $1, $2 * $3}' BIG.TXT",
    # ---- phase 2: statements
    "AWK '{if ($1) print}' A.TXT",
    "AWK 'BEGIN {for (i = 1; i <= 5; i++) print i}'",
    "AWK '{if ($2 > 4) print $1; else print \"no\"}' S.TXT",
    "AWK '{for (i = NF; i > 0; i--) printf \"%s \", $i; print \"\"}' A.TXT",
    "AWK 'BEGIN {while (i < 3) {i++; print i}}'",
    "AWK 'BEGIN {do {k++} while (k < 5); print k}'",
    "AWK 'BEGIN {for (;;) {n++; if (n > 4) break}; print n}'",
    "AWK 'BEGIN {for (i = 0; i < 6; i++) {if (i % 2) continue; print i}}'",
    "AWK 'NR == 2 {next} {print NR}' S.TXT",
    "AWK '{print; if (NR == 2) exit} END {print \"end\", NR}' S.TXT",
    "AWK 'BEGIN {print \"a\"; exit; print \"b\"} END {print \"c\"}' A.TXT",
    "AWK 'BEGIN {if (1) if (0) print \"a\"; else print \"b\"}'",
    "AWK 'BEGIN {x = 3; if (x > 2) {print \"big\"} else {print \"small\"}}'",
    "AWK '{ if ($2 > 4) { n++ } } END { print n }' S.TXT",
    "AWK 'BEGIN {for (i = 1; i <= 100; i++) s = s \"x\"; print length(s)}'",
    "AWK 'BEGIN {for (i = 1; i <= 300; i++) t = t + length(i \"\"); print t}'",
    "AWK '{print \"a\\nb\"}' S.TXT",
    # printf, functions
    "AWK 'BEGIN {printf \"%d|%5d|%-5d|%05d|%s|%x\\n\", 42, 42, 42, 42, \"hi\", 255}'",
    "AWK 'BEGIN {printf(\"%d-%d\\n\", 1, 2); printf \"%s\\n\", \"x\"}'",
    "AWK '{printf \"%-8s%4d\\n\", $1, $2 * $3}' S.TXT",
    "AWK 'BEGIN {print toupper(\"abc\"), tolower(\"XyZ\"), toupper(12) + 1}'",
    "AWK '{print substr($1, 2, 3), index($0, \"s\")}' S.TXT",
    "AWK -f I.AWK",
    "AWK -f F.AWK",
    # patterns
    "AWK '/^[ap]/' S.TXT",
    "AWK '/s$/' S.TXT",
    "AWK '$1 ~ /^p.*s$/ {print $1}' S.TXT",
    "AWK '$2 ~ /^[^0-4]/' S.TXT",
    "AWK '{print ($1 ~ \"p.u\")}' S.TXT",
    "AWK '/a.b/' A.TXT",
    "AWK '$1 ~ \"a*\"' A.TXT",
    "AWK -f R.AWK S.TXT",
    # -f, -v
    "AWK -f P.AWK S.TXT",
    "AWK -f L.AWK",
    "AWK -f W.AWK A.TXT",
    "AWK -v x=5 'BEGIN {print x + 1}'",
    "AWK -v 'msg=hi there' 'BEGIN {print msg}'",
    "AWK -v n=3 -v s=ab 'BEGIN {for (i = 0; i < n; i++) printf \"%s\", s; print \"\"}'",
    "AWK -F, -v OFS=: '{print $1, $2}' C.CSV",
    "AWK -v FS=, '{print $2}' C.CSV",
    "AWK -v 'x=a\\tb' 'BEGIN {print x}'",
]

# what AWK says itself (awk differs, or has nothing like it)
OWN = [
    ("AWK", "AWK [-F c] [-v x=val] [-o file] 'program' (or -f file) names - HELP AWK\n"),
    ("AWK -q '{print}' A.TXT", "AWK [-F c] [-v x=val] [-o file] 'program' (or -f file) names - HELP AWK\n"),
    ("AWK '{print}'", "AWK: name the files to read\nAWK [-F c] [-v x=val] [-o file] 'program' (or -f file) names - HELP AWK\n"),
    ("AWK '{print}' NOPE.TXT", "No file matches.\n"),
    ("AWK '{print $1' A.TXT", "AWK: the program ends too soon near: \n"),
    ("AWK 'BEGIN {print 1' A.TXT", "AWK: the program ends too soon near: \n"),
    ("AWK 'BEGIN {print 1;' A.TXT", "AWK: a } is missing near: \n"),
    ("AWK '{print $1)}' A.TXT", "AWK: this is not understood near: )}\n"),
    ("AWK '{print (1}' A.TXT", "AWK: a ) is missing near: }\n"),
    ("AWK '{print 1 +}' A.TXT", "AWK: this is not understood near: }\n"),
    ("AWK '{print 3.5}' A.TXT", "AWK: whole numbers only (SAWK does decimals) near: 3.5}\n"),
    ("AWK '/a(b)/' A.TXT", "AWK: ( ) | in a pattern come later\n"),
    ("AWK '$1 ~ \"a|b\"' A.TXT", "AWK: ( ) | in a pattern come later\n"),
    ("AWK '{print $1 > \"x\"}' A.TXT", "AWK: put a comparison after print in ( ) near: > \"x\"}\n"),
    ("AWK '{NR = 1}' A.TXT", "AWK: NR, NF, FNR, FILENAME cannot be changed yet near: = 1}\n"),
    ("AWK '{$1 = \"x\"}' A.TXT", "AWK: $n = value comes in a later version near: = \"x\"}\n"),
    ("AWK '{3 = x}' A.TXT", "AWK: only a variable can be given a value near: = x}\n"),
    ("AWK '{print 1/0}' A.TXT", "AWK: division by zero\n"),
    ("AWK '{print $(-1)}' A.TXT", "AWK: a field number below 0\n"),
    ("AWK '{print \"x}' A.TXT", "AWK: a \" is not closed near: \"x}\n"),
    ("AWK '{print 1 # x}' A.TXT", "AWK: the program ends too soon near: \n"),
    ("AWK '{print 1 @ x}' A.TXT", "AWK: AWK cannot use this character near: @ x}\n"),
    ("AWK '{print} A.TXT", "AWK: the program's ' is not closed\n"),
    ("AWK -f NONE.AWK A.TXT", "AWK: cannot find the program file\n"),
    ("AWK -v x 'BEGIN {print}'", "AWK: -v takes name=value\n"),
    ("AWK -v NR=3 'BEGIN {print}'", "AWK: NR, NF, FNR, FILENAME cannot be changed yet near: \n"),
    ("AWK 'BEGIN {break}'", "AWK: break or continue outside a loop near: break}\n"),
    ("AWK 'BEGIN {next}'", "AWK: next is not for BEGIN or END near: next}\n"),
    ("AWK 'BEGIN {print substr(1)}'", "AWK: wrong number of values for a function near: )}\n"),
    ("AWK 'BEGIN {print split(1)}'", "AWK: split comes in a later version near: split(1)}\n"),
    ("AWK 'BEGIN {do x++}'", "AWK: a do needs its while near: }\n"),
    ("AWK 'BEGIN {for (i = 1 i < 2; i++) x}'", "AWK: a ; is missing near: ) x}\n"),
    ("AWK 'BEGIN {if 1 print}'", "AWK: a ( is missing near: 1 print}\n"),
    ("AWK 'BEGIN {printf \"%d %s|%%|%q\\n\", 7}'", "7 |%|%q\n"),
    ("AWK 'BEGIN {FS = \"ab\"} {print}' A.TXT", "AWK: FS must be one character in AWK\n"),
    # whole numbers: what awk would print as decimals
    ("AWK '{print $3 / $2}' S.TXT", "3\n0\n0\n"),
    ("AWK 'BEGIN {print 7 / 2, -7 / 2}'", "3 -3\n"),
    ("AWK '{print $1 + 0, $1 * 2}' D.TXT", "3 6\n1 2\n0 0\n"),
    # names by DIR's rules: the card's order; a folder
    ("AWK 'FNR == 1 {print FILENAME}' *.TXT", "A.TXT\nS.TXT\nT.TXT\nN.TXT\nD.TXT\nLONG.TXT\nBIG.TXT\n"),
    ("AWK '/lot/ {print FILENAME \": \" $0}' DOCS", "NOTE.TXT: lot of words\n"),
]


def mac_awk(cmd, d):
    r = subprocess.run(['/bin/sh', '-c', 'awk ' + cmd.split(' ', 1)[1]], cwd=d, capture_output=True, text=True,
                       stdin=subprocess.DEVNULL)
    return r.stdout


def main():
    ok = True
    def report(label, e):
        nonlocal ok
        print('%s: %s' % (label, 'OK' if not e else 'FAIL')); [print('    ' + x) for x in e]; ok &= not e
    kimg, ksyms = build.kernel()
    mem, syms, boot = build.build(kimg)
    awk = dict(build.samples())[b'AWK     PRG']
    awksyms = build.assemble('awk')[1]
    cf, e2k, st = P1.installed(mem, 16384)
    def put(m):
        for n, dt in FILES.items():
            p = os.path.join(m, *n.split('/'))
            os.makedirs(os.path.dirname(p), exist_ok=True)
            open(p, 'wb').write(dt)
        open(os.path.join(m, 'AWK.PRG'), 'wb').write(awk)
    img, _ = P2.mac(V.image(cf, 16384), put)
    P1.load_image(cf, img)
    d = tempfile.mkdtemp()
    for n, dt in FILES.items():
        p = os.path.join(d, *n.split('/'))
        os.makedirs(os.path.dirname(p), exist_ok=True)
        open(p, 'wb').write(dt.replace(b'\r', b''))      # (AWK drops a CR before an LF; awk keeps it)

    cmds = SAME + [c for c, w in OWN]
    assert all(len(c) <= 79 for c in cmds), [c for c in cmds if len(c) > 79]   # LTOS's command line
    b = V.Elf2K(cf, keys=b'', later=[('LTOS> ', (c + '\r').encode()) for c in cmds] + [('LTOS> ', b'MON\r')])
    marks, seen = [], 0
    b.boot_rom(cap=1)
    while True:                                         # the instructions each command took
        r = b.run(200_000, stop=0x8003)
        n = b.text().count('LTOS> ')
        if n > seen: marks.append(b.steps); seen = n
        if r != 'cap': break
        if b.steps - (marks[-1] if marks else 0) > 300_000_000:      # no prompt for ~30 minutes of the Elf2K's
            report('stuck after %r' % (cmds[len(marks) - 2] if len(marks) > 1 else 'the boot'), [repr(b.text()[-400:])])
            break
    t = b.text()
    if '-v' in sys.argv: print(t)
    def one(c):
        try: return P2.session_out(t, c + '\r').replace('\r\n', '\n').lstrip('\n')
        except ValueError: return '(not run - the session ended: %s, %r)' % (r, t[-300:])
    got = {c: one(c) for c in cmds}

    e = []
    for c in SAME:
        w = mac_awk(c, d)
        if got[c] != w:
            e.append('%s\n        AWK: %r\n        awk:  %r' % (c, got[c][:300], w[:300]))
    report('AWK and the Mac\'s awk print the same: %d programs' % len(SAME), e)
    e = []
    for c, w in OWN:
        if got[c] != w: e.append('%s\n        AWK: %r\n        want: %r' % (c, got[c], w))
    report('AWK\'s own answers (whole numbers; what it cannot do yet, said; mistakes in a program): %d' % len(OWN), e)
    if r != 'stop': report('MON at the end', ['%s: %r' % (r, t[-300:])])

    # a screen at a time: 30 lines, a key after 22; Q stops (END not run)
    b2, st2, t2 = P3.session(cf, b'', later=[('LTOS> ', b"AWK '{print} END {print \"end\"}' LONG.TXT\r"),
                                               ('Q stops --', b' '), ('LTOS> ', b"AWK '{print} END {print \"end\"}' LONG.TXT\r"),
                                               ('Q stops --', b'Q'), ('LTOS> ', b'MON\r')], cap=400_000_000)
    e = []
    parts = t2.split("AWK '{print} END {print \"end\"}' LONG.TXT")
    if len(parts) != 3: e.append('%r' % t2[-500:])
    else:
        a, q = parts[1], parts[2]
        if a.count('line ') != 30 or 'end' not in a or a.count('-- more') != 1: e.append('a key goes on: %r' % a[:2000])
        if q.count('line ') != 22 or 'end\r' in q: e.append('Q stops: %r' % q[:2000])
    report('a screen at a time: a key after 22 lines goes on; Q stops (no END)', e)

    # leftover RAM: NR..OFS's name places (0-5, never written by AWK) hold names an earlier program left there - the
    # program's own w, x, NF... are still its own (on the Elf2K, a 'w' left at $797C made w = NF: "cannot be changed")
    LC = ["AWK '{ w = w + NF; x++ } END { print w, x }' A.TXT", "AWK -v w=5 'BEGIN { print w + 1 }'"]
    def junk(M):
        for i, n in enumerate([b'w', b'w', b'x', b'NF', b'w', b'x']):
            M[awksyms['VNAMES'] + 12 * i:awksyms['VNAMES'] + 12 * i + 12] = (n + b'\0' * 12)[:12]
    b4, st4, t4 = P3.session(cf, b'', later=[('LTOS> ', (c + '\r').encode()) for c in LC] + [('LTOS> ', b'MON\r')],
                             ram=junk, cap=400_000_000)
    e = []
    for c in LC:
        w = mac_awk(c, d); g = P2.session_out(t4, c + '\r').replace('\r\n', '\n').lstrip('\n')
        if g != w: e.append('%s\n        AWK: %r\n        awk:  %r' % (c, g, w))
    report('names an earlier program left in RAM are not taken for NR..OFS', e)

    # ---- -o NAME: the output into a file (Y / N to replace; sectors and clusters; a folder; nothing on a failure)
    import verify_phase5 as P5
    awkbig = mac_awk("AWK '{print}' BIG.TXT", d).encode()
    OC = [("AWK -o OUT.TXT '{print $1, $3}' S.TXT", None),
          ("AWK -o OUT.TXT '{print $2}' S.TXT", 'Y'),
          ("AWK -o OUT.TXT '{print \"no\"}' S.TXT", 'N'),
          ("AWK -o BIGOUT.TXT '{print}' BIG.TXT", None),
          ("AWK -o DOCS/OUT2.TXT 'END {print NR}' A.TXT", None),
          ("AWK -o EMPTY.TXT '/zzz/' A.TXT", None),
          ("AWK -o C.CSV -F, '{print $1}' C.CSV", 'Y'),
          ("AWK -o ERR.TXT '{print} NR == 400 {print 1 / 0}' BIG.TXT", None),
          ("AWK -o DOCS '{print}' A.TXT", None),
          ("AWK -o 'BEGIN {print 1}'", None)]
    rc0, fr0 = P2.fsck_free(V.image(cf, 16384))
    later = []
    for c, yn in OC:
        later.append(('LTOS> ', (c + '\r').encode()))
        if yn: later.append(('(Y/N) ', yn.encode()))
    b3, st3, t3 = P3.session(cf, b'', later=later + [('LTOS> ', b'MON\r')], rtc=P3.clock(), cap=900_000_000)
    if '-v' in sys.argv: print(t3)
    img = V.image(cf, 16384)
    _, fl = P2.mac(img, P5.walk)
    rc, fr = P2.fsck_free(img)
    o = {c: P2.session_out(t3, c + '\r').replace('\r\n', '\n').lstrip('\n') for c, yn in OC}
    e = []
    def want(c, w):
        if o[c] != w: e.append('%s\n        AWK: %r\n        want: %r' % (c, o[c], w))
    out1, out2 = mac_awk("AWK '{print $1, $3}' S.TXT", d), mac_awk("AWK '{print $2}' S.TXT", d)
    want(OC[0][0], 'Saved OUT.TXT, %d bytes.\n' % len(out1))
    want(OC[1][0], 'OUT.TXT is already on the card - replace it? (Y/N) Y\nSaved OUT.TXT, %d bytes.\n' % len(out2))
    want(OC[2][0], 'OUT.TXT is already on the card - replace it? (Y/N) N\nNothing written.\n')
    want(OC[3][0], 'Saved BIGOUT.TXT, %d bytes.\n' % len(awkbig))
    want(OC[4][0], 'Saved OUT2.TXT, 2 bytes.\n')
    want(OC[5][0], 'Saved EMPTY.TXT, 0 bytes.\n')
    want(OC[6][0], 'C.CSV is already on the card - replace it? (Y/N) Y\nSaved C.CSV, 14 bytes.\n')
    want(OC[7][0], 'AWK: division by zero\n')
    want(OC[8][0], 'DOCS is a folder.\n')
    want(OC[9][0], "AWK [-F c] [-v x=val] [-o file] 'program' (or -f file) names - HELP AWK\n")
    for n, w in (('OUT.TXT', out2.encode()), ('BIGOUT.TXT', awkbig), ('DOCS/OUT2.TXT', b'4\n'), ('EMPTY.TXT', b''),
                 ('C.CSV', b'name\nbolt\nnut\n')):
        if fl.get(n) != w: e.append('%s on the card: %r' % (n, (fl.get(n) or b'(missing)')[:80]))
    if 'ERR.TXT' in fl: e.append('ERR.TXT was saved')
    if rc != 0: e.append('fsck_msdos %d' % rc)
    used = sum((len(fl[n]) + 511) // 512 for n in ('OUT.TXT', 'BIGOUT.TXT', 'DOCS/OUT2.TXT')) + (len(fl['C.CSV']) + 511) // 512 \
        - (len(FILES['C.CSV']) + 511) // 512
    if fr0[1] - fr[1] != used: e.append('free clusters %d -> %d: %d taken, %d expected (clusters lost?)' % (fr0[1], fr[1], fr0[1] - fr[1], used))
    report('-o: a new file, replaced (Y), kept (N), 17 KB (many sectors), into a folder, empty, its own input; '
           'a failure saves nothing and gives its clusters back; fsck clean', e)

    big = [(c, (marks[i + 1] - marks[i]) / 93000) for i, c in enumerate(cmds) if 'BIG.TXT' in c and i + 1 < len(marks)]
    for c, s in big: print('    %-62s %5.1f s on the Elf2K' % (c, s))
    print('LTOS AWK: %s' % ('ALL PASS' if ok else 'FAILURES'))
    return ok


if __name__ == '__main__':
    sys.exit(0 if main() else 1)
