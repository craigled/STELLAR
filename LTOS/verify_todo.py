# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""TODO.PRG on the simulated Elf2K, its clock at Monday 2026-11-30. One boot: tasks added from the command line
(-u, -t with YYYY-MM-DD, T, +n, MM-DD this year and next), -l (numbered, "(today)" "(overdue)", the counts),
-d, -r, bad dates, no such task, usage, -b SHOP (.TXT added); the whole screen (Down, Space, A with no date,
U, T +1, E with Backspace, D + Y, T emptied, ? the keys, ^Q saves); -c; a file made by hand with odd lines; a full list
and one too long. The Mac then reads every list back, byte for byte, and fsck.
Before those, in the web Elf2K (screens()): the 24 x 80 terminal's last two rows after every key, question and answer -
the question alone on row 23, gone once answered or dropped; the keys' row 24 whole; nothing over 79 characters.

    python3 LTOS/verify_todo.py [-v] [-s]      (-s: screens() alone)
"""
import os, re, sys, time
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import verify_phase0 as V
import verify_phase1 as P1
import verify_phase2 as P2
import verify_phase3 as P3
import build

L = lambda *x: b''.join(l.encode() + b'\r\n' for l in x)
LONG = 'This task has far more words in it than TODO keeps for one task, so the end goes'
ODD = (b'no box task\r\n\r\n   \t  \r\n[X] 2026-01-01 ! old one\r\n[ ]\t2026-12-24   !   tabs and spaces   \r\n'
       b'!important not urgent\nTake bins out\n[*] done star\n2026-13-01 not a date\n[ ] ' + LONG.encode() +
       b'\n[x]\nlast line no newline')
# the list as it is before TODO -d 2, numbered; then what each when shows (the overdue first), today Monday 2026-11-30
LN = {1: '  1 [ ] 2026-12-01 ! Ring the bank', 2: '  2 [ ] 2026-11-20   Pay the gas bill  (overdue)',
      3: '  3 [ ] 2026-11-30   Water the plants  (today)', 4: '  4 [ ] 2026-12-03   Post the parcel',
      5: '  5 [ ] 2026-12-25   Christmas dinner', 6: '  6 [ ] 2027-01-05   Return library books',
      7: '  7 [ ]              Buy stamps'}
WHEN = [('TODO -l today', [2, 3]), ('TODO -l TOMORROW', [2, 1]), ('TODO -l week', [2, 1, 3, 4]),
        ('TODO -l nextweek', [2]), ('TODO -l overdue', [2]), ('TODO -l month', [2, 3]), ('TODO -l +30', [2, 1, 3, 4, 5]),
        ('TODO -l 12-01 12-24', [2, 1, 4]), ('TODO -l 2027-01-05', [2, 6]), ('TODO -l t', [2, 3]),
        ('TODO -l undone', [2, 1, 3, 4, 5, 6, 7])]
FULL = L(*['[ ] task %02d' % k for k in range(50)])
TOOMANY = L(*['[ ] task %02d' % k for k in range(51)])

K = 'Space done  A add  E edit  T date  D del  C clear  F show  ? keys  ^Q quit'
DOWN, UP, ESC, BS = '\x1b[B', '\x1b[A', '\x1b', '\x08'


def screens(report):
    """Rows 23 and 24 after each key or answer (websteps.cjs, its clock at 2027-01-01), as verify_ltplan.py does it."""
    import webcard as W
    four = L('[ ] 2027-01-01 One', '[ ] 2027-01-05 Two', '[ ] Three', '[x] 2026-12-20 Old', '[x] Older')
    def go(files, cmd, st, before=()):
        """cmd typed, then each step's keys -> [the screen a while after each], the first before any"""
        s = [('LTOS> ', c + '\r') for c in before] + [('LTOS> ', cmd + '\r'), ('^Q quit', '')] + [('@2.5', k) for k in st] + [('@2.5', '')]
        W.steps(files, s, env=dict(WEBSTEPS_CLOCK='10:00:00', WEBSTEPS_DATE='2027-01-01', WEBSTEPS_ALL='1'))
        g = W.steps.got; n = len(before) + 2
        out, sc, at = [], W.Screen(), g['text'].rindex('LTOS> ' + cmd, 0, g['pos'][n - 1])
        for p in g['pos'][n:n + len(st) + 1]: sc.feed(g['text'][at:p]); at = p; out.append(sc.text())
        return out
    def check(files, cmd, steps, before=()):
        """steps: (keys, row 23 after them; None: another screen)"""
        got = go(files, cmd, [k for k, _ in steps], before)
        e = [] if got[0][22:] == ['', K] else ['at first: %r' % got[0][22:]]
        for (k, q), s in zip(steps, got[1:]):
            if q is not None and s[22:] != [q, K]: e.append('after %r: %r, want %r' % (k, s[22:], q))
        return e, got
    D, BAD, TRY = 'Due date (Enter: none):', 'Not a date - YYYY-MM-DD, MM-DD, T or +n (Enter: none):', 'Try today tomorrow week nextweek month overdue undone +n:'
    SHOW = TRY.replace('Try', 'Due'); REM, CLR = 'Remove this task? Y/N', 'Clear the done tasks? Y/N'
    w59 = 'W' * 59
    steps = [('t', D + ' 2027-01-01'), (BS * 5 + '01-03\r', ''), ('t', D + ' 2027-01-03'), (ESC, ''), ('t', D + ' 2027-01-03'), (BS * 10 + '\r', ''),
             ('t', D), ('someday999\r', BAD + ' someday999'), (ESC, ''), ('t', D), ('soon\r', BAD + ' soon'), (BS * 4 + 'T\r', ''),
             (UP * 4, ''), ('e', 'Task: One'), ('!\r', ''), ('e', 'Task: One!'), (ESC, ''), ('e', 'Task: One!'), (BS * 4 + '\r', ''),
             ('e', 'Task: One!'), (BS * 4 + w59 + 'xx', 'Task: ' + w59), ('\r', ''),
             ('a', 'New task:'), (ESC, ''), ('a', 'New task:'), ('\r', ''), ('a', 'New task:'), ('Four\r', D), (ESC, ''), ('a', 'New task:'), ('Four\r', D), ('\r', ''),
             ('a', 'New task:'), (w59 + '\r', D), ('x\r', BAD + ' x'), (BS + '+1\r', ''),
             ('u', ''), (' ', ''), (' ', ''), (DOWN, ''), (UP, ''),
             ('d', REM), ('n', ''), ('d', REM), (ESC, ''), ('d', REM), ('y', ''),
             ('f', SHOW), (ESC, ''), ('f', SHOW), ('week\r', ''), ('f', SHOW), ('x' * 25 + '\r', TRY + ' ' + 'x' * 21), (ESC, ''), ('f', SHOW), ('no\r', TRY + ' no'),
             (BS * 2 + '2027-01-01 2027-01-31', TRY + ' 2027-01-01 2027-01-31'), ('\r', ''), ('f', SHOW), ('overdue\r', ''),
             ('t', ''), ('e', ''), ('d', ''), ('f', SHOW), ('\r', ''),
             ('c', CLR), ('n', ''), ('c', CLR), (ESC, ''), ('c', CLR), ('y', ''), ('c', 'No done tasks to clear.'), (DOWN, ''),
             ('c', 'No done tasks to clear.'), ('t', None), (ESC, ''), ('c', 'No done tasks to clear.'), ('?', None), ('x', '')]
    e, got = check({'/TODO.TXT': four}, 'TODO', steps)
    report('%d keys and answers on the screen: the question alone on row 23, gone when answered or dropped; the keys\' row whole' % len(steps), e)
    e, _ = check({'/FULL.TXT': FULL}, 'TODO -b FULL', [('a', 'The list is full (50 tasks): C clears the done ones.'), (DOWN, '')])
    e2, _ = check({'/TODO.TXT': four}, 'TODO', [('u', ''), ('\x11', 'Not saved: the card or the folder may be full. ^Q again quits all the same.'), (DOWN, '')], ['PROTECT /TODO.TXT'])
    report('a full list; one that cannot be saved (PROTECT): the message on row 23, gone at the next key', e + e2)
    cmds = ['TODO -l someday', 'TODO -x', 'TODO -t soon x', 'TODO -r 99', 'TODO -b FULL x', 'TODO ' + w59, 'TODO -b TOOMANY -l']
    r, _ = W.run({'/TODO.TXT': four, '/FULL.TXT': FULL, '/TOOMANY.TXT': TOOMANY}, cmds)
    report('no message at the prompt over 79 characters', ['%s: %d: %r' % (c, len(l), l) for c in cmds for l in r[c] if len(l) > 79] + ['%s: nothing' % c for c in cmds if not r[c]])


