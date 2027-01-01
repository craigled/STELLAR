# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""LTPLAN.PRG (phase 1: one project) on the simulated Elf2K, its clock at Wednesday 2026-12-02.

Boot 1, a card with no /PLANS: -l of a project not there, -n (makes /PLANS), -n again, a bad name; the project on
the screen - four tasks added with due dates, a milestone, "comes after" (and a loop refused), a start date,
waiting, urgent, Space to doing and done (the day done), one added and removed, H (title kept, status, end, note),
^Q saves; -l; -d, -d again, -d of no such task. The Mac checks /PLANS/ELF21.PLN byte for byte.
Boot 2, with files made on the Mac: a project with lines LTPLAN does not know (kept), a duplicate number, a bad
date, X for done; a full project (40 tasks) and one too big (41). Boot 3-4 LTPSYNC, boot 5 the example projects and the timeline. fsck after each.

Before those, in the web Elf2K (screens(), a minute): what the 24 x 80 terminal shows after every question - answered,
refused or dropped with Esc, the message row is empty again and the key lines are whole; today's date never touched.

    python3 LTOS/verify_ltplan.py [-v] [--screens]        (--screens: only that part)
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
P = 'LTOS> '
ODD = (b'# my plan\r\nPROJECT: Odd one\r\nOWNER: Craig\r\nSTATUS: on hold\r\n\r\n1 Fix it\r\n'
       b'2 [X] 2026-01-01 <1 ! done long ago\r\n2 [ ] duplicate two\r\n0 [ ] zero\r\n[ ] no number\r\n'
       b'3 [~] <1,2 * >2026-02-01 = not a date\n')
FULL = L('PROJECT: Full', *['%d [ ] 2027-01-%02d task %d' % (k, k % 28 + 1, k) for k in range(1, 41)])
TOOBIG = L('PROJECT: Too many', *['%d [ ] task %d' % (k, k) for k in range(1, 42)])


def boot(cf, cmds, extra=()):
    later = [(P, c.encode() + b'\r') for c in cmds] + list(extra) + [(P, b'MON\r')]
    b = V.Elf2K(cf, keys=b'', later=later)
    b.rtc = P3.clock(26, 12, 2)
    stat = []
    f0 = b.u.feed
    def feed():
        k = len(b.u.later)
        if k and b.u.later[0][0] == P:
            f0()
            if len(b.u.later) < k: stat.append(b.c.M[0x033F])
        else: f0()
    b.u.feed = feed
    s = b.boot_rom(20_000_000_000)
    raw = b.text().replace('\r', '')
    parts = re.split(r'(?m)^LTOS> ', re.sub(r'\x1b\[[0-9;?]*[A-Za-z]', '\n', raw))[1:]
    res = []
    for k, p in enumerate(parts):
        c, _, body = p.partition('\n')
        res.append((c, body, stat[k + 1] if k + 1 < len(stat) else None))
    return s, raw, res


K1 = 'Space next  W wait  A add  E edit  T due  S start  U urgent  M milestone'
K2 = 'N note  P after  D remove  H title, status, end  L timeline  ? keys  ^Q quit'
KO = 'Enter open  A new  E edit  S stat  R report  C archive  Y sync  ? keys  ^Q quit'
UP, DOWN, ESC = '\x1b[A', '\x1b[B', '\x1b'


