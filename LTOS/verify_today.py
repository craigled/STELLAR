# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""TODAY.PRG and DATES.LIB (dates.lib.in) on the simulated Elf2K: the library's dates, typed days and event lines against Python's;
TODAY's whole page on four days from one set of files; no files, no clock, a bad day (> NAME left alone); the files unchanged.

    python3 LTOS/verify_today.py
"""
import datetime as D, os, re, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.join(HERE, '..', 'SC')]
import build, tsn, webcard as W

Z, TOD = D.date(2000, 1, 1), D.date(2027, 1, 5)
dn = lambda d: (d - Z).days
PROG = '''extern "DATES.LIB"; extern u16 dayno(u16,u16,u16); extern void split(u16); extern u16 part(u16); extern u16 getday(u16,u16); extern u16 after();
extern u16 event(u16,u16); extern u16 ev(u16); extern u16 falls(u16,u16,u16); extern u16 show(u16,u16); extern u16 dayname(u16);
u8 ln[300]; u16 tod;
void main(){ u16 n,i;
 for(n=0;n<36525;n+=97){ split(n); printu(part(0)); putc('-'); printu(part(1)); putc('-'); printu(part(2)); putc(' '); show(dayname(part(3)),9); putc(' '); show(dayname(part(1)+6),9); putc(' '); printu(dayno(part(0)-2000,part(1),part(2))); print("\\r\\n"); }
 fopen("/IN.TXT"); fgets(ln); tod=dayno(27,1,5);
 while(fgets(ln)!=65535){ if(ln[0]=='D'){ n=getday(ln+1,tod); printu(n); putc(' '); if(n!=65535) show(after(),30); print("|\\r\\n"); }
  else { n=event(ln+1,65535); if(ln[0]=='L') n=event(ln+1,tod); printu(n); if(n){ putc(' '); printu(ev(0)); putc(' '); printu(ev(1)); putc(' '); printu(ev(2)); putc(' '); show(ev(3),99);
    putc(' '); for(i=tod-10;i<tod+430;i++) if(falls(i,ev(0),ev(1))) { printu(i-tod+10); putc(' '); } } print("|\\r\\n"); } }
}'''
DAYS = [('2027-03-17', D.date(2027, 3, 17)), ('2027-02-29', None), ('2028-02-29 x', D.date(2028, 2, 29)), ('03-17 abc', D.date(2027, 3, 17)),
        ('01-04', D.date(2028, 1, 4)), ('01-05', TOD), ('1-6', D.date(2027, 1, 6)), ('02-29', D.date(2028, 2, 29)), ('02-30', None), ('13-01', None),
        ('T', TOD), ('today  hi', TOD), ('Tomorrow', D.date(2027, 1, 6)), ('+3 x', D.date(2027, 1, 8)), ('+', None), ('Tue', TOD),
        ('wednesday a', D.date(2027, 1, 6)), ('mon', D.date(2027, 1, 11)), ('Sunset walk', None), ('x', None), ('', None), ('2027-01-05x', None),
        ('1999-01-01', None), ('2100-01-01', None), ('2099-12-31', D.date(2099, 12, 31)), ('2000-01-01', Z), ('10:30', None), ('Tu', None), ('  T', TOD)]
EV = [('E2027-01-05 15:00  Dentist', (0, dn(TOD), 901, 'Dentist', lambda d: d == TOD)),
      ('Eweekly Sun 11:00 Church', (1, 0, 661, 'Church', lambda d: d.isoweekday() == 7)),
      ('EWEEKLY Wednesday Bins', (1, 3, 0, 'Bins', lambda d: d.isoweekday() == 3)),
      ('Emonthly 31 Rent', (2, 31, 0, 'Rent', lambda d: d.day == 31)),
      ('Eyearly 03-17 0:00 St Patrick', (3, 785, 1, 'St Patrick', lambda d: (d.month, d.day) == (3, 17))),
      ('Eyearly 02-29 Leap', (3, 541, 0, 'Leap', lambda d: (d.month, d.day) == (2, 29) or (d.month, d.day) == (3, 1) and d.year % 4)),
      ('E# a comment', None), ('E', None), ('E01-05 Short', None), ('L01-05 23:59 Short', (0, dn(TOD), 1440, 'Short', lambda d: d == TOD)),
      ('E2027-01-05 10 people to tea', (0, dn(TOD), 0, '10 people to tea', lambda d: d == TOD)), ('E2027-01-05 25:00 x', (0, dn(TOD), 0, '25:00 x', lambda d: d == TOD)),
      ('E2027-01-05 9:5 x', (0, dn(TOD), 0, '9:5 x', lambda d: d == TOD)), ('Emonthly 32 x', None), ('Emonthly x', None), ('Eyearly 02-30 x', None),
      ('Eweekly fish', None), ('L+2 Fri', (0, dn(TOD) + 2, 0, 'Fri', lambda d: d == TOD + D.timedelta(2)))]

L = W.lines
FILES = {
    '/AGENDA.TXT': L('# my events', '2027-01-05 15:00 Dentist', 'weekly Tue 11:00 Prayer meeting', '2027-01-06 09:30 Bins out early',
                     'yearly 01-05 Wedding anniversary', '2027-01-04 Gone by', *['2027-03-01 %02d:00 Busy %d' % (k, k) for k in range(20, 1, -1)]),
    '/TODO.TXT': L('[ ] 2027-01-05 ! Ring the bank', '[ ] 2027-01-02 Buy stamps', '[ ] 2027-01-04 Post the card', '[ ] 2027-01-03 TRIP/7: Pack',
                   '[x] 2027-01-01 Done it', '[ ] No date', '[ ] 2027-02-01 Later', *['[ ] 2027-03-01 Job %d' % k for k in range(8)]),
    '/CONTACTS.TXT': L('NAME: Later', 'BDAY: 3 February 1999', '', 'NAME: Tom', 'BDAY: 5 January 1970', '', 'NAME: Ann Lee', 'BDAY: 1980-01-07', '', 'NAME: Far', 'BDAY: 1 June', '',
                       'NAME: Sam', 'BDAY: 12/01/2001', '', 'NAME: Leap', 'BDAY: 29 February 2004'),
    '/BIBLE/MEMVERSE.TXT': L('Pray without ceasing. (1Thessalonians 5:17)')}
VERSE = ['VERSE     Pray without ceasing. (1Thessalonians 5:17)']
PAGES = [
    ('TODAY', ['Tuesday 5 January 2027', '', 'EVENTS    Wedding anniversary', '          11:00  Prayer meeting', '          15:00  Dentist',
               'TOMORROW  09:30  Bins out early', 'DUE       ! Ring the bank', '          Buy stamps (3 days late)', '          Post the card (1 day late)',
               'PLANS     TRIP/7: Pack (2 days late)', 'BIRTHDAY  Tom, today', '          Ann Lee, Thursday', '          Sam, Tuesday week'] + VERSE),
    ('TODAY 02-01', ['Monday 1 February 2027', '', 'TOMORROW  11:00  Prayer meeting', 'DUE       Later', 'BIRTHDAY  Later, Wednesday'] + VERSE),
    ('TODAY 2027-03-01', ['Monday 1 March 2027', '', *['%s%02d:00  Busy %d' % ('EVENTS    ' if k == 2 else ' ' * 10, k, k) for k in range(2, 18)]]),
    ('TODAY +1', ['Wednesday 6 January 2027', '', 'EVENTS    09:30  Bins out early', 'BIRTHDAY  Ann Lee, tomorrow', '          Sam, Tuesday'] + VERSE)]
BAD = 'Usage:  TODAY [day]      (the day: 2027-03-17, 03-17, Tue or +3)'


def main():
    r = W.Report('verify_today'); env = dict(WEBSTEPS_CLOCK='10:00:00', WEBSTEPS_DATE='2027-01-05')
    build.file_lib(); build.form_lib(); build.dates_lib()
    was = list(tsn.EXTDIRS); tsn.EXTDIRS[:0] = [HERE, os.path.join(HERE, 'out')]
    prg = tsn.assemble(tsn.compile_text(PROG), os.path.join(HERE, 'out', 'zzdates'))[0]; tsn.EXTDIRS[:] = was
    for f in os.listdir(os.path.join(HERE, 'out')):
        if f.startswith('zzdates'): os.remove(os.path.join(HERE, 'out', f))
    _, c = W.run({'/ZZDATES.PRG': prg, '/IN.TXT': L('top', *['D' + a for a, _ in DAYS], *[a for a, _ in EV])}, ['ZZDATES > /O.TXT'])
    got = c.read('/O.TXT').decode().replace('\r', '').split('\n'); exp = []
    for n in range(0, 36525, 97): d = Z + D.timedelta(n); exp.append('%d-%d-%d %s %s %d' % (d.year, d.month, d.day, d.strftime('%A'), d.strftime('%B'), n))
    for a, d in DAYS: exp.append('65535 |' if d is None else '%d %s|' % (dn(d), re.sub(r'^\s*\S+', '', a)))
    for a, x in EV: exp.append('0|' if x is None else '1 %d %d %d %s %s|' % (x[:4] + (''.join('%d ' % i for i in range(440) if x[4](TOD + D.timedelta(i - 10))),)))
    bad = [(a, b) for a, b in zip(exp, got) if a != b]
    r('DATES.LIB: %d dates, days and events as Python has them' % len(exp), not bad and len(got) == len(exp) + 1, bad[:3] or len(got))

    cmds = [x for x, _ in PAGES] + ['TODAY fish > /KEEP.TXT', 'TODAY T extra', 'TODAY > /PAGE.TXT']
    t, c = W.steps(dict(FILES, **{'/KEEP.TXT': b'kept\r\n'}), [('LTOS> ', x + '\r') for x in cmds] + [('LTOS> ', '')], env=env)
    out = [x.split('\n', 1)[1] for x in t.replace('\r', '').split('LTOS> ')[1:-1]]
    for (x, p), o in zip(PAGES, out):
        o = o.rstrip('\n').split('\n')
        if '03-01' in x:                                        # more than it shows
            m = [l for l in o if 'more' in l]
            r(x + ': 16 events, 6 tasks, and how many more', o[:len(p)] == p and m == ['          and 4 more: AGENDA', '          and 2 more: TODO'] and sum('Job' in l for l in o) == 6, o)
        else: r(x, o == p, o)
    r('a bad day: the usage, the > file as it was', out[4].strip() == BAD and c.read('/KEEP.TXT') == b'kept\r\n', out[4:5])
    r('words after the day: the usage', out[5].strip() == BAD, out[5])
    r('TODAY > PAGE.TXT: the same page', c.read('/PAGE.TXT').decode().replace('\r', '').rstrip('\n').split('\n') == PAGES[0][1], c.read('/PAGE.TXT'))
    r('the files as they were', all(c.read(k) == v for k, v in FILES.items()))

    t = W.steps({'/BIBLE/MEMVERSE.TXT': b''}, [('LTOS> ', 'TODAY 2027-01-05\r'), ('LTOS> ', '')], env=env)[0]
    r('no files: nothing for this day', 'Tuesday 5 January 2027' in t and 'Nothing for this day.' in t, t[-300:])
    t = W.steps({}, [('LTOS> ', 'TODAY\r'), ('LTOS> ', 'TODAY 2027-01-05\r'), ('LTOS> ', '')], env=dict(WEBSTEPS_NOCLOCK='1'))[0]
    r('no clock: says so; a full date works', 'There is no clock, so say the day: TODAY 2027-03-17' in t and 'Tuesday 5 January 2027' in t, t[-300:])
    return r.end()


if __name__ == '__main__': sys.exit(0 if main() else 1)
