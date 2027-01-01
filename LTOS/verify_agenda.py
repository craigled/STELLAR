# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""AGENDA.PRG on the simulated Elf2K, its clock at Tuesday 2027-01-05: -l over 120 days of a made-up file of 60 events against a
Python model; -t (each kind of day), -c, the usage, > NAME left alone by a mistake; the screen after every key - the week, A E D
with good and bad answers, Esc, G, T, Left Right, a week of 90 rows scrolled; too big, too many, full, protected, no clock;
the file byte for byte.

    python3 LTOS/verify_agenda.py
"""
import datetime as D, os, random, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import webcard as W

TOD = D.date(2027, 1, 5)
L = W.lines
UP, DN, RT, LF, ESC = '\x1b[A', '\x1b[B', '\x1b[C', '\x1b[D', '\x1b'
ENV = dict(WEBSTEPS_CLOCK='10:00:00', WEBSTEPS_DATE='2027-01-05')
WD = 'Sunday Monday Tuesday Wednesday Thursday Friday Saturday'.split()


class Model:
    """The same rules in Python: (kind, when, time or None, text) in the file's order"""
    def __init__(s, ev): s.ev = ev
    def line(s, e):
        k, w, t, x = e
        return {0: lambda: str(w), 1: lambda: 'weekly ' + WD[w][:3], 2: lambda: 'monthly %d' % w, 3: lambda: 'yearly %02d-%02d' % w}[k]() + ' ' + (t + ' ' if t else '') + x
    def on(s, d):
        def f(k, w):
            if k == 0: return d == w
            if k == 1: return d.isoweekday() % 7 == w
            if k == 2: return d.day == w
            return (d.month, d.day) == w or w == (2, 29) and (d.month, d.day) == (3, 1) and d.year % 4 != 0
        return sorted([e for e in s.ev if f(e[0], e[1])], key=lambda e: e[2] or '')
    def rows(s, a, n, empty=False):
        out = []
        for i in range(n):
            d = a + D.timedelta(i); es = s.on(d); day = d.strftime('%a ') + '%2d' % d.day + d.strftime(' %b')
            for j, (k, w, t, x) in enumerate(es):
                out.append(('%-12s%-7s%-51s%s' % ('' if j else day, t or '', x[:49], ['', 'weekly', 'monthly', 'yearly'][k])).rstrip())
            if not es and empty: out.append('%-12s-' % day)
        return out


def made(n, r):
    ev = []
    for i in range(n):
        k = r.choice([0, 0, 0, 1, 2, 3]); t = r.choice([None, '%02d:%02d' % (r.randrange(24), r.randrange(60))])
        w = [TOD + D.timedelta(r.randrange(-10, 120)), r.randrange(7), r.randrange(1, 32), r.choice([(2, 29), (3, 17), (1, 31), (12, 25), (4, 30)])][k]
        ev.append((k, w, t, 'Event %d %s' % (i, 'and more words ' * r.randrange(5))))
    return [(k, w, t, x.strip()[:60]) for k, w, t, x in ev]