def screens(report):
    """The screen as it is after each key or answer (websteps.cjs, its clock at a day of ours)."""
    import webcard as W
    trip = L('PROJECT: Week in Birmingham', 'STATUS: active', 'ENDS: 2027-03-14', 'NOTE: the second weekend in March',
             '1 [x] 2026-12-04 =2026-12-04 Book the B&B', '4 [ ] 2027-01-08 * Travel', '6 [ ] 2027-01-01 Book Parking at Cork Airport')
    full = L('PROJECT: Full', *['%d [ ] 2027-02-%02d task %d' % (k, k % 28 + 1, k) for k in range(1, 41)])
    long_ = L('PROJECT: ABCDEFGHIJKLMNOPQRSTUVWXYZ1234', 'STATUS: planned', 'ENDS: 2027-03-14', '1 [ ] 2027-01-20 Only one')
    odd = L('PROJECT: ABCDEFGHIJKLMNOPQRSTUVWXYZ1234', 'STATUS: done', '1 [ ] Only one')
    twenty = {'/PLANS/Q%02d.PLN' % k: L('PROJECT: Project %d' % k, '1 [ ] 2027-02-01 One') for k in range(1, 21)}
    def go(files, day, cmd, st, first='^Q quit', before=()):
        """cmd typed, then each step's keys -> [the screen a while after each], the last text"""
        s = [('LTOS> ', c + '\r') for c in before] + [('LTOS> ', cmd + '\r'), (first, '')] + [('@2.5', k) for k in st] + [('@2.5', '')]
        go.card = W.steps(files, s, env=dict(WEBSTEPS_CLOCK='10:00:00', WEBSTEPS_DATE=day, WEBSTEPS_ALL='1'))[1]
        g = W.steps.got; z = g['text'].rindex('LTOS> ' + cmd, 0, g['pos'][len(before) + 1]); n = len(before) + 2
        out, sc, at = [], W.Screen(), z
        for p in g['pos'][n:n + len(st) + 1]: sc.feed(g['text'][at:p]); at = p; out.append(sc.text())
        return out
    def top(s, want, today):
        r = s[0]; gap = re.search(r'(\S)( +)%s$' % today, r)
        return [] if gap and len(gap.group(2)) >= 2 and len(r) == 80 and r[:gap.start(2)] == want else ['top line %r, want %r, a gap, %r' % (r, want, today)]

    # ---- a project: every question, answered and dropped
    # (keys, the question or message then on row 22 ('' none))
    steps = [('t', 'Due date (Enter: none): 2027-01-01'), ('\x08' * 5 + '1-3\r', ''), ('t', 'Due date (Enter: none): 2027-01-03'), (ESC, ''),
             ('t', 'Due date (Enter: none): 2027-01-03'), ('x\x08' + '\x08' * 10 + 'soon\r', 'Not a date - YYYY-MM-DD, MM-DD, T or +n (Enter: none): soon'),
             ('\x08' * 4 + '01-01\r', ''), ('s', 'Start date (Enter: none):'), ('T\r', ''), ('s', 'Start date (Enter: none): 2027-01-01'), (ESC, ''),
             ('a', 'New task:'), (ESC, ''), ('a', 'New task:'), ('\r', ''), ('a', 'New task:'), ('Pack\r', 'Due date (Enter: none):'), (ESC, ''),
             ('a', 'New task:'), ('Pack\r', 'Due date (Enter: none):'), ('2027-1-3\r', ''), ('d', 'Remove this task? Y/N'), ('n', ''),
             ('d', 'Remove this task? Y/N'), (ESC, ''), ('d', 'Remove this task? Y/N'), ('y', ''),
             ('e', 'Task: Travel'), ('!\r', ''), ('e', 'Task: Travel!'), (ESC, ''),
             ('p', 'Comes after (task numbers; Enter: none):'), ('1\r', ''), ('p', 'Comes after (task numbers; Enter: none): 1'),
             (' 99\r', 'Task numbers, 4 at most, not itself, no loop: 1  99'), (ESC, ''), ('u', ''), ('m', ''), ('w', ''), (' ', ''), (DOWN, ''), (UP, ''),
             ('h', 'Title: Week in Birmingham'), (ESC, ''), ('h', 'Title: Week in Birmingham'), ('\r', 'Status: P planned, A active, H on hold, D done (Enter: as it is)'),
             (ESC, ''), ('h', 'Title: Week in Birmingham'), ('\r', 'Status: P planned, A active, H on hold, D done (Enter: as it is)'),
             ('\r', 'Ends (Enter: none): 2027-03-14'), (ESC, ''), ('h', 'Title: Week in Birmingham'), ('\r', 'Status: P planned, A active, H on hold, D done (Enter: as it is)'),
             ('a', 'Ends (Enter: none): 2027-03-14'), ('\r', 'Note: the second weekend in March'), (ESC, ''),
             ('h', 'Title: Week in Birmingham'), ('\r', 'Status: P planned, A active, H on hold, D done (Enter: as it is)'), ('a', 'Ends (Enter: none): 2027-03-14'),
             ('\x08' * 5 + '04-01\r', 'Note: the second weekend in March'), ('\r', ''), ('l', None), (ESC, ''), ('?', None), (' ', '')]
    got = go({'/PLANS/TRIP.PLN': trip}, '2027-01-01', 'LTPLAN TRIP', [k for k, _ in steps])
    e = top(got[0], ' LTPLAN   TRIP  Week in Birmingham - active, ends 2027-03-14', 'Friday 2027-01-01')
    report('the top line of a project like Craig\'s: a gap before today', e)
    e = []
    for (k, q), s in zip(steps, got[1:]):
        if q is not None and s[21:] != [q.rstrip(), K1, K2]: e.append('after %r: %r' % (k, s[21:]))
    report('%d keys and answers on a project: the question alone on row 22, gone when answered or dropped; both key lines whole' % len(steps), e)
    i = [k for k, _ in steps].index('l'); e = top(got[i + 1], ' LTPLAN   TRIP  Week in Birmingham - timeline', 'Friday 2027-01-01')
    report('the timeline\'s top line', e)

    # ---- full (40 tasks), and a project that cannot be saved (PROTECT): from its screen and from the timeline
    got = go({'/PLANS/FULL.PLN': full}, '2027-01-01', 'LTPLAN FULL', ['a', DOWN])
    e = []
    if got[1][21:] != ['The project is full: 40 tasks, or as much text as a project can hold.', K1, K2]: e.append('full: %r' % got[1][21:])
    if got[2][21:] != ['', K1, K2]: e.append('the next key: %r' % got[2][21:])
    for st in (['u', '\x11', DOWN], ['u', 'l', '\x11', DOWN]):
        got = go({'/PLANS/TRIP.PLN': trip}, '2027-01-01', 'LTPLAN TRIP', st, before=['PROTECT /PLANS/TRIP.PLN'])
        a, b = got[-2], got[-1]
        if not a[21].startswith('Not saved: ') or a[22:] != [K1, K2] or 'Travel' not in ''.join(a[2:6]) or ' of 3 done' not in a[1]: e.append('not saved %r: %r' % (st, a))
        if b[21:] != ['', K1, K2]: e.append('not saved, the next key %r: %r' % (st, b[21:]))
    report('a full project; one that cannot be saved (^Q there, and on the timeline): one row, gone at the next key', e)

    # ---- a project too big for memory, one with too many tasks, none: said so (LTPLAN3.OVL), from the prompt and the overview
    e = []
    big = L('PROJECT: Big', *['%d [ ] 2027-01-01 %s' % (k, 'x' * 47) for k in range(1, 41)], *['kept %s' % ('y' * 60)] * 6)
    for f, c, w in ((big, 'LTPLAN -l BIG', 'That project is too big for memory.'), (TOOBIG, 'LTPLAN BIG', 'That project has more than 40 tasks.'),
                    (trip, 'LTPLAN NONE', 'There is no project NONE: LTPLAN -n NONE makes it.'), (trip, 'LTPLAN -d BIG 77', 'There is no such task: LTPLAN -l BIG shows their numbers.')):
        r, _ = W.run({'/PLANS/BIG.PLN': f}, [c])
        if r[c] != [w]: e.append('%s: %r' % (c, r))
    near = L('PROJECT: Big', *['%d [ ] 2027-01-01 %s' % (k, 'x' * 47) for k in range(1, 41)])
    r, _ = W.run({'/PLANS/BIG.PLN': near}, ['LTPLAN -l BIG'])
    if len(near) < 2600 or len(r['LTPLAN -l BIG']) < 41: e.append('a full project of %d bytes: %r' % (len(near), r['LTPLAN -l BIG'][:2]))
    report('too big, too many tasks, no such project or task: said; 40 tasks of 47 letters still open', e)

    # ---- long titles: every line whole, today at the end
    e = []
    for day, today in (('2027-01-01', 'Friday 2027-01-01'), ('2027-01-06', 'Wednesday 2027-01-06')):
        got = go({'/PLANS/LONGNAME.PLN': long_}, day, 'LTPLAN LONGNAME', ['l', ESC])
        n = 80 - len(today) - 2
        A = ' LTPLAN   LONGNAME  '; Z = ' - planned, ends 2027-03-14'; T = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ1234'
        cut = lambda z: A + (T if len(A + T + z) <= n else T[:n - len(A + z) - 2] + '..') + z
        for s, z in ((got[0], Z), (got[1], ' - timeline'), (got[2], Z)): e += top(s, cut(z), today)
    got = go({'/PLANS/ODD.PLN': odd}, '2027-01-06', 'LTPLAN ODD', ['h', ESC])
    e += top(got[0], ' LTPLAN   ODD  ABCDEFGHIJKLMNOPQRSTUVWXYZ1234 - done', 'Wednesday 2027-01-06')
    if got[1][21] != 'Title: ABCDEFGHIJKLMNOPQRSTUVWXYZ1234': e.append('the title itself: %r' % got[1][21])
    got = go({'/PLANS/LONGNAME.PLN': long_}, '2027-01-06', 'LTPLAN LONGNAME', ['h', ESC])
    if got[1][21] != 'Title: ABCDEFGHIJKLMNOPQRSTUVWXYZ1234': e.append('the title itself, after it was shown cut: %r' % got[1][21])
    report('a 30-letter title, on a Friday and a Wednesday: cut with ".." only when it must be, the project\'s own title unchanged', e)

    # ---- the overview: 20 projects, the last on row 22
    st = ['a', DOWN, 's', ESC, 's', 'x', 'c', 'n', DOWN]
    q = ['This list holds 20 projects.', '', 'Status: P planned, A active, H on hold, D done (Enter: as it is)', '', 'Status: P planned, A active, H on hold, D done (Enter: as it is)', '',
         'Archive it (marked done, moved to /PLANS/DONE)? Y/N', '', '']
    got = go(twenty, '2027-01-06', 'LTPLAN', st); e = top(got[0], ' LTPLAN   20 projects, 20 active', 'Wednesday 2027-01-06')
    for k, w, s in zip(st, q, got[1:]):
        if s[22:] != [w, KO] or not s[21].startswith('  Q20 '): e.append('after %r: %r' % (k, s[21:]))
    few = {f: b for f, b in twenty.items() if f < '/PLANS/Q03'}
    st = ['a', ESC, 'a', 'no!\r', '\x08' * 3 + 'NEW\r', ESC, 'a', 'q01\r', DOWN, 'a', 'NEW\r', 'A new one\r', 't']
    q = ["New project's name (8 letters or digits):", '', "New project's name (8 letters or digits):", 'A name of 8 letters or digits at most: no!', 'Its title (Enter: the name):', '',
         "New project's name (8 letters or digits):", 'There is a project of that name already.', '', "New project's name (8 letters or digits):", 'Its title (Enter: the name):']
    got = go(few, '2027-01-06', 'LTPLAN', st)
    for k, w, s in zip(st, q, got[1:]):
        if s[21:] != ['', w, KO]: e.append('after %r: %r' % (k, s[21:]))
    if got[-2][21:] != ['', K1, K2]: e.append('the new project opened: %r' % got[-2][21:])
    report('the overview, with 20 projects and with two: its questions on row 23, gone after; the 20th project and the keys left alone', e)

    # ---- N: a task's note
    N = 'Note: '
    ten = L('PROJECT: Ten', 'STATUS: active', '# kept', '1 [ ] 2027-01-10 One', '10 [ ] 2027-01-11 Ten', '@10 about ten')
    st = [('n', N), ('Long stay, row C\r', N + 'Long stay, row C'), (DOWN, N + 'about ten'), (UP, N + 'Long stay, row C'), ('n', N + 'Long stay, row C'),
          ('zz' + ESC, N + 'Long stay, row C'), ('n', N + 'Long stay, row C'), ('\x08D\r', N + 'Long stay, row D'), (DOWN, N + 'about ten'),
          ('n', N + 'about ten'), ('\x08' * 9 + '  \r', ''), ('n', N), ('\r', ''), ('n', N), ('x' * 70 + '\r', N + 'x' * 60), ('t', 'Due date (Enter: none): 2027-01-11'),
          (ESC, N + 'x' * 60), ('d', 'Remove this task? Y/N'), ('n', N + 'x' * 60), ('d', 'Remove this task? Y/N'), ('y', N + 'Long stay, row D'), ('l', None),
          (ESC, N + 'Long stay, row D'), ('\x11', None)]
    got = go({'/PLANS/TEN.PLN': ten}, '2027-01-01', 'LTPLAN TEN', [k for k, _ in st])
    e = []
    for (k, q), s in zip(st, got[1:]):
        if q is not None and s[21:] != [q.rstrip(), K1, K2]: e.append('after %r: %r' % (k, s[21:]))
    if got[0][2:4] != ['>  1 [ ] 2027-01-10    One', '  10 [ ] 2027-01-11+   Ten']: e.append('the + : %r' % got[0][2:4])
    if got[2][2:4] != ['>  1 [ ] 2027-01-10+   One', '  10 [ ] 2027-01-11+   Ten']: e.append('the + on both: %r' % got[2][2:4])
    f = go.card.read('/PLANS/TEN.PLN')
    if f != L('PROJECT: Ten', 'STATUS: active', '# kept', '@1 Long stay, row D', '1 [ ] 2027-01-10 One'): e.append('TEN.PLN: %r' % f)
    report('N: a note put in, shown when the cursor is there, changed, dropped with Esc, emptied, 60 letters at most; + in the list; gone with its task', e)
    e = []
    many = L('PROJECT: Many', *['%d [ ] 2027-01-%02d T' % (k, k + 1) for k in range(1, 11)], *['@%d %s' % (k, 'n' * 60) for k in range(1, 8)])      # 455 bytes of notes
    got = go({'/PLANS/MANY.PLN': many}, '2027-01-01', 'LTPLAN MANY', [DOWN] * 7 + ['n', 'y' * 60 + '\r', DOWN, UP, 'n', 'y' * 52 + '\r', DOWN, 'n', 'z\r', DOWN, '\x11'])
    if not got[9][21].startswith('No room for that note: a project holds 512 bytes') or got[9][22:] != [K1, K2]: e.append('no room: %r' % got[9][21:])
    if [got[k][21] for k in (10, 11, 13, 14)] != ['', '', N + 'y' * 52, ''] or not got[16][21].startswith('No room for that note'): e.append('then: %r' % [g[21] for g in got[9:18]])
    f = go.card.read('/PLANS/MANY.PLN')
    if f.count(b'@') != 8 or b'@8 ' + b'y' * 52 + b'\r\n' not in f: e.append('MANY.PLN: %r' % f)
    got = go({'/PLANS/MANY.PLN': f}, '2027-01-01', 'LTPLAN MANY', ['n', ESC, 'n', '\x08' * 3 + '\r', '\x11'])            # a full one: shorter goes in
    if go.card.read('/PLANS/MANY.PLN').count(b'@1 ' + b'n' * 57 + b'\r\n') != 1: e.append('a shorter one in a full project: %r' % go.card.read('/PLANS/MANY.PLN'))
    big = L('PROJECT: Big', *['%d [ ] 2027-01-01 %s' % (k, 'x' * 47) for k in range(1, 41)], '# ' + 'k' * 58, '@1 ' + 'q' * 60)
    got = go({'/PLANS/BIG.PLN': big}, '2027-01-01', 'LTPLAN BIG', [DOWN, 'n', 'more\r', UP, 'n', '\x08' * 60 + '\r', '\x11'])
    if not got[3][21].startswith('The project is full') or go.card.read('/PLANS/BIG.PLN').count(b'@'): e.append('a full file: %r' % got[3][21:])
    report('notes: 512 bytes a project, then said, nothing lost; a full file: one may still be shortened or taken out', e)
    e = []
    r, c = W.run({'/PLANS/TEN.PLN': ten}, ['LTPLAN -l TEN', 'LTPLAN -r TEN', 'LTPLAN -d TEN 10', 'LTPLAN -s', 'LTPLAN -t TEN TEN2'])
    if r['LTPLAN -l TEN'] != ['TEN  Ten - active', '   1 [ ] 2027-01-10    One', '  10 [ ] 2027-01-11+   Ten', '       Note: about ten', '0 of 2 done.']: e.append('-l: %r' % r['LTPLAN -l TEN'])
    i = [k for k, l in enumerate(r['LTPLAN -r TEN']) if l.startswith('  10 Ten')]
    if not i or r['LTPLAN -r TEN'][i[0] + 1] != '       Note: about ten': e.append('-r: %r' % r['LTPLAN -r TEN'])
    for f in ('TEN', 'TEN2'):
        if b'\r\n@10 about ten\r\n' not in (c.read('/PLANS/%s.PLN' % f) or b''): e.append('%s: %r' % (f, c.read('/PLANS/%s.PLN' % f)))
    report('notes in -l and -r; kept by -d, the sync with TODO and -t', e)

    # ---- E (and H) on the overview: the name and the title
    e = []
    todo = L('[x] 2027-02-01 Q01/1: One', '[ ] 2027-02-01 Q02/1: One', '[ ] my own')
    T30 = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ1234'
    fs = dict(few); fs['/TODO.TXT'] = todo; fs['/PLANS/Q02.PLN'] = L('PROJECT: ' + T30, 'STATUS: active', 'NOTE: keep me', '1 [ ] 2027-02-01 One', '2 [ ] 2027-02-02 Two', '@2 a note')
    NM, TT = 'Name (8 letters or digits): ', 'Title: '
    st = [('e', NM + 'Q01'), (ESC, ''), ('E', NM + 'Q01'), ('\r', TT + 'Project 1'), (ESC, ''), ('h', NM + 'Q01'), ('\r', TT + 'Project 1'), ('\x08one\r', ''),
          ('e', NM + 'Q01'), ('\x08' + '2\r', 'There is a project of that name already.')]
    got = go(fs, '2027-01-06', 'LTPLAN', [k for k, _ in st] + [DOWN, ESC])
    for (k, q), s in zip(st, got[1:]):
        if s[21:] != ['', q.rstrip(), KO]: e.append('after %r: %r' % (k, s[21:]))
    if 'Project one' not in got[8][2]: e.append('the new title in the list: %r' % got[8][2:5])
    if not go.card.read('/PLANS/Q01.PLN').startswith(b'PROJECT: Project one\r\nSTATUS: active\r\n'): e.append('Q01.PLN: %r' % go.card.read('/PLANS/Q01.PLN'))
    report('E and H on the projects: the title changed, the name and status kept; Esc; a name taken refused', e)
    e = []
    got = go(fs, '2027-01-06', 'LTPLAN', ['e', '\x08' * 3 + 'trip27\r', '\r', '', '', '\x11'])
    c = go.card
    if c.read('/PLANS/Q01.PLN') is not None: e.append('the old file is there still')
    f = c.read('/PLANS/TRIP27.PLN')
    if f != L('PROJECT: Project 1', 'STATUS: active', '1 [x] 2027-02-01 =2027-01-06 One'): e.append('TRIP27.PLN: %r (the tick in TODO must come in)' % f)
    got = go(fs, '2027-01-06', 'LTPLAN', [DOWN, 'e', '\x08\x08walks\r', '\x08' * 4 + '\r', '', '', '', '\x11'])
    c = go.card; f = c.read('/PLANS/QWALKS.PLN')
    if f != L('PROJECT: ' + T30[:26], 'STATUS: active', 'NOTE: keep me', '@2 a note', '1 [ ] 2027-02-01 One', '2 [ ] 2027-02-02 Two'): e.append('QWALKS.PLN: %r' % f)
    f = c.read('/TODO.TXT')
    if b'Q02/' in f or b'[ ] 2027-02-01 QWALKS/1: One' not in f or b'[ ] my own' not in f: e.append('TODO.TXT: %r' % f)
    if got[7][23] != KO or not any('QWALKS' in l and 'ABCDEFGHIJKLMNOP' in l for l in got[7][2:6]): e.append('the list after: %r' % got[7])
    r, _ = W.run(dict(fs), ['LTPLAN -l', 'LTPSYNC -q', 'LTPSYNC'])
    if 'Synced' not in r['LTPSYNC'][0]: e.append('LTPSYNC: %r' % r)
    report('E: a new name - the file, its note and 30-letter title, TODO\'s lines; a tick in TODO not yet synced comes in first', e)


