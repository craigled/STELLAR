# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""TODO.PRG on the simulated Elf2K, its clock at Monday 2026-11-30. One boot: tasks added from the command line
(-u, -t with YYYY-MM-DD, T, +n, MM-DD this year and next), -l (numbered, "(today)" "(overdue)", the counts),
-d, -r, bad dates, no such task, usage, -b SHOP (.TXT added); the whole screen (Down, Space, A with no date,
U, T +1, E with Backspace, D + Y, T emptied, Esc saves); -c; a file made by hand with odd lines; a full list
and one too long. The Mac then reads every list back, byte for byte, and fsck.

    python3 LTOS/verify_todo.py [-v]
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
FULL = L(*['[ ] task %02d' % k for k in range(50)])
TOOMANY = L(*['[ ] task %02d' % k for k in range(51)])


def main():
    v = '-v' in sys.argv
    ok = True
    def report(label, e):
        nonlocal ok
        print('%s: %s' % (label, 'OK' if not e else 'FAIL')); [print('    ' + x) for x in e[:12]]; ok &= not e
    _, syms = build.assemble('todo')
    report('TODO.PRG fits (code and variables to $%04X, the tasks from $%04X)' % (syms['VEND'], syms['RECS']),
           [] if syms['VEND'] <= syms['RECS'] else ['the variables end at $%04X' % syms['VEND']])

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
             'TODO -t 01-05 Return library books', 'TODO -l', 'TODO -d 2', 'TODO -l > L.TXT', 'TODO -d 7',
             'TODO -t 2026-02-29 Leap', 'TODO -t today2 x', 'TODO -r 99', 'TODO -x', 'TODO -u', 'TODO -b SHOP Milk',
             'TODO -b /SHOP.TXT -l']
    later = [(P, c.encode() + b'\r') for c in cmds1]
    keys = (b'\x1b[B' + b' ' + b'a' + b'Fix the Q LED\r' + b'\r' + b'u' + b't' + b'+1\r' + b'e' + b'\x08\x7f\x08' +
            b'LEDs\r' + b'\x1b[B' + b'd' + b'y' + b't' + b'\x08' * 10 + b'\r' + b'\x1b')
    later += [(P, b'TODO\r'), ('Esc quit', keys)]
    cmds2 = ['TODO -c', 'TODO -c', 'TODO -r 1', 'TODO -b ODD -l', 'TODO -b ODD -c', 'TODO -b FULL x', 'TODO -b TOOMANY -l']
    later += [(P, c.encode() + b'\r') for c in cmds2]
    later += [(P, b'TODO -b EMPTY\r'), ('Esc quit', b'a'), ('New task: ', b'\x1b'), ('\x1b[?25l', b'\x1b')]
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
    report('add: -u, -t YYYY-MM-DD / YYYY/MM/DD, T, +3, MM-DD (12-25 this year, 01-05 next); -l in order, numbered, '
           '(today) (overdue), the counts', e)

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
    if 'Saved /TODO.TXT: 5 to do, 2 done.' not in scr: e.append('the end: %r' % plain(scr)[-300:])
    c, body, rc = seg('TODO -c')
    if body != 'Cleared 2 done tasks.\n' or rc != 0: e.append('-c: %r %r' % (body, rc))
    c, body, rc = seg('TODO -c', 1)
    if body != 'No done tasks to clear.\n' or rc != 0: e.append('-c again: %r %r' % (body, rc))
    c, body, rc = seg('TODO -r 1')
    if body != 'Removed: Ring the bank\n' or rc != 0: e.append('-r 1: %r %r' % (body, rc))
    report('the screen: the top line (counts, Monday 2026-11-30), today bold, Esc saves; -c twice, -r 1', e)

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
    nc = ['TODO -b NC -t t x', 'TODO -b NC -t +1 x', 'TODO -b NC -t 12-01 x', 'TODO -b NC -t 2020-01-01 Old', 'TODO -b NC -l']
    b = V.Elf2K(cf, keys=b'', later=[(P, c.encode() + b'\r') for c in nc] + [(P, b'MON\r')])
    b.rtc = lambda r: 0xFF                              # no clock card: the bus reads $FF
    s = b.boot_rom(10_000_000_000)
    raw = b.text().replace('\r', '')
    pp = dict((p.split('\n', 1)[0], p.split('\n', 1)[1]) for p in re.split(r'(?m)^LTOS> ', raw)[1:] if '\n' in p)
    if s != 'stop': e.append('the end: %s' % s)
    for c in nc[:3]:
        if not pp.get(c, '').startswith('Not a date'): e.append('%s: %r' % (c, pp.get(c)))
    if pp.get('TODO -b NC -l') != '  1 [ ] 2020-01-01   Old\n1 to do, 0 done.\n': e.append('-l: %r' % pp.get('TODO -b NC -l'))
    report('no clock: T, +n and MM-DD are not dates, YYYY-MM-DD is; nothing overdue', e)
    print('\nTODO: %s' % ('ALL PASS' if ok else 'FAIL'))
    return ok


if __name__ == '__main__':
    sys.exit(0 if main() else 1)