def main():
    r = W.Report('verify_agenda')
    def typed(files, cmds, env=ENV):
        t, c = W.steps(files, [('LTOS> ', x + '\r') for x in cmds] + [('LTOS> ', '')], env=env)
        return [x.split('\n', 1)[1] for x in t.replace('\r', '').split('LTOS> ')[1:-1]], c
    def screen(files, keys, wait='@6', env=ENV):
        """AGENDA, then each group of keys -> the screen after each, the first before any; the card"""
        t, c = W.steps(files, [('LTOS> ', 'AGENDA\r')] + [(wait, k) for k in keys] + [(wait, '')], env=env); p = W.steps.got['pos']; out = []
        for q in p[1:len(keys) + 2]: out.append(W.Screen(t[p[0]:q].replace('\r\r\n', '\r\n').replace('AGENDA\r\n', '', 1)))
        return out, c
    def body(s): return [x[2:] for x in s.text()[2:20]]
    def cur(s): return [y for y, x in enumerate(s.text()[2:20]) if x[:1] == '>']

    # ---- the prompt
    m = Model(made(60, random.Random(5))); notes = ['# a note', '', 'weekly sometimes', '2027-02-30 No such day']
    text = [m.line(e) for e in m.ev]; text[7:7] = notes
    out, c = typed({'/AGENDA.TXT': L(*text), '/KEEP.TXT': b'kept\r\n'},
                   ['AGENDA -l', 'AGENDA -l T +120 > /L.TXT', 'AGENDA -l 2028-02-27 2028-03-02', 'AGENDA -l Fri', 'AGENDA -l 2030-01-02', 'AGENDA -l +2 T',
                    'AGENDA -l fish > /KEEP.TXT', 'AGENDA -c', 'AGENDA -c'])
    g = [o.rstrip('\n').split('\n') for o in out]
    r('-l: seven days', g[0] == m.rows(TOD, 7), g[0])
    got = c.read('/L.TXT').decode().replace('\r', '').rstrip('\n').split('\n'); want = m.rows(TOD, 121)
    r('-l T +120 > L.TXT: %d rows as the model has them' % len(want), got == want, [x for x in zip(got, want) if x[0] != x[1]][:2])
    r('-l over 29 February', g[2] == m.rows(D.date(2028, 2, 27), 5), g[2])
    r('-l Fri: one day', g[3] == (m.rows(D.date(2027, 1, 8), 1) or ['No events then.']), g[3])
    r('-l: the days the wrong way round: none', g[5] == ['No events then.'], g[5])
    r('-l fish > KEEP.TXT: said, KEEP.TXT as it was', 'a day is 2027-01-05' in out[6] and c.read('/KEEP.TXT') == b'kept\r\n', out[6])
    old = [e for e in m.ev if e[0] == 0 and e[1] < TOD]; keep = [m.line(e) for e in m.ev]; keep[7:7] = notes
    for e in old: keep.remove(m.line(e))
    r('-c: %d out, every other line kept; again: 0' % len(old), g[7:] == [['%d taken out.' % len(old)], ['0 taken out.']] and c.read('/AGENDA.TXT') == L(*keep), (g[7:], c.read('/AGENDA.TXT')))
    adds = [('01-07 8:05 Early walk', '2027-01-07 08:05 Early walk'), ('weekly monday Bins', 'weekly Mon Bins'), ('MONTHLY 5 Rent  ', 'monthly 5 Rent'),
            ('yearly 3-17 0:00 St Patrick', 'yearly 03-17 00:00 St Patrick'), ('t 23:59 Late', '2027-01-05 23:59 Late'), ('+2 Soon', '2027-01-07 Soon'),
            ('sat 9:5 Odd', '2027-01-09 9:5 Odd'), ('01-04 Next year', '2028-01-04 Next year')]
    out, c = typed({'/AGENDA.TXT': b'no line end'}, ['AGENDA -t ' + a for a, _ in adds] + ['AGENDA -t 01-09', 'AGENDA -t fish', 'AGENDA -t 2027-02-29 x', 'AGENDA -x', 'AGENDA fish'])
    r('-t: eight kinds of day added', [o.strip() for o in out[:8]] == ['Added: ' + b for _, b in adds] and c.read('/AGENDA.TXT') == L('no line end', *[b for _, b in adds]), (out, c.read('/AGENDA.TXT')))
    r('-t with no text or no such day; the usage', all('AGENDA -t day [time] what:' in o for o in out[8:11]) and all('Usage:' in o for o in out[11:]), out[8:])

    # ---- the screen
    ev = [(0, TOD, '15:00', 'Dentist'), (1, 2, '11:00', 'Prayer meeting'), (0, D.date(2027, 1, 6), '09:30', 'Bins out early'), (3, (1, 5), None, 'Wedding anniversary'), (1, 0, '11:00', 'Church')]
    m = Model(ev); F = {'/AGENDA.TXT': L('# my events', *[m.line(e) for e in ev])}
    s, c = screen(F, [DN * 4, 'a', '\r18:30\rTea with Ann\r', 'e', ESC, 'e', '\x1b[B\x1b[B now \r', 'd', 'n', 'd', 'y', UP * 9, RT, LF * 2, 't', 'g', '03-17\r', 'gfish\r', '?', 'x', '\x11'])
    new = (0, D.date(2027, 1, 7), '18:30', 'Tea with Ann'); m1 = Model(ev + [new]); m2 = Model(ev + [new[:3] + ('Tea with Ann now',)])
    w = m.rows(TOD, 7, True); pad = lambda x: x + [''] * (18 - len(x))
    r('the week, the cursor on its first row', body(s[0]) == pad(w) and cur(s[0]) == [0] and s[0].text()[0].split('  ')[1].strip() == 'Tue', s[0].text())
    r('Down four times', cur(s[1]) == [4] and body(s[1]) == pad(w), cur(s[1]))
    r('A: the form, for the day under the cursor, the cursor seen', 'A new event' in s[2].text()[2] and '(empty: 2027-01-07)' in s[2].text()[10] and not s[2].hid, s[2].text())
    r('... saved, the cursor on it', body(s[3]) == pad(m1.rows(TOD, 7, True)) and cur(s[3]) == [4], s[3].text())
    r('E: what it is now in the form; Esc changes nothing', [x[11:40].strip(' ]') for x in s[4].text()[5:8]] == ['2027-01-07', '18:30', 'Tea with Ann'] and s[5].text() == s[3].text(), s[4].text())
    r('E: the text changed (no space kept at its end)', body(s[7]) == pad(m2.rows(TOD, 7, True)) and cur(s[7]) == [4], s[7].text())
    r('D: asked; N leaves it; Y removes it', s[8].text()[21] == 'Remove it? (Y/N)' and s[9].text() == s[7].text() and body(s[11]) == pad(w) and cur(s[11]) == [4], (s[8].text()[21], s[11].text()))
    r('Up nine times: the first row', cur(s[12]) == [0], cur(s[12]))
    r('Right: a week on; Left twice: a week back', body(s[13]) == pad(m.rows(TOD + D.timedelta(7), 7, True)) and body(s[14]) == pad(m.rows(TOD - D.timedelta(7), 7, True)), s[14].text())
    r('T: today again; G 03-17; G fish: said', body(s[15]) == pad(w) and s[16].text()[21].startswith('Which day') and body(s[17]) == pad(m.rows(D.date(2027, 3, 17), 7, True)) and 'A day is' in s[18].text()[21] and body(s[18]) == body(s[17]), s[18].text())
    r('? every key, any key back', 'every key' in s[19].text()[0] and body(s[20]) == body(s[17]), s[19].text())
    r('^Q: the prompt, the cursor seen; the file as it began', s[21].text()[0] == 'LTOS>' and not s[21].hid and c.read('/AGENDA.TXT') == F['/AGENDA.TXT'], (s[21].text()[0], c.read('/AGENDA.TXT')))

    s, c = screen(F, ['a', '\r1500\rTea\r', ' ', '\r\x08\x08:00\r\r', 'a', 'fish\r\rX\r', ' ', ESC, 'a', '\r\r\r', ' ', ESC, 'a', 'yearly 02-29\r\rLeap\r', 'a', '+30\r\rFar\r', 'd' + 'y', 't' + DN + 'd'])
    at = lambda k: s[k].text()[16].strip()
    r('a bad time: said, all of it still in the form, then right', at(2) == 'The time is typed as 15:00. Press a key.' and 'Tea' in s[3].text()[7], s[2].text())
    m3 = Model(ev + [(0, TOD, '15:00', 'Tea')])
    r('... saved', body(s[4]) == pad(m3.rows(TOD, 7, True)), s[4].text())
    r('a bad day, no text: said; Esc', at(6) == 'When is that? Press a key.' and at(10) == 'What is it? Press a key.' and body(s[12]) == body(s[4]), (s[6].text(), s[10].text()))
    r('one not in this week: said', s[14].text()[21] == 'Saved. It is not on a day of this week.' and body(s[14]) == body(s[4]), s[14].text())
    r('one on another day: that week', body(s[16]) == pad(Model(ev + [(0, D.date(2027, 2, 4), None, 'Far')]).rows(D.date(2027, 2, 4), 7, True)), s[16].text())
    r('... removed; the file', c.read('/AGENDA.TXT') == F['/AGENDA.TXT'] + L('2027-01-05 15:00 Tea', 'yearly 02-29 Leap'), c.read('/AGENDA.TXT'))
    r('D on one that comes again says so', s[18].text()[21] == 'Remove it, every time it comes? (Y/N)', s[18].text()[21])

    many = [(0, TOD + D.timedelta(k // 15), '%02d:%02d' % (k // 15 + 6, k % 15), 'No %d' % k) for k in range(90)]; m = Model(many); w = m.rows(TOD, 7, True)[:90]
    s, c = screen({'/AGENDA.TXT': L(*[m.line(e) for e in many])}, [DN * 17, DN, DN * 40, DN * 60, UP * 17, UP, UP * 36, UP * 40, 'a', '\r\rOne more\r', ' ', ESC, 'dy', 'a', '\r\rOne more\r'], '@12')
    def okrow(k, n): return body(s[k])[cur(s[k])[0]] == w[n] or body(s[k])[cur(s[k])[0]].lstrip() in w[n]
    r('90 events in a week: down and up the list', all(len(cur(s[k])) == 1 and okrow(k, n) for k, n in enumerate([0, 17, 18, 58, 89, 72, 71, 35, 0])), [(cur(x), x.text()[2:5]) for x in s[:9]])
    r('... each window in order', all(body(x) == w[w.index(body(x)[1]) - 1:][:18] for x in s[1:9]), [body(x) for x in s[1:9] if body(x)[1] not in w][:1])
    r('a 91st: no room, said; one out, then it goes in', 'There is no room' in s[10].text()[16] and c.read('/AGENDA.TXT') == L(*[m.line(e) for e in many[1:]], '2027-01-05 One more'), (s[10].text()[16], c.read('/AGENDA.TXT')[-60:]))

    # ---- limits
    out, c = typed({'/AGENDA.TXT': L(*['2027-01-05 x'] * 91)}, ['AGENDA', 'AGENDA -l'])
    r('91 events: said', all('too big' in o for o in out), out)
    full = b'#' + b'x' * 199 + b'\r\n'; big = full * 19 + b'2027-01-05 Last\r\n'
    out, c = typed({'/AGENDA.TXT': big}, ['AGENDA -l T', 'AGENDA -t T Another that does not fit', 'PROTECT /AGENDA.TXT'])
    r('3,855 bytes: read; one more: room', 'Last' in out[0] and 'Added' in out[1], out)
    out, c = typed({'/AGENDA.TXT': big + b'#' * 100}, ['AGENDA -t T No', 'AGENDA -l T'])
    r('3,955 bytes: read, no room for more, the file as it was', 'no room' in out[0] and 'Last' in out[1] and c.read('/AGENDA.TXT') == big + b'#' * 100, out)
    out, c = typed({'/AGENDA.TXT': big + b'#' * 200}, ['AGENDA -l'])
    r('4,055 bytes: too big, said', 'too big' in out[0], out)
    out, c = typed(dict(F), ['PROTECT /AGENDA.TXT', 'AGENDA -t T No'])
    r('protected: not saved, said', 'Not saved' in out[1] and c.read('/AGENDA.TXT') == F['/AGENDA.TXT'], out)
    out, c = typed(dict(F), ['AGENDA', 'AGENDA -l', 'AGENDA -c', 'AGENDA -t 01-05 x', 'AGENDA -t 2027-01-08 Full date', 'AGENDA -l 2027-01-08'], dict(WEBSTEPS_NOCLOCK='1'))
    r('no clock: said; full dates work', all('needs the clock' in o for o in out[:3]) and 'AGENDA -t day' in out[3] and 'Added' in out[4] and 'Full date' in out[5], out)
    out, c = typed({}, ['AGENDA -l', 'AGENDA -t T First'])
    r('no file: none; the first one makes it', out[0].strip() == 'No events then.' and c.read('/AGENDA.TXT') == b'2027-01-05 First\r\n', out)
    return r.end()


if __name__ == '__main__': sys.exit(0 if main() else 1)