def main():
    v = '-v' in sys.argv
    ok = True
    def report(label, e):
        nonlocal ok
        print('%s: %s' % (label, 'OK' if not e else 'FAIL')); [print('    ' + x) for x in e[:12]]; ok &= not e
    _, syms = build.assemble('ltpsync')
    if syms['TASKS'] % 16 or syms['MARK'] + 100 > syms['TASKS'] or syms['VEND'] > 0x4800:
        print('LTPSYNC: its tasks are 16 bytes each and none may cross a page (TASKS $%04X), after MARK, before TBUF: FAIL' % syms['TASKS']); sys.exit(1)
    _, syms = build.assemble('ltplan')
    report('LTPLAN.PRG fits (code to $%04X; the file from $%04X: %d bytes; the tasks $6200)'
           % (syms['PEND'], syms['FBUF'], syms['FBTOP'] - syms['FBUF']), [] if syms['FBTOP'] - syms['FBUF'] >= 2848 else ['too little room for a file'])

    screens(report)
    if '--screens' in sys.argv:
        print('\nLTPLAN, the screens: %s' % ('ALL PASS' if ok else 'FAIL')); return ok
    kimg, _ = build.kernel()
    mem, _, _ = build.build(kimg)
    n = 16384
    cf, e2k, st = P1.installed(mem, n)
    def put(m):
        b = os.path.join(m, 'BIN')
        if not os.path.isdir(b): os.mkdir(b)
        open(os.path.join(b, 'LTPLAN.PRG'), 'wb').write(build.prg('ltplan'))
        for k, part in enumerate(build.ltplan_ovl()): open(os.path.join(b, 'LTPLAN%d.OVL' % k), 'wb').write(part)
        open(os.path.join(b, 'LTPSYNC.PRG'), 'wb').write(build.prg('ltpsync'))
        open(os.path.join(b, 'TODO.PRG'), 'wb').write(build.prg('todo'))
    img, _ = P2.mac(V.image(cf, n), put)
    P1.load_image(cf, img)
    plain = lambda x: re.sub(r'\x1b\[[0-9;?]*[A-Za-z]', '', x)

    t0 = time.time()
    steps = [('^Q quit', b'a'), ('New task: ', b'Order the RA8875\r'), ('Due date', b'2026-12-05\r' + b'a'),
             ('New task: ', b'Fit the board\r'), ('Due date', b'2026-12-20\r' + b'a'),
             ('New task: ', b'Write the BIOS\r'), ('Due date', b'2027-01-10\r' + b'a'),
             ('New task: ', b'Design review\r'), ('Due date', b'2027-01-15\r' + b'm' + b'p'),   # task 4: a milestone
             ('Comes after', b'2 3\r' + b'\x1b[A' + b'p'),                                  # after 2 and 3
             ('Comes after', b'2\r' + b's'),                                                 # task 3: after 2, a start
             ('Start date', b'2026-12-21\r' + b'w' + b'\x1b[A' + b'p'),                      # waiting; task 2
             ('Comes after', b'1\r' + b' ' + b'\x1b[A' + b'u' + b' ' + b' ' + b'p'),         # after 1, doing; task 1:
             ('Comes after', b'4\r'),                                                        # urgent, done; task 2
             ('Task numbers, 4 at most', b'\x08\x08\r' + b'a'),                              # after 4: a loop, asked again
             ('New task: ', b'Remove me\r'), ('Due date', b'\r' + b'd'), ('Remove this task', b'y' + b'h'),
             ('Title: ', b'\r'), ('Status: P', b'a'), ('Ends (Enter', b'2027-03-01\r'),
             ('Note: ', b'the one-board 5 MHz 1802\r'), ('1 of 4 done   the one-board', b'?'), ('Any key: back', b' '), ('1 of 4 done   the one-board', b'\x11')]
    cmds1 = ['LTPLAN -l', 'LTPLAN -l ELF21', 'LTPLAN -n ELF21 Elf21 board', 'LTPLAN -n elf21', 'LTPLAN -n BAD!', 'LTPLAN -n TOOLONGNAME']
    cmds2 = ['LTPLAN -l ELF21', 'LTPLAN -d ELF21 4', 'LTPLAN -d ELF21 4', 'LTPLAN -d ELF21 9', 'LTPLAN -d', 'LTPLAN -x']
    s, raw, res = boot(cf, cmds1, [(P, b'LTPLAN ELF21\r')] + steps + [(P, c.encode() + b'\r') for c in cmds2])
    t = plain(raw)
    if v: print(t[-5000:])
    def seg(cmd, i=0):
        m = [r for r in res if r[0] == cmd]
        return m[i] if len(m) > i else ('', '', None)
    print('(%.0f s on the Mac)' % (time.time() - t0))
    e = [] if s == 'stop' else ['the end: %s %r' % (s, t[-400:])]
    c, body, rc = seg('LTPLAN -l')
    if body != 'No projects yet: LTPLAN -n NAME makes one.\n' or rc != 0: e.append('-l, no /PLANS: %r %r' % (body, rc))
    c, body, rc = seg('LTPLAN -l ELF21')
    if not body.startswith('There is no project ELF21') or rc != 1: e.append('-l, none: %r %r' % (body, rc))
    c, body, rc = seg('LTPLAN -n ELF21 Elf21 board')
    if body != 'Made /PLANS/ELF21.PLN: LTPLAN ELF21 to add its tasks.\n' or rc != 0: e.append('-n: %r %r' % (body, rc))
    c, body, rc = seg('LTPLAN -n elf21')
    if not body.startswith('There is a project of that name already') or rc != 1: e.append('-n again: %r %r' % (body, rc))
    for cmd in ('LTPLAN -n BAD!', 'LTPLAN -n TOOLONGNAME'):
        c, body, rc = seg(cmd)
        if not body.startswith("A project's name") or rc != 1: e.append('%s: %r %r' % (cmd, body, rc))
    report('-l of no project, -n (makes /PLANS), -n again (any case), bad names ($? 1)', e)

    e = []
    scr = [p for p in re.split(r'(?m)^LTOS> ', raw) if p.startswith('LTPLAN ELF21\n')]
    scr = scr[0] if scr else ''
    if 'Task numbers, 4 at most, not itself, no loop: ' not in scr: e.append('the loop not refused: %r' % plain(scr)[-800:])
    if 'Saved /PLANS/ELF21.PLN: 1 of 4 done.' not in scr: e.append('the end: %r' % plain(scr)[-300:])
    if '\x1b[7m LTPLAN \x1b[0m  ELF21  Elf21 board - active' not in scr: e.append('the top line: %r' % scr[:300])
    c, body, rc = seg('LTPLAN -l ELF21', 1)
    want = ('ELF21  Elf21 board - active, ends 2027-03-01\n  the one-board 5 MHz 1802\n'
            '   2 [~] 2026-12-20    Fit the board <1\n'
            '   3 [?] 2027-01-10    Write the BIOS <2\n'
            '   4 [ ] 2027-01-15  * Design review <2,3\n'
            '   1 [x] 2026-12-05 !  Order the RA8875\n'
            '1 of 4 done.\n')
    if body != want: e.append('-l: %r' % body)
    c, body, rc = seg('LTPLAN -d ELF21 4')
    if body != 'Done: Design review\nSynced with TODO: 0 done from TODO, 1 ready in TODO.\n' or rc != 0:
        e.append('-d 4 (then a sync on the way out): %r %r' % (body, rc))
    c, body, rc = seg('LTPLAN -d ELF21 4', 1)
    if body != 'Done already: Design review\n' or rc != 0: e.append('-d 4 again: %r %r' % (body, rc))
    c, body, rc = seg('LTPLAN -d ELF21 9')
    if not body.startswith('There is no such task') or rc != 1: e.append('-d 9: %r %r' % (body, rc))
    for cmd in ('LTPLAN -d', 'LTPLAN -x'):
        c, body, rc = seg(cmd)
        if not body.startswith('Usage:') or rc != 1: e.append('%s: %r %r' % (cmd, body, rc))
    got = {}
    def rd(m):
        for x in ('ELF21.PLN',):
            p = os.path.join(m, 'PLANS', x)
            got[x] = open(p, 'rb').read() if os.path.exists(p) else None
    img, _ = P2.mac(V.image(cf, n), rd)
    want = L('PROJECT: Elf21 board', 'STATUS: active', 'ENDS: 2027-03-01', 'NOTE: the one-board 5 MHz 1802',
             '1 [x] 2026-12-05 =2026-12-02 ! Order the RA8875', '2 [~] 2026-12-20 <1 Fit the board',
             '3 [?] 2027-01-10 <2 >2026-12-21 Write the BIOS', '4 [x] 2027-01-15 <2,3 =2026-12-02 * Design review')
    if got['ELF21.PLN'] != want: e.append('ELF21.PLN: %r' % got['ELF21.PLN'])
    rc, _ = P2.fsck_free(V.image(cf, n))
    if rc: e.append('fsck_msdos: %d' % rc)
    report('the screen: A x5, M, P (a loop refused, asked again), S, W, U, Space to done, D, H, ^Q saves; -l; -d, -d '
           'again, -d of none, usage; ELF21.PLN byte for byte; fsck', e)

    e = []
    def put2(m):
        for nm, d in (('ODD.PLN', ODD), ('FULL.PLN', FULL), ('TOOBIG.PLN', TOOBIG)): open(os.path.join(m, 'PLANS', nm), 'wb').write(d)
    img, _ = P2.mac(V.image(cf, n), put2)
    P1.load_image(cf, img)
    ov = [(P, b'LTPLAN\r'), ('Enter open', b'?'), ('Any key: back', b' '), ('Enter open', b'\x1b[B\r'), ('^Q quit', b'\x1b'), ('Enter open', b'a'),
          ('New project', b'BAD!\r'), ('A name of 8', b'\x08' * 4 + b'SHED\r'), ('Its title', b'Garden shed\r'),
          ('^Q quit', b'a'), ('New task: ', b'Buy wood\r'), ('Due date', b'+3\r'), ('0 of 1 done', b'\x1b'),
          ('Enter open', b's'), ('Status: P', b'h'), ('Enter open', b'a'), ('New project', b'shed\r'),
          ('There is a project of that name', b'\r'), ('^Q quit', b'\x11')]
    s, raw, res = boot(cf, ['LTPLAN -l ODD', 'LTPLAN -d ODD 1', 'LTPLAN -l FULL', 'LTPLAN -l TOOBIG'], ov + [(P, b'LTPLAN -l\r')])
    if v: print(plain(raw)[-3000:])
    if s != 'stop': e.append('the end: %s' % s)
    c, body, rc = seg('LTPLAN -l ODD')
    want = ('ODD  Odd one - on hold\n'
            '   1 [ ]               Fix it\n'
            '   3 [~]             * = not a date <1,2\n'
            '   2 [x] 2026-01-01 !  done long ago <1\n'
            '1 of 3 done.\n')
    if body != want: e.append('ODD -l: %r' % body)
    c, body, rc = seg('LTPLAN -l FULL')
    if not body.startswith('FULL  Full - active\n') or body.count('[ ]') != 40 or '0 of 40 done.' not in body:
        e.append('FULL: %r' % body[-200:])
    c, body, rc = seg('LTPLAN -l TOOBIG')
    if body != 'That project has more than 40 tasks.\n' or rc != 1: e.append('TOOBIG: %r %r' % (body, rc))
    got = {}
    P2.mac(V.image(cf, n), rd)
    def rd2(m):
        got['ODD'] = open(os.path.join(m, 'PLANS', 'ODD.PLN'), 'rb').read()
        got['SHED'] = open(os.path.join(m, 'PLANS', 'SHED.PLN'), 'rb').read()
        got['FULL'] = open(os.path.join(m, 'PLANS', 'FULL.PLN'), 'rb').read()
    P2.mac(V.image(cf, n), rd2)
    want = L('PROJECT: Odd one', 'STATUS: on hold', '# my plan', 'OWNER: Craig', '[ ] no number',
             '1 [x] =2026-12-02 Fix it', '2 [x] 2026-01-01 <1 ! done long ago', '3 [~] <1,2 >2026-02-01 * = not a date',
             '2 [ ] duplicate two', '0 [ ] zero')
    if got['ODD'] != want: e.append('ODD.PLN after -d: %r' % got['ODD'])
    if got['SHED'] != L('PROJECT: Garden shed', 'STATUS: on hold', '1 [ ] 2026-12-05 Buy wood'): e.append('SHED.PLN: %r' % got['SHED'])
    if got['FULL'] != FULL: e.append('FULL.PLN changed (opened, Esc, nothing changed)')
    rc, _ = P2.fsck_free(V.image(cf, n))
    if rc: e.append('fsck_msdos: %d' % rc)
    def row(nm, tit, st, done, tot, nxt, late, end):
        f = 0 if not tot else min(10, done * 10 // tot)
        return ('  %-8s %-16s %-7s %s %2d/%-2d %-10s %s%s' % (nm, tit[:16], st, '#' * f + '.' * (10 - f), done, tot, nxt or '',
                ('  %2d' % late) if late else '    ', (' ' + end) if end else '')).rstrip() + '\n'
    c, body, rc = seg('LTPLAN -l')
    body = '\n'.join(l.rstrip() if l.startswith('  ') and '/' in l else l for l in body.split('\n'))
    want = ('  Name     Title            Status  Progress    Done Next due   Late Ends\n' +
            row('ELF21', 'Elf21 board', 'active', 2, 4, '2026-12-20', 0, '2027-03-01') +
            row('FULL', 'Full', 'active', 0, 40, '2027-01-01', 0, '') +
            row('TOOBIG', 'Too many', 'active', 0, 41, '', 0, '') +
            row('ODD', 'Odd one', 'on hold', 2, 3, '', 0, '') +
            row('SHED', 'Garden shed', 'on hold', 0, 1, '2026-12-05', 0, '') +
            '5 projects, 3 active.\n')
    if body != want: e.append('-l, the projects: %r' % body)
    scr = [p for p in re.split(r'(?m)^LTOS> ', raw) if p.startswith('LTPLAN\n')]
    scr = plain(scr[0]) if scr else ''
    for w in ('A name of 8 letters', 'There is a project of that name already', 'No tasks yet: A adds one.', '0 of 40 done'):
        if w not in scr: e.append('the overview: no %r' % w)
    report('a file made by hand: lines not understood kept, a duplicate number kept as a line, X done, a bad date as '
           'text; 40 tasks; 41 refused ($? 1); the overview: Enter opens FULL, Esc back; N (a bad name asked again) makes SHED, '
           'a task, Esc back; S on hold; N with a name there already; -l of all, in order; fsck', e)
    # ---- boot 3: LTPSYNC (TODO and the projects in step)
    e = []
    A = L('PROJECT: A', '1 [x] 2026-12-01 Done one', '2 [ ] 2026-12-10 <1 ! Ready urgent', '3 [ ] 2026-12-20 <2 Blocked',
          '4 [ ] No date ready')
    B = L('PROJECT: B', 'STATUS: on hold', '1 [ ] 2026-12-05 On hold task')
    C = L('PROJECT: C', '1 [~] 2026-12-03 Doing it', '2 [ ] 2026-11-25 Late one')
    T0 = L('[ ] 2026-12-04 Own task', '[x] 2026-12-10 ! A/2: Ready urgent', '[ ] A/3: Blocked', '[ ] 2026-12-05 B/1: On hold task',
           '[ ] C/9: Gone task', '[x] Own done task')
    def put3(m):
        d = os.path.join(m, 'PLANS')
        for f in os.listdir(d):
            if os.path.exists(os.path.join(d, f)): os.remove(os.path.join(d, f))
        for nm, b in (('A.PLN', A), ('B.PLN', B), ('C.PLN', C)): open(os.path.join(d, nm), 'wb').write(b)
        open(os.path.join(m, 'TODO.TXT'), 'wb').write(T0)
    img, _ = P2.mac(V.image(cf, n), put3)
    P1.load_image(cf, img)
    s, raw, res = boot(cf, ['LTPSYNC', 'LTPSYNC', 'LTPLAN -s', 'LTPLAN -d C 2', 'LTPSYNC -x', 'TODO -l', 'TODO -d 3', 'LTPSYNC',
                            'LTPLAN -l A'])
    if v: print(plain(raw)[-2000:])
    if s != 'stop': e.append('the end: %s' % s)
    c, body, rc = seg('LTPSYNC')
    if body != 'Synced with TODO: 1 done from TODO, 4 ready in TODO.\n' or rc != 0: e.append('LTPSYNC: %r %r' % (body, rc))
    c, body, rc = seg('LTPSYNC', 1)
    if body != 'Synced with TODO: 0 done from TODO, 4 ready in TODO.\n': e.append('LTPSYNC again: %r' % body)
    c, body, rc = seg('LTPLAN -s')
    if 'Synced with TODO: 0 done from TODO, 4 ready in TODO.' not in body: e.append('LTPLAN -s: %r' % body)
    c, body, rc = seg('LTPLAN -d C 2')
    if body != 'Done: Late one\nSynced with TODO: 0 done from TODO, 3 ready in TODO.\n': e.append('-d then a sync: %r' % body)
    c, body, rc = seg('LTPSYNC -x')
    if not body.startswith('Usage:') or rc != 1: e.append('usage: %r %r' % (body, rc))
    c, body, rc = seg('TODO -l')
    if body != ('  1 [ ] 2026-12-03   C/1: Doing it\n  2 [ ] 2026-12-04   Own task\n  3 [ ] 2026-12-20   A/3: Blocked\n'
                '  4 [ ]              A/4: No date ready\n  5 [x] 2026-12-10 ! A/2: Ready urgent\n  6 [x]              Own done task\n'
                '4 to do, 2 done.\n'): e.append('TODO -l: %r' % body)
    c, body, rc = seg('LTPSYNC', 2)
    if body != 'Synced with TODO: 1 done from TODO, 2 ready in TODO.\n': e.append('after TODO -d 3: %r' % body)
    c, body, rc = seg('LTPLAN -l A')
    if '   3 [x] 2026-12-20    Blocked <2' not in body or '3 of 4 done.' not in body: e.append('LTPLAN -l A: %r' % body)
    got = {}
    def rd3(m):
        for nm in ('A.PLN', 'B.PLN', 'C.PLN'): got[nm] = open(os.path.join(m, 'PLANS', nm), 'rb').read()
        got['TODO'] = open(os.path.join(m, 'TODO.TXT'), 'rb').read()
    P2.mac(V.image(cf, n), rd3)
    wantA = L('PROJECT: A', '1 [x] 2026-12-01 Done one', '2 [x] 2026-12-10 <1 ! =2026-12-02 Ready urgent',
              '3 [x] 2026-12-20 <2 =2026-12-02 Blocked', '4 [ ] No date ready')
    if got['A.PLN'] != wantA: e.append('A.PLN: %r' % got['A.PLN'])
    if got['B.PLN'] != B: e.append('B.PLN changed: %r' % got['B.PLN'])
    wantC = L('PROJECT: C', 'STATUS: active', '1 [~] 2026-12-03 Doing it', '2 [x] 2026-11-25 =2026-12-02 Late one')
    if got['C.PLN'] != wantC: e.append('C.PLN: %r' % got['C.PLN'])
    wantT = L('[ ] 2026-12-04 Own task', '[x] 2026-12-10 ! A/2: Ready urgent', '[x] 2026-12-20 A/3: Blocked',
              '[x] Own done task', '[ ] 2026-12-03 C/1: Doing it', '[ ] A/4: No date ready')
    if got['TODO'] != wantT: e.append('TODO.TXT: %r' % got['TODO'])
    rc, _ = P2.fsck_free(V.image(cf, n))
    if rc: e.append('fsck_msdos: %d' % rc)
    report('LTPSYNC: a tick in TODO marks A/2 done (=today) and so A/3 is ready; a line for a project on hold and one '
           'for a task not there taken out; ready tasks in, soonest first; your own lines kept; again: nothing changed; '
           'LTPLAN -s; LTPLAN -d then a sync on the way out; usage; TODO reads it, TODO -d ticks A/3 and the next sync marks '
           'it done; the files byte for byte; fsck', e)
    e = []                                              # boot 4: more ready than TODO has room for
    import datetime
    dd = lambda k: (datetime.date(2027, 1, 1) + datetime.timedelta(days=(k * 7) % 40)).isoformat()
    X = L('PROJECT: X', *['%d [ ] %s task %d' % (k, dd(k), k) for k in range(1, 41)])
    T1 = L(*['[ ] own %d' % k for k in range(1, 21)])
    def put4(m):
        d = os.path.join(m, 'PLANS')
        for f in os.listdir(d):
            if os.path.exists(os.path.join(d, f)): os.remove(os.path.join(d, f))
        open(os.path.join(d, 'X.PLN'), 'wb').write(X)
        open(os.path.join(m, 'TODO.TXT'), 'wb').write(T1)
    img, _ = P2.mac(V.image(cf, n), put4)
    P1.load_image(cf, img)
    s, raw, res = boot(cf, ['LTPSYNC'])
    c, body, rc = seg('LTPSYNC')
    if body != 'Synced with TODO: 0 done from TODO, 30 ready in TODO (10 more did not fit: TODO holds 50).\n':
        e.append('LTPSYNC: %r' % body)
    got = {}
    P2.mac(V.image(cf, n), lambda m: got.update(T=open(os.path.join(m, 'TODO.TXT'), 'rb').read()))
    lines = got['T'].decode().split('\r\n')[:-1]
    want_ks = sorted(range(1, 41), key=lambda k: (dd(k), k))[:30]
    have = sorted(int(re.search(r'X/(\d+):', l).group(1)) for l in lines if 'X/' in l)
    if len(lines) != 50 or lines[:20] != ['[ ] own %d' % k for k in range(1, 21)] or have != sorted(want_ks):
        e.append('TODO.TXT: %d lines, X tasks %r, want %r' % (len(lines), have, sorted(want_ks)))
    report('more ready tasks (40) than room (30 after 20 of your own): the 30 soonest go in, 10 said to be left out', e)
    # ---- boot 5: the example projects (LTOS/plans), the timeline
    e = []
    EX = ['ELF2K', 'GARDEN', 'SHELVES', 'TRIP', 'XMAS']
    exf = {x: open(os.path.join(HERE, 'plans', x + '.PLN'), 'rb').read() for x in EX}
    def put5(m):
        d = os.path.join(m, 'PLANS')
        for f in os.listdir(d):
            if os.path.exists(os.path.join(d, f)): os.remove(os.path.join(d, f))
        for x in EX: open(os.path.join(d, x + '.PLN'), 'wb').write(exf[x])
        if os.path.exists(os.path.join(m, 'TODO.TXT')): os.remove(os.path.join(m, 'TODO.TXT'))
    img, _ = P2.mac(V.image(cf, n), put5)
    P1.load_image(cf, img)
    tl = [(P, b'LTPLAN XMAS\r'), ('^Q quit', b'l'), ('Esc back', b'\x1b[C' + b'd'), ('Esc back', b'\x1b'), ('^Q quit', b'\x11')]
    s, raw, res = boot(cf, ['LTPLAN -l', 'LTPLAN -c XMAS', 'LTPLAN -c ELF2K', 'LTPLAN -c GARDEN', 'LTPLAN -c SHELVES'], tl + [(P, b'LTPSYNC\r')])
    if s != 'stop': e.append('the end: %s' % s)
    import datetime
    D = lambda t: datetime.date(2000 + t[0], t[1], t[2])
    TODAY = datetime.date(2026, 12, 2)
    def parse(b):
        pj = {'st': 'active', 'end': None, 'title': '', 'tasks': []}
        for l in b.decode().split('\r\n'):
            if l.startswith('PROJECT: '): pj['title'] = l[9:]
            elif l.startswith('STATUS: '): pj['st'] = l[8:]
            elif l.startswith('ENDS: '): pj['end'] = datetime.date.fromisoformat(l[6:])
            elif l[:1].isdigit():
                w = l.split(' '); t = {'num': int(w[0]), 'st': {' ': 0, '~': 1, '?': 2}.get(l[l.index('[') + 1], 3),
                                       'due': None, 'beg': None, 'deps': [], 'urg': False, 'mile': False}
                rest = l[l.index(']') + 2:].split(' ')
                while rest:
                    x = rest[0]
                    if re.fullmatch(r'\d{4}-\d\d-\d\d', x): t['due'] = datetime.date.fromisoformat(x)
                    elif x.startswith('<'): t['deps'] = [int(k) for k in x[1:].split(',')]
                    elif x.startswith('>'): t['beg'] = datetime.date.fromisoformat(x[1:])
                    elif x.startswith('='): pass
                    elif x == '!': t['urg'] = True
                    elif x == '*': t['mile'] = True
                    else: break
                    rest.pop(0)
                t['text'] = ' '.join(rest); pj['tasks'].append(t)
        return pj
    def chart(pj):
        ts = pj['tasks']
        order = sorted(ts, key=lambda t: (t['st'] == 3, not t['urg'], t['due'] is None, t['due'] or datetime.date(2000, 1, 1), t['num']))
        dates = [TODAY] + [t['due'] for t in ts if t['due']] + [t['beg'] for t in ts if t['beg']]
        lo = min(dates); orig = lo - datetime.timedelta(days=lo.weekday())
        td = [t['due'] for t in ts if t['due']] + [t['beg'] for t in ts if t['beg']]
        step = 1 if td and (max(td) - orig).days < 56 else 7
        col = lambda d: -1 if d < orig else min(56, (d - orig).days // step)
        buf = [' '] * 56
        for y in range(orig.year, orig.year + 3):
            for mo in range(1, 13):
                c = col(datetime.date(y, mo, 1))
                if 0 <= c <= 53: buf[c:c + 3] = list('JanFebMarAprMayJunJulAugSepOctNovDec'[(mo - 1) * 3:mo * 3])
        tc = col(TODAY); ec = col(pj['end']) if pj['end'] else -9
        scale = ''.join('|' if c == tc else '>' if c == ec else '.' for c in range(56))
        st = {'active': 'active', 'planned': 'planned', 'on hold': 'on hold', 'done': 'done'}[pj['st']]
        out = ['%s  %s - %s%s' % (pj['name'], pj['title'], st, (', ends ' + pj['end'].isoformat()) if pj['end'] else ''),
               ' ' * 24 + ''.join(buf), '   | today   > the end  ' + scale]
        byn = {t['num']: t for t in ts}
        for t in order:
            lab = '%2d %-20s ' % (t['num'], t['text'][:20])
            if not t['due']: out.append(lab + '(no date)'); continue
            due = t['due']
            if t['beg']: beg = t['beg']
            else:
                ds = [byn[d]['due'] for d in t['deps'] if d in byn and byn[d]['due']]
                beg = max(ds) if ds else (TODAY if t['st'] != 3 and due > TODAY else due)
            beg = min(beg, due)
            cs, ce = col(beg), col(due)
            if cs >= 56 or ce < 0: cs, ce, kind = 1, 0, None
            else:
                cs = max(cs, 0); past = ce >= 56; ce = min(ce, 55)
                if t['mile']: kind = None if past else '*'
                elif t['st'] == 3: kind = '='
                elif due < TODAY: kind = '!'
                else: kind = '#'
                if kind is None: cs, ce = 1, 0
            row = ''
            for c in range(56):
                if cs <= c <= ce and (kind != '*' or c == ce): row += kind
                else: row += '|' if c == tc else ' '
            out.append(lab + row)
        return '\n'.join(out) + '\n'
    for x in ('XMAS', 'ELF2K', 'GARDEN', 'SHELVES'):
        pj = parse(exf[x]); pj['name'] = x
        c, body, rc = seg('LTPLAN -c ' + x)
        want = chart(pj)
        if body != want:
            bl, wl = body.split('\n'), want.split('\n')
            k = next((i for i in range(min(len(bl), len(wl))) if bl[i] != wl[i]), min(len(bl), len(wl)))
            e.append('-c %s line %d:\n      got  %r\n      want %r' % (x, k + 1, bl[k] if k < len(bl) else None, wl[k] if k < len(wl) else None))
    c, body, rc = seg('LTPLAN -l')
    if not body.startswith('  Name') or '5 projects, 3 active.' not in body: e.append('-l: %r' % body)
    scr = [p for p in re.split(r'(?m)^LTOS> ', raw) if p.startswith('LTPLAN XMAS\n')]
    scr = plain(scr[0]) if scr else ''
    if ' - timeline' not in scr or 'Saved' in scr: e.append('the timeline on the screen: %r' % scr[-400:])
    c, body, rc = seg('LTPSYNC')
    if not body.startswith('Synced with TODO: 0 done from TODO, '): e.append('LTPSYNC: %r' % body)
    report('the example projects: -l, -c (the timeline as text, against a model) for XMAS ELF2K GARDEN SHELVES; L on the '
           'screen, Right, D (days), Esc back, Esc (nothing saved); LTPSYNC', e)
    # ---- boot 6: reports, archive, templates (on boot 5's card: the examples, + LATE)
    e = []
    LATE = L('PROJECT: Late one', '1 [ ] 2026-11-20 Pay the bill', '2 [ ] 2026-12-15 <1 File it')
    P2.mac(V.image(cf, n), lambda m: open(os.path.join(m, 'PLANS', 'LATE.PLN'), 'wb').write(LATE))
    img = V.image(cf, n)
    def put6(m): open(os.path.join(m, 'PLANS', 'LATE.PLN'), 'wb').write(LATE)
    img, _ = P2.mac(V.image(cf, n), put6)
    P1.load_image(cf, img)
    ov6 = [(P, b'LTPLAN\r'), ('^Q quit', b'r'), ('A key: back', b' '), ('^Q quit', b'\x1b[B' * 2 + b'c'),
           ('Archive it', b'y'), ('^Q quit', b'\x11')]
    s, raw, res = boot(cf, ['LTPLAN -r XMAS', 'LTPLAN -r LATE', 'LTPLAN -a SHELVES', 'LTPLAN -a SHELVES',
                            'LTPLAN -t GARDEN GARDEN27 2027-09-01', 'LTPLAN -t SHELVES SHELF2', 'LTPLAN -t XMAS',
                            'LTPLAN -t NOPE X'], ov6 + [(P, b'LTPLAN -l\r')])
    if v: print(plain(raw)[-2500:])
    if s != 'stop': e.append('the end: %s' % s)
    c, body, rc = seg('LTPLAN -r XMAS')
    want = ('XMAS  Christmas 2026 - active, ends 2026-12-25\ncards, presents and the dinner\nToday 2026-12-02\n\n'
            'Tasks: 1 of 8 done.\n\nReady now:\n   3 Order the turkey  (due 2026-12-12)\n'
            '   2 Buy and post the cards  (due 2026-12-08)\n   4 Buy the presents  (due 2026-12-18)\n'
            '   6 Carol service rota  (due 2026-12-20)\n\nWaiting on other tasks:\n'
            '   5 Wrap the presents  (due 2026-12-21) after 4\n   7 Collect the turkey  (due 2026-12-24) after 3\n'
            '   8 Christmas Day  (due 2026-12-25) after 5,7\n\nDone:\n   1 Write the card list  (done 2026-11-27)\n')
    if body != want: e.append('-r XMAS: %r' % body)
    c, body, rc = seg('LTPLAN -r LATE')
    want = ('LATE  Late one - active\nToday 2026-12-02\n\nTasks: 0 of 2 done, 1 late.\n\nLate:\n'
            '   1 Pay the bill  (due 2026-11-20, 12 days late)\n\nWaiting on other tasks:\n   2 File it  (due 2026-12-15) after 1\n')
    if body != want: e.append('-r LATE: %r' % body)
    c, body, rc = seg('LTPLAN -a SHELVES')
    if not body.startswith('Archived: /PLANS/DONE/SHELVES.PLN\n') or rc != 0: e.append('-a: %r %r' % (body, rc))
    c, body, rc = seg('LTPLAN -a SHELVES', 1)
    if not body.startswith('There is no project SHELVES') or rc != 1: e.append('-a again: %r %r' % (body, rc))
    c, body, rc = seg('LTPLAN -t GARDEN GARDEN27 2027-09-01')
    if body != 'Made /PLANS/GARDEN27.PLN: LTPLAN GARDEN27 to add its tasks.\n': e.append('-t GARDEN: %r' % body)
    c, body, rc = seg('LTPLAN -t SHELVES SHELF2')
    if body != 'Made /PLANS/SHELF2.PLN: LTPLAN SHELF2 to add its tasks.\n': e.append('-t SHELVES (from DONE): %r' % body)
    c, body, rc = seg('LTPLAN -t XMAS')
    if not body.startswith('Usage:') or rc != 1: e.append('-t XMAS: %r %r' % (body, rc))
    c, body, rc = seg('LTPLAN -t NOPE X')
    if not body.startswith('There is no project NOPE') or rc != 1: e.append('-t NOPE: %r %r' % (body, rc))
    scr = [p for p in re.split(r'(?m)^LTOS> ', raw) if p.startswith('LTPLAN\n')]
    scr = plain(scr[0]) if scr else ''
    if 'Ready now:' not in scr or 'A key: back to the projects.' not in scr: e.append('R on the overview: %r' % scr[-500:])
    got = {}
    def rd6(m):
        d = os.path.join(m, 'PLANS')
        got['ls'] = sorted(f for f in os.listdir(d) if not f.startswith('.'))
        got['done'] = sorted(f for f in os.listdir(os.path.join(d, 'DONE')) if not f.startswith('.'))
        for f in ('GARDEN27.PLN', 'SHELF2.PLN'): got[f] = open(os.path.join(d, f), 'rb').read()
        got['SH'] = open(os.path.join(d, 'DONE', 'SHELVES.PLN'), 'rb').read()
    P2.mac(V.image(cf, n), rd6)
    import datetime
    sh = lambda d: (datetime.date.fromisoformat(d) + datetime.timedelta(days=213)).isoformat()
    wantG = L('PROJECT: Vegetable garden', 'STATUS: active', 'ENDS: ' + sh('2027-06-30'),
              '1 [ ] %s Plan the beds' % sh('2027-01-31'), '2 [ ] %s <1 Order the seeds' % sh('2027-02-28'),
              '3 [ ] %s <1 >%s Dig and compost the beds' % (sh('2027-03-20'), sh('2027-03-01')),
              '4 [ ] %s <2,3 Sow the early crops' % sh('2027-04-15'), '5 [ ] %s <4 Plant out the tomatoes' % sh('2027-05-20'),
              '6 [ ] %s <5 * First harvest' % sh('2027-06-30'))
    if got['GARDEN27.PLN'] != wantG: e.append('GARDEN27.PLN: %r' % got['GARDEN27.PLN'])
    wantS = L('PROJECT: Kitchen shelves', 'STATUS: active', 'NOTE: waiting for a dry weekend', '1 [ ] Measure the wall',
              '2 [ ] <1 Buy the wood and the brackets', '3 [ ] <2 Cut and sand the boards', '4 [ ] <3 Fix them to the wall')
    if got['SHELF2.PLN'] != wantS: e.append('SHELF2.PLN: %r' % got['SHELF2.PLN'])
    if not got['SH'].startswith(b'PROJECT: Kitchen shelves\r\nSTATUS: done\r\n'): e.append('DONE/SHELVES.PLN: %r' % got['SH'][:80])
    if got['ls'] != ['DONE', 'ELF2K.PLN', 'GARDEN.PLN', 'GARDEN27.PLN', 'LATE.PLN', 'SHELF2.PLN', 'XMAS.PLN'] or \
       got['done'] != ['SHELVES.PLN', 'TRIP.PLN']:
        e.append('/PLANS %r, /PLANS/DONE %r' % (got['ls'], got['done']))
    rc, _ = P2.fsck_free(V.image(cf, n))
    if rc: e.append('fsck_msdos: %d' % rc)
    report('reports (-r XMAS, a late one: days late; R on the overview), archive (-a: moved to /PLANS/DONE, status done; '
           'again: none; A on the overview: TRIP), templates (-t GARDEN with a date: every date 213 days on; -t from '
           '/PLANS/DONE; usage; no such); fsck', e)
    print('\nLTPLAN: %s' % ('ALL PASS' if ok else 'FAIL'))
    return ok


if __name__ == '__main__':
    sys.exit(0 if main() else 1)
