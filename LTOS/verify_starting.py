# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
""""Starting up...": a program that takes over 5 seconds on a 1.75 MHz 1802 (2.9 on the 3 MHz Elf2K) to show anything
says so first (Craig 2026-12-28; startup.inc). Each one here, timed from Enter: something on the screen within the 2.9
seconds; the message gone once there is output (nothing of it left on the screen); never in a > file, a pipe or $(...).
    python3 LTOS/verify_starting.py
"""
import json, os, re, subprocess, sys
from concurrent.futures import ThreadPoolExecutor
import webcard as W
MSG, LIMIT = 'Starting up...', 5 * 1.75 / 3
TEXT = W.lines(*['Line %d of a file with a wurble in it, and 1802 more words to pass over.' % i for i in range(260)])
FILES = {'/D.SH': b'K=$(FIND BIG.TXT)\necho [$K]\n', '/BIG.TXT': TEXT, '/SM.TXT': TEXT[:1460], '/W/T.C': b'void main() { print("hi\\r\\n"); }\r\n', '/W/T.SC': b'void main() { print("hi"); }\r\n',
         '/CONTACTS.TXT': W.lines(*sum([['NAME: Smith %d' % i, 'CITY: Cork', ''] for i in range(200)], []))}
# whole screen (or it goes on by itself): the message only has to come; the others: rubbed out too
FULL = [('CD /W', 'IDE'), ('', 'LC'), ('', 'NANO /BIG.TXT'), ('', 'LTWRITER /BIG.TXT'), ('', 'LTWRITER'), ('', 'LTPLAN'), ('', 'XRAY -m STELLAR'), ('', 'SPLASH'), ('', 'WALK'), ('', 'MAN IDE')]
LINE = [('', c) for c in ('FREE', 'DU', 'FIND NOPE', 'TAIL /BIG.TXT', 'SORT /BIG.TXT', 'COPY /BIG.TXT /C.TXT', 'MAN NOPE', 'SPELL /BIG.TXT', 'CONTACTS -l Smith 199',
        'CONTACTS NOPE', 'TODO buy milk', 'NOTE buy milk', 'LTPLAN -l', 'LTPSYNC', 'CRON START', 'ZZTOP', 'NANO /W', 'LTWRITER NO/X')] + \
       [('CD /W', c) for c in ('CC T', 'SC T', 'MAKE')]


def time(x):
    r = subprocess.run([W.NODE, os.path.join(W.HERE, 'starttime.cjs'), IMG], input=json.dumps([x]), capture_output=True, text=True, env=dict(os.environ, STARTTIME_QUIET='4' if x in FULL else '16'))
    return json.loads(r.stdout)[0] if r.stdout else {'first': None, 'full': 0, 'all': r.stderr[-300:]}


def main():
    global IMG
    rep = W.Report('STARTING')
    import tempfile
    IMG = os.path.join(tempfile.mkdtemp(), 's.img'); open(IMG, 'wb').write(open(W.base(), 'rb').read()); W.Card(IMG).write(FILES)
    with ThreadPoolExecutor(6) as ex: R = list(ex.map(time, FULL + LINE))
    os.remove(IMG)
    for x, r in zip(FULL + LINE, R):
        said = r['all'].startswith('\r\n' + MSG) or r['all'].lstrip('\r\n').startswith(MSG)
        ok = r['first'] is not None and r['first'] <= LIMIT and said
        if x in LINE:
            t = W.Screen(); t.feed(re.sub(r'\x07|\x00', '', r['all'])); s = '\n'.join(t.text())
            ok = ok and 'tarting up' not in s and re.search(r'LTOS[^\n>]*>\s*$', s) and not re.search(r'(up|p)\.\.\.$', s, re.M)
        rep('%s: shown at %s s, all there at %.1f' % (x[1], '%.1f' % r['first'] if r['first'] is not None else '-', r['full']), ok, r['all'][-300:])
    got, card = W.run(FILES, ['FREE > /F1.TXT', 'FIND BIG.TXT > /F2.TXT', 'TAIL -n 1 /BIG.TXT > /F3.TXT', 'SORT /SM.TXT > /F4.TXT', 'SPELL /BIG.TXT > /F5.TXT', 'CONTACTS NOPE > /F6.TXT', 'NOTE a > /F7.TXT',
                              'TODO buy milk > /F8.TXT', 'LTPLAN -l > /F9.TXT', 'MAN SEQ > /FA.TXT', 'DU > /FB.TXT', 'TAIL -n 1 /BIG.TXT | WC -l', 'SH D', 'MEMVERSE > /FC.TXT'])
    f = {n: card.read('/F%s.TXT' % n) for n in '123456789ABC'}
    rep('> a file: nothing of it there', not any(b and (b'Start' in b or b' ' * 14 + b'\r' in b) for b in f.values()), f)
    rep('... and what should be there is', b'KB free' in f['1'] and f['2'].strip() == b'/BIG.TXT' and f['3'].startswith(b'Line 259') and f['4'].count(b'\n') == TEXT[:1460].count(b'\n') + (TEXT[1459:1460] != b'\n'), {k: (v or b'')[:80] for k, v in f.items()})
    rep('a pipe', got['TAIL -n 1 /BIG.TXT | WC -l'][-1].split()[0] == '1', got['TAIL -n 1 /BIG.TXT | WC -l'])
    rep('$(...)', got['SH D'][-1].strip() == '[/BIG.TXT]', got['SH D'])
    return rep.end()


if __name__ == '__main__': sys.exit(0 if main() else 1)