def main():
    v = '-v' in sys.argv
    ok = True
    def report(label, e):
        nonlocal ok
        print('%s: %s' % (label, 'OK' if not e else 'FAIL')); [print('    ' + x) for x in e[:12]]; ok &= not e
    _, syms = build.assemble('todo')
    report('TODO.PRG fits (code to $%04X, the tasks from $%04X; variables $%04X-$%04X)' % (syms['CEND'], syms['RECS'], syms['VARS'], syms['VEND']),
           [] if syms['CEND'] <= syms['RECS'] and syms['FUND'] < syms['VARS'] and syms['VEND'] <= 0x7C00 else ['the code ends at $%04X, the variables at $%04X' % (syms['PEND'], syms['VEND'])])

    screens(report)
    if '-s' in sys.argv: return ok                          # (-s: those alone)
    kimg, _ = build.kernel()
    mem, _, _ = build.build(kimg)
    n = 16384
    cf, e2k, st = P1.installed(mem, n)
    def put(m):
        b = os.path.join(m, 'BIN')
        if not os.path.isdir(b): os.mkdir(b)
        open(os.path.join(b, 'TODO.PRG'), 'wb').write(build.prg('todo'))
        for nm, d in (('ODD.TXT', ODD), ('FULL.TXT', FULL), ('TOOMANY.TXT', TOOMANY)): open(os.path.join(m, nm), 'wb').write(d)
    img, _ = P2.mac(V.image(cf, n), put)
    P1.load_image(cf, img)

    P = 'LTOS> '
    cmds1 = ['TODO -l', 'TODO Buy stamps', 'TODO -u -t 2026-12-01 Ring the bank', 'TODO -t t Water the plants',
             'TODO -t 2026/11/20 Pay the gas bill', 'TODO -t +3 Post the parcel', 'TODO -t 12-25 Christmas dinner',
             'TODO -t 01-05 Return library books', 'TODO -l'] + [c for c, w in WHEN] + ['TODO -d 2', 'TODO -l > L.TXT', 'TODO -d 7',
             'TODO -t 2026-02-29 Leap', 'TODO -t today2 x', 'TODO -r 99', 'TODO -x', 'TODO -u', 'TODO -b SHOP Milk',
             'TODO -b /SHOP.TXT -l', 'TODO -l someday', 'TODO -b SHOP -l today']
    later = [(P, c.encode() + b'\r') for c in cmds1]
    keys = (b'\x1b[B' + b' ' + b'a' + b'Fix the Q LED\r' + b'\r' + b'u' + b't' + b'+1\r' + b'e' + b'\x08\x7f\x08' +
            b'LEDs\r' + b'\x1b[B' + b'd' + b'y' + b't' + b'\x08' * 10 + b'\r' + b'f' + b'someday\r' + b'\x08' * 7 +
            b'week\r' + b'?' + b'x' + b'\x11')
    later += [(P, b'TODO\r'), ('^Q quit', keys)]
    cmds2 = ['TODO -c', 'TODO -c', 'TODO -r 1', 'TODO -b ODD -l', 'TODO -b ODD -c', 'TODO -b FULL x', 'TODO -b TOOMANY -l']
    later += [(P, c.encode() + b'\r') for c in cmds2]
    later += [(P, b'TODO -b EMPTY\r'), ('^Q quit', b'a'), ('New task: ', b'\x1b'), ('\x1b[?25l', b'\x11')]
    later += [(P, b'MON\r')]
    b = V.Elf2K(cf, keys=b'', later=later)
    b.rtc = P3.clock(26, 11, 30)
    stat = []
    f0 = b.u.feed
    def feed():
        k = len(b.u.later)
        if k and b.u.later[0][0] == P:
            f0()
            if len(b.u.later) < k: stat.append(b.c.M[0x033F])
        else: f0()
    b.u.feed = feed
    t0 = time.time()
    s = b.boot_rom(40_000_000_000)
    raw = b.text().replace('\r', '')
    t = re.sub(r'\x1b\[[0-9;?]*[A-Za-z]', '', raw)
    if v: print(t[-6000:])
    parts = re.split(r'(?m)^LTOS> ', raw)[1:]
    res = []
    for k, p in enumerate(parts):
        c, _, body = p.partition('\n')
        res.append((c, body, stat[k + 1] if k + 1 < len(stat) else None))
    def seg(cmd, i=0):
        m = [r for r in res if r[0] == cmd]
        return m[i] if len(m) > i else ('', '', None)
    plain = lambda x: re.sub(r'\x1b\[[0-9;?]*[A-Za-z]', '', x)
    print('(%.0f s on the Mac)' % (time.time() - t0))
    e = [] if s == 'stop' else ['the end: %s %r' % (s, t[-400:])]

    c, body, rc = seg('TODO -l')
    if body != 'Nothing to do.\n' or rc != 0: e.append('-l, no list: %r %r' % (body, rc))
    for cmd, txt in (('TODO Buy stamps', 'Buy stamps'), ('TODO -u -t 2026-12-01 Ring the bank', 'Ring the bank'),
                     ('TODO -t +3 Post the parcel', 'Post the parcel')):
        c, body, rc = seg(cmd)
        if body != 'Added: %s\n' % txt or rc != 0: e.append('%s: %r %r' % (cmd, body, rc))
    c, body, rc = seg('TODO -l', 1)
    want = ('  1 [ ] 2026-12-01 ! Ring the bank\n'
            '  2 [ ] 2026-11-20   Pay the gas bill  (overdue)\n'
            '  3 [ ] 2026-11-30   Water the plants  (today)\n'
            '  4 [ ] 2026-12-03   Post the parcel\n'
            '  5 [ ] 2026-12-25   Christmas dinner\n'
            '  6 [ ] 2027-01-05   Return library books\n'
            '  7 [ ]              Buy stamps\n'
            '7 to do, 0 done, 1 overdue.\n')
    if body != want or rc != 0: e.append('-l: %r' % body)
    for cmd, want in WHEN:
        c, body, rc = seg(cmd)
        w = ''.join(LN[k] + '\n' for k in want) + '%d due then; 7 to do, 0 done, 1 overdue.\n' % len(want)
        if body != w or rc != 0: e.append('%s: %r %r' % (cmd, body, rc))
    report('add: -u, -t YYYY-MM-DD / YYYY/MM/DD, T, +3, MM-DD (12-25 this year, 01-05 next); -l in order, numbered, '
           '(today) (overdue), the counts; -l today tomorrow week nextweek overdue month +30 undone, two dates, one', e)

    e = []
    c, body, rc = seg('TODO -d 2')
    if body != 'Done: Pay the gas bill\n' or rc != 0: e.append('-d 2: %r %r' % (body, rc))
    c, body, rc = seg('TODO -d 7')
    if body != 'Done already: Pay the gas bill\n' or rc != 0: e.append('-d 7: %r %r' % (body, rc))
    c, body, rc = seg('TODO -l > L.TXT')
    if body != '6 to do, 1 done.\n': e.append('-l > L.TXT on the screen: %r' % body)
    for cmd in ('TODO -t 2026-02-29 Leap', 'TODO -t today2 x'):
        c, body, rc = seg(cmd)
        if not body.startswith('Not a date') or rc != 1: e.append('%s: %r %r' % (cmd, body, rc))
    c, body, rc = seg('TODO -r 99')
    if not body.startswith('There is no such task') or rc != 1: e.append('-r 99: %r %r' % (body, rc))
    c, body, rc = seg('TODO -l someday')
    if not body.startswith('When? today') or rc != 1: e.append('-l someday: %r %r' % (body, rc))
    c, body, rc = seg('TODO -b SHOP -l today')
    if body != 'Nothing due then. 1 to do, 0 done.\n' or rc != 1: e.append('SHOP -l today: %r %r' % (body, rc))
    for cmd in ('TODO -x', 'TODO -u'):
        c, body, rc = seg(cmd)
        if not body.startswith('Usage:') or rc != 1: e.append('%s: %r %r' % (cmd, body, rc))
    c, body, rc = seg('TODO -b /SHOP.TXT -l')
    if body != '  1 [ ]              Milk\n1 to do, 0 done.\n': e.append('SHOP: %r' % body)
    report('-d (and done already), -l > file, bad dates (2026-02-29, today2), no task 99, usage ($? 1); -b SHOP '
           'makes /SHOP.TXT', e)

    e = []
    scr = [p for p in parts if p.startswith('TODO\n')]
    scr = scr[0] if scr else ''
    if '\x1b[7m TODO \x1b[0m  /TODO.TXT   6 to do, 1 done' not in scr: e.append('the top line: %r' % plain(scr)[:300])
    if 'Monday 2026-11-30' not in scr: e.append('no date on the top line')
    if '\x1b[1m2026-11-30\x1b[0m' not in scr: e.append('today not bold: %r' % scr[:600])
    if 'Try today' not in scr or '  Showing: \x1b[1mweek\x1b[0m   (F and Enter: all)' not in scr:
        e.append('F: %r' % plain(scr)[-600:])
    if 'Saved /TODO.TXT: 5 to do, 2 done.' not in scr: e.append('the end: %r' % plain(scr)[-300:])
    c, body, rc = seg('TODO -c')
    if body != 'Cleared 2 done tasks.\n' or rc != 0: e.append('-c: %r %r' % (body, rc))
    c, body, rc = seg('TODO -c', 1)
    if body != 'No done tasks to clear.\n' or rc != 0: e.append('-c again: %r %r' % (body, rc))
    c, body, rc = seg('TODO -r 1')
    if body != 'Removed: Ring the bank\n' or rc != 0: e.append('-r 1: %r %r' % (body, rc))
    report('the screen: the top line (counts, Monday 2026-11-30), today bold, F someday (asked again) then week, ? the keys, ^Q saves; -c twice, -r 1', e)

    e = []
    c, body, rc = seg('TODO -b ODD -l')
    want = ('  1 [ ] 2026-12-24 ! tabs and spaces\n'
            '  2 [ ]              no box task\n'
            '  3 [ ]              !important not urgent\n'
            '  4 [ ]              Take bins out\n'
            '  5 [ ]              2026-13-01 not a date\n'
            '  6 [ ]              ' + LONG[:59].rstrip() + '\n'
            '  7 [ ]              last line no newline\n'
            '  8 [x] 2026-01-01 ! old one\n'
            '  9 [x]              done star\n'
            '7 to do, 2 done.\n')
    if body != want: e.append('ODD -l: %r' % body)
    c, body, rc = seg('TODO -b FULL x')
    if not body.startswith('The list is full (50 tasks)') or rc != 1: e.append('FULL: %r %r' % (body, rc))
    c, body, rc = seg('TODO -b TOOMANY -l')
    if body != 'That list has more than 50 tasks.\n' or rc != 1: e.append('TOOMANY: %r %r' % (body, rc))
    em = [p for p in parts if p.startswith('TODO -b EMPTY\n')]
    em = plain(em[0]) if em else ''
    if 'Nothing to do: A adds a task.' not in em or 'EMPTY.TXT: 0 to do, 0 done.' not in em or 'Saved' in em:
        e.append('EMPTY: %r' % em[-300:])
    report('a list made by hand (no box, blank lines, Tabs, [X] [*], ! alone, a bad date, a long line, no last LF); '
           'a full list, one too long ($? 1); an empty list, A then Esc: nothing saved', e)

    e = []
    got = {}
    def rd(m):
        for x in ('TODO.TXT', 'L.TXT', 'SHOP.TXT', 'ODD.TXT', 'FULL.TXT', 'TOOMANY.TXT', 'EMPTY.TXT', 'SHOP'):
            p = os.path.join(m, x)
            got[x] = open(p, 'rb').read() if os.path.exists(p) else None
    P2.mac(V.image(cf, n), rd)
    want = L('[ ] 2026-12-01 ! Fix the Q LEDs', '[ ] 2027-01-05 Return library books', '[ ] Christmas dinner', '[ ] Buy stamps')
    if got['TODO.TXT'] != want: e.append('/TODO.TXT: %r' % got['TODO.TXT'])
    wl = ('  1 [ ] 2026-12-01 ! Ring the bank\n  2 [ ] 2026-11-30   Water the plants  (today)\n'
          '  3 [ ] 2026-12-03   Post the parcel\n  4 [ ] 2026-12-25   Christmas dinner\n'
          '  5 [ ] 2027-01-05   Return library books\n  6 [ ]              Buy stamps\n'
          '  7 [x] 2026-11-20   Pay the gas bill\n').encode()
    if got['L.TXT'] != wl: e.append('L.TXT: %r' % got['L.TXT'])
    if got['SHOP.TXT'] != L('[ ] Milk') or got['SHOP'] is not None: e.append('SHOP: %r %r' % (got['SHOP.TXT'], got['SHOP']))
    want = L('[ ] 2026-12-24 ! tabs and spaces', '[ ] no box task', '[ ] !important not urgent', '[ ] Take bins out',
             '[ ] 2026-13-01 not a date', '[ ] ' + LONG[:59].rstrip(), '[ ] last line no newline')
    if got['ODD.TXT'] != want: e.append('ODD.TXT after -c: %r' % got['ODD.TXT'])
    if got['FULL.TXT'] != FULL or got['TOOMANY.TXT'] != TOOMANY: e.append('FULL / TOOMANY changed')
    if got['EMPTY.TXT'] is not None: e.append('EMPTY.TXT made')
    rc, _ = P2.fsck_free(V.image(cf, n))
    if rc: e.append('fsck_msdos: %d' % rc)
    report('the lists byte for byte: /TODO.TXT after the screen, -c and -r; L.TXT; /SHOP.TXT; ODD.TXT tidied by -c; '
           'FULL and TOOMANY untouched; fsck', e)
    e = []
    nc = ['TODO -b NC -t t x', 'TODO -b NC -t +1 x', 'TODO -b NC -t 12-01 x', 'TODO -b NC -t 2020-01-01 Old', 'TODO -b NC -l',
          'TODO -b NC -l week', 'TODO -b NC -l 2020-01-01']
    b = V.Elf2K(cf, keys=b'', later=[(P, c.encode() + b'\r') for c in nc] + [(P, b'MON\r')])
    b.rtc = lambda r: 0xFF                              # no clock card: the bus reads $FF
    s = b.boot_rom(10_000_000_000)
    raw = b.text().replace('\r', '')
    pp = dict((p.split('\n', 1)[0], p.split('\n', 1)[1]) for p in re.split(r'(?m)^LTOS> ', raw)[1:] if '\n' in p)
    if s != 'stop': e.append('the end: %s' % s)
    for c in nc[:3]:
        if not pp.get(c, '').startswith('Not a date'): e.append('%s: %r' % (c, pp.get(c)))
    if pp.get('TODO -b NC -l') != '  1 [ ] 2020-01-01   Old\n1 to do, 0 done.\n': e.append('-l: %r' % pp.get('TODO -b NC -l'))
    if not pp.get('TODO -b NC -l week', '').startswith('When?'): e.append('-l week: %r' % pp.get('TODO -b NC -l week'))
    if pp.get('TODO -b NC -l 2020-01-01') != '  1 [ ] 2020-01-01   Old\n1 due then; 1 to do, 0 done.\n':
        e.append('-l 2020-01-01: %r' % pp.get('TODO -b NC -l 2020-01-01'))
    report('no clock: T, +n and MM-DD are not dates, YYYY-MM-DD is; nothing overdue', e)
    e = []                                              # a Sunday: week is today alone, nextweek Monday to Sunday
    sun = ['TODO -b SU -t 12-06 a', 'TODO -b SU -t 12-07 b', 'TODO -b SU -t 12-13 c', 'TODO -b SU -t 12-14 d',
           'TODO -b SU -t 12-31 e', 'TODO -b SU -t 2027-01-01 f']
    ask = {'TODO -b SU -l week': 'a', 'TODO -b SU -l nextweek': 'bc', 'TODO -b SU -l tomorrow': 'b',
           'TODO -b SU -l month': 'abcde', 'TODO -b SU -l +25': 'abcde', 'TODO -b SU -l +26': 'abcdef'}
    b = V.Elf2K(cf, keys=b'', later=[(P, c.encode() + b'\r') for c in sun + list(ask)] + [(P, b'MON\r')])
    b.rtc = P3.clock(26, 12, 6)
    s = b.boot_rom(10_000_000_000)
    raw = b.text().replace('\r', '')
    pp = dict((p.split('\n', 1)[0], p.split('\n', 1)[1]) for p in re.split(r'(?m)^LTOS> ', raw)[1:] if '\n' in p)
    if s != 'stop': e.append('the end: %s' % s)
    for c, w in ask.items():
        got = ''.join(re.findall(r'(?m)^ +\d+ \[ \] \d{4}-\d\d-\d\d   (\w)', pp.get(c, '')))
        if got != w: e.append('%s: %r, want %r (%r)' % (c, got, w, pp.get(c)))
    report('a Sunday (2026-12-06): week = today, nextweek 12-07 to 12-13, tomorrow, month to the 31st, +25 / +26 '
           'across the year', e)
    print('\nTODO: %s' % ('ALL PASS' if ok else 'FAIL'))
    return ok


if __name__ == '__main__':
    sys.exit(0 if main() else 1)
