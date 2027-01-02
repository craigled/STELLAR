# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""LOG.PRG and the run log (log.asm, logsec.asm, the kernel's LOGR) in the web Elf2K under Node: LTOS's starts and every
program in /LOG/APPS.LOG; on through resets and power-offs until LOG OFF; STELLAR apps, scripts, pipes; the log full and
going round; the file gone, its room used by another file; a sector spoilt; no clock; the installer's U.

    python3 LTOS/verify_log.py
    python3 LTOS/verify_log.py fromide clocks       (the start of it, then just these parts)
"""
import os, re, shutil, sys, tempfile
from concurrent.futures import ThreadPoolExecutor
import webcard as W, build, verify_phase0 as V, verify_phase1 as P1, verify_phase2 as P2
P = 'LTOS> '
CLK = dict(WEBSTEPS_CLOCK='09:59:58', WEBSTEPS_DATE='2027-01-02', WEBSTEPS_MORE='')
SELF = 86


def log(card, trim=True):
    """The log's lines, oldest first, and LBA 86"""
    d = open(card.path, 'rb').read(); s = d[SELF * 512:SELF * 512 + 512]; f = card.read('/LOG/APPS.LOG'); n, cur = s[15], s[16]
    assert s[4:8] == b'RLOG' and len(f) == n * 512 and d[int.from_bytes(s[11:15], 'big') * 512:][:len(f)] == f, 'LBA 86 does not say where the file is'
    out = []
    for i in range(n):
        x = f[(cur + 1 + i) % n * 512:][:512]
        for k in range(1, 16):
            r = x[32 * k:32 * k + 32]; assert r[30:] == b'\r\n', r
            if r[0] != 32: out.append(r[:30].decode().rstrip())
    return out, s


def names(l): return [x[20:] for x in l]


def raw(img, at, b):
    with open(img, 'r+b') as f: f.seek(at); f.write(b)


def main():
    rep = W.Report('LOG'); base = W.base()
    fsck = lambda c: P2.fsck_free(open(c.path, 'rb').read())[0]
    def go(st, img=None, files={}, env=CLK): return W.steps(files, st, env, img)

    # ---- never on: nothing anywhere
    t, c = go([(P, 'HELLO\r'), (P, 'LOG\r'), ('LOG ON starts one', ''), (P, 'LOG OFF\r'), (P, '')]); d = open(c.path, 'rb').read()
    rep('never on: LBA 86 and 87 stay empty, LOG says so', not any(d[SELF * 512:(SELF + 2) * 512]) and c.read('/LOG/APPS.LOG') is None and 'off already' in t, t[-300:])

    # ---- on; programs; off; on
    t, c1 = go([(P, 'LOG ON\r'), ('until LOG OFF', ''), (P, 'hello\r'), (P, 'CAL\r'), (P, 'DISKINFO\r'), (P, 'LOG\r'), (P, '')])
    l, s = log(c1); on = c1
    rep('LOG ON, then programs: each with the date and time', names(l) == ['HELLO', 'CAL', 'DISKINFO', 'LOG'] and all(re.fullmatch(r'2027-01-02 (09:59|10:0\d):\d\d \w+', x) for x in l), l)
    shown = [x for x in t.replace('\r', '').split('\n') if re.match('2027-', x)]
    rep('LOG shows them', 'The run log is on.' in t and shown == l, (shown, t[-400:]))
    rep('64 KB, in one piece, read-only; the card clean', s[15] == 128 and s[9] == 1 and not fsck(c1), fsck(c1))
    bounce = build.stl_of(open(os.path.join(W.HERE, '..', 'APPLICATIONS', 'Bounce.lst')).read())

    def restarts(rep):
        # ---- resets and power-offs, over and over
        st = [(P, '')]
        for i in range(6): st += [('@power' if i % 2 else '@reset', ''), (P, 'HELLO\r'), (P, '')]
        t, c2 = go(st, on.path); l, s = log(c2)
        rep('6 resets and power-offs: on all the time, each start in it', names(l)[4:] == ['LTOS START'] + ['LTOS START', 'HELLO'] * 6 and s[9] == 1, names(l))
        t, c3 = go([(P, 'LOG OFF\r'), (P, 'HELLO\r'), (P, ''), ('@power', ''), (P, 'HELLO\r'), (P, 'LOG\r'), (P, '')], c2.path); l3, s = log(c3)
        rep('LOG OFF: nothing more, after a power-off either; what it had is kept', names(l3) == names(l) + ['LTOS START', 'LOG'] and s[9] == 0 and 'The run log is off: LOG ON' in t, names(l3)[-4:])
        t, c4 = go([(P, 'LOG ON\r'), (P, 'HELLO\r'), (P, '')], c3.path); l4, _ = log(c4)
        rep('LOG ON again: on from there', names(l4) == names(l3) + ['HELLO'], names(l4)[-4:])
        t, c6 = go([(P, 'LOG -c\r'), (P, '')], c4.path); w = names(log(c6)[0]); g = [x.split(None, 1) for x in t.replace('\r', '').split('\n') if re.match(r' +\d+  \w', x)]
        rep('LOG -c: how many of each, most first', {b: int(a) for a, b in g} == {x: w.count(x) for x in w} and [int(a) for a, _ in g] == sorted((int(a) for a, _ in g), reverse=True), (g, t[-300:]))
        # ---- LBA 86 lost (a card written again by another program), the file still there
        img3 = tempfile.mktemp('.img'); shutil.copy(c4.path, img3); raw(img3, SELF * 512, bytes(1024)); was = names(log(c4)[0])
        t, c = go([(P, 'HELLO\r'), (P, 'LOG ON\r'), (P, 'CAL\r'), (P, '')], img3); l, _ = log(c)
        rep('LBA 86 lost: LOG ON goes on with the file there is', sorted(names(l)) == sorted(was + ['CAL']), names(l)[-3:])

    def scripts(rep):
        # ---- scripts, pipes, STELLAR apps, paths
        fs = {'/JOB.SH': W.lines('HELLO', 'CAL', 'HELLO'), '/A.TXT': W.lines('b', 'a'), '/G/BOUNCE.STL': bounce}
        t, c = go([(P, 'JOB\r'), (P, 'SH JOB\r'), (P, 'SORT A.TXT | WC\r'), (P, '/BIN/OFFICE/CAL\r'), (P, 'HELLO > X.TXT\r'), (P, 'NOSUCH 1\r'), (P, 'RUN /BIN/HELLO.PRG\r'), (P, '')], on.path, fs)
        l, _ = log(c)
        rep('scripts by name, a pipe\'s commands, a path, a > file, a wrong word', names(l)[4:] == ['LTOS START', 'JOB', 'JOB', 'SORT', 'WC', 'CAL', 'HELLO', 'NOSUCH', 'HELLO'], names(l)[4:])
        t, c = go([(P, 'LOG ALL\r'), (P, 'JOB\r'), (P, 'LOG\r'), (P, 'LOG ON\r'), (P, 'JOB\r'), (P, '')], on.path, fs); l, _ = log(c)
        rep('LOG ALL: a script\'s commands too; LOG ON: not', names(l)[4:] == ['LTOS START', 'LOG', 'JOB', 'HELLO', 'CAL', 'HELLO', 'LOG', 'LOG', 'JOB'] and 'with the commands in scripts.' in t, names(l)[4:])
        t, c = go([(P, 'LOG ALL\r'), (P, 'BIG\r'), (P, '')], on.path, {'/BIG.SH': W.lines('AWK 1 A.TXT', 'HELLO'), **fs}); l, _ = log(c)
        rep('a script that has SH read again: SH not in it', names(l)[4:] == ['LTOS START', 'LOG', 'BIG', 'AWK', 'HELLO'], names(l)[4:])
        t, c = go([(P, 'CD G\r'), ('G> ', 'BOUNCE\r'), ('@6', '\x1b'), ('the kernel', ''), (P, 'stellar  /g/bounce.stl\r'), ('@6', '\x1b'), ('the kernel', ''), (P, 'HELLO\r'), (P, ''), ('@reset', ''), (P, '')], on.path, fs); l, _ = log(c)
        rep('a STELLAR app by name; its end is no start; the reset after is', names(l)[4:] == ['LTOS START', 'CD', 'BOUNCE', 'BOUNCE', 'HELLO', 'LTOS START'], (names(l)[4:], t[-200:]))
        # ---- LC and CRON run programs through scripts of their own: those are logged, their own comings and goings not
        t, c = go([(P, 'SH _LC\r'), ('^Q quit', '\x11'), (P, 'JOB\r'), (P, '')], on.path, {'/_LC.SH': W.lines('HELLO', 'LC -z'), **fs}); l, _ = log(c)
        rep('from LC\'s own script: the program, not SH or LC again', names(l)[4:] == ['LTOS START', 'HELLO', 'JOB'], names(l)[4:])

    def full(rep):
        # ---- full, and round: 4 sectors' worth of room left
        img = tempfile.mktemp('.img'); shutil.copy(on.path, img); d = open(img, 'rb').read(); s = d[SELF * 512:][:512]; lba = int.from_bytes(s[11:15], 'big')
        hdr = d[lba * 512:][:32]; full = b''.join(hdr + b''.join(b'2026-12-%02d 08:%02d:%02d OLD%05d  \r\n' % (1 + i // 64, i % 60, k, i * 15 + k) for k in range(15)) for i in range(128))
        assert len(full) == 65536; raw(img, lba * 512, full); raw(img, SELF * 512 + 16, bytes([127]))
        t, c = go([(P, 'HELLO\r')] + [(P, 'CAL\r')] * 14 + [(P, 'HELLO\r'), (P, '')], img); l, s = log(c)
        rep('full: the oldest 15 go for the next 15, and round to the first', s[16] == 1 and names(l)[0] == 'OLD00030' and names(l)[-17:] == ['LTOS START', 'HELLO'] + ['CAL'] * 14 + ['HELLO'] and len(l) == 126 * 15 + 17, (s[16], names(l)[:1], names(l)[-18:], len(l)))
        t, c5 = go([(P, 'LOG -a > /ALL.TXT\r'), (P, 'LOG -c > /N.TXT\r'), (P, 'LOG 150 > /L.TXT\r'), (P, '')], c.path); l5, _ = log(c5)
        a = c5.read('/ALL.TXT').decode().split('\n')[:-1]; n = c5.read('/N.TXT').decode().split('\n')[:-1]; z = c5.read('/L.TXT').decode().split('\n')[:-1]
        k = names(l5).index('LTOS START', names(l5).index('LTOS START') + 1)
        rep('LOG -a: every line, in order', a == l5[:k + 2], (len(a), k, a[:2], a[-2:]))
        rep('LOG 150: the last 150', z[0] == 'The run log is on.' and z[1:] == l5[-150:], (len(z), z[:3], z[-1]))
        rep('LOG -c: 500 names at most', len(n) == 500 and n[0] == '   1  ' + names(l5)[0], (len(n), n[:3]))
        # ---- the power gone at a bad moment: a full sector and the next emptied, LBA 86 not yet written
        img2 = tempfile.mktemp('.img'); shutil.copy(img, img2); raw(img2, SELF * 512 + 16, bytes([5])); raw(img2, (lba + 6) * 512, hdr + (b' ' * 30 + b'\r\n') * 15)
        t, c = go([(P, 'HELLO\r'), (P, '')], img2); l, s = log(c)
        rep('the power gone between two writes: on with the next sector', s[16] == 6 and names(l)[-2:] == ['LTOS START', 'HELLO'], (s[16], names(l)[-3:]))
        raw(img2, (lba + 5) * 512, b'\xff' * 512)
        t, c = go([(P, 'HELLO\r'), (P, 'LOG\r'), (P, '')], img2); l = open(c.path, 'rb').read()[(lba + 6) * 512:][:512]
        rep('a spoilt sector is passed by', b'LTOS START' in l and b'HELLO' in l and b'LOG  ' in l, l[:100])
        t, c = go([(P, 'LOG CLEAR\r'), ('(Y/N) ', 'N'), (P, 'LOG CLEAR\r'), ('(Y/N) ', 'Y'), ('done.', ''), (P, 'HELLO\r'), (P, '')], c5.path); l, s = log(c)
        rep('LOG CLEAR: asks; empty, and on', names(l) == ['HELLO'] and s[16] == 0 and s[9] == 1, names(l))

    # ---- an LTOS update (the installer's U); a password; CRON; LC and a STELLAR app
    def update(rep):
        kimg, _ = build.kernel(); mem, _, _ = build.build(kimg); cf = P1.CV.CF(sectors=W.N); P1.load_image(cf, open(on.path, 'rb').read())
        _, e, _ = P1.installed(mem, W.N, b'U', cf=cf); img = tempfile.mktemp('.img'); open(img, 'wb').write(V.image(cf, W.N))
        t, c = go([(P, 'HELLO\r'), (P, '')], img); l, s = log(c)
        rep('an LTOS update (U): still on, nothing lost', names(l) == ['HELLO', 'CAL', 'DISKINFO', 'LOG', 'LTOS START', 'HELLO'] and s[9] == 1, (names(l), e.text()[-200:]))

    def password(rep):
        t, c = go([(P, 'PASSWD\r'), ('characters): ', 'four\r'), ('The same again: ', 'four\r'), (P, ''), ('@reset', ''), ('Password: ', 'four\r'), (P, 'BOUNCE\r'), ('@6', '\x1b'), (P, 'HELLO\r'), (P, ''),
                   ('@power', ''), ('Password: ', 'four\r'), (P, '')], on.path, {'/BOUNCE.STL': bounce, '/CFG/X.TXT': b'x'}); l, _ = log(c)
        rep('with a password: each start once, an app\'s end none', names(l)[4:] == ['LTOS START', 'PASSWD', 'LTOS START', 'BOUNCE', 'HELLO', 'LTOS START'], names(l)[4:])

    def cron(rep):
        t, c = go([(P, 'CRON RUN\r'), ('Hello', ''), ('@3', '\x1b'), (P, 'HELLO\r'), (P, '')], on.path, {'/CRON.TAB': W.lines('CRON y', 'y * * * * * HELLO')}); l, _ = log(c)
        rep('CRON RUN: it, and the jobs it runs', names(l)[4:] == ['LTOS START', 'CRON', 'HELLO', 'HELLO'], (names(l)[4:], t[-200:]))

    def fromlc(rep):
        t, c = go([(P, 'CD G\r'), ('G> ', 'LC\r'), ('^Q quit', ''), ('@2', '\x1b[B'), ('@2', '9'), ('@12', '\x1b'), ('^Q quit', ''), ('@4', '\x11'), (P, 'HELLO\r'), (P, '')], on.path, {'/G/BOUNCE.STL': bounce}); l, _ = log(c)
        rep('a STELLAR app run from LC: LC once, not again when it comes back', names(l)[4:] == ['LTOS START', 'CD', 'LC', 'BOUNCE', 'HELLO'], names(l)[4:])

    def deleted(rep):
        # ---- the file deleted, its room another file's
        big = bytes(range(256)) * 250
        t, c = go([(P, 'PROTECT -U /LOG/APPS.LOG\r'), (P, 'RM /LOG/APPS.LOG\r'), (P, '')], on.path); c.write({'/BIG.BIN': big, '/BIG2.BIN': big, '/BIG3.BIN': big})
        t, c = go([(P, 'HELLO\r'), (P, 'CAL\r'), (P, 'LOG\r'), (P, '')], c.path)
        rep('deleted, and its room used: no file harmed, LOG says it is gone', all(c.read(f) == big for f in ('/BIG.BIN', '/BIG2.BIN', '/BIG3.BIN')) and 'The log file is gone' in t and not fsck(c), (t[-300:], fsck(c)))
        t, c = go([(P, 'LOG ON\r'), ('until LOG OFF', ''), (P, 'HELLO\r'), (P, '')], c.path); l, _ = log(c)
        rep('LOG ON makes a new one', names(l) == ['HELLO'] and not fsck(c), (l, fsck(c)))

    def others(rep):
        t, c = go([(P, 'HELLO\r'), (P, '')], on.path, env=dict(CLK, WEBSTEPS_NOCLOCK='1')); l, _ = log(c)
        rep('no clock: dashes for the time', l[-1] == '-' * 19 + ' HELLO', l[-2:])
        t, c = go([(P, 'LOG XYZ\r'), (P, 'LOG -q\r'), (P, 'LOG 0\r'), (P, 'LOG ONE\r'), (P, '')])
        rep('wrong words: how to use it', t.count('LOG -c  how many times') == 4, t[-300:])
        im = W.Card(shutil.copy(base, tempfile.mktemp('.img'))); i = 0
        while True:
            try: im.write({'/F%d.BIN' % i: b'x' * (200000 if i < 60 else 20000)}); i += 1
            except BaseException: break
            if i > 90: break
        t, c = go([(P, 'LOG ON\r'), (P, 'HELLO\r'), (P, '')], im.path)
        rep('a full card: LOG ON says so, nothing left behind', ('no room for it' in t or 'card is full' in t) and c.read('/LOG/APPS.LOG') is None and not fsck(c), (i, t[-300:], fsck(c)))

    def clocks(rep):
        # ---- the clock chip's other ways to count (register B: 4 binary or else BCD, 2 24-hour or else 12 with $80 for PM)
        for what, r, want in (('BCD, 24-hour', '05 0 07 0 23 0 05 31 12 26 20 02', '2026-12-31 23:07:05'), ('binary, 12-hour, PM', '5 0 7 0 8B 0 5 1F C 36 20 04', '2026-12-31 23:07:05'),
                              ('BCD, 12-hour, 12 AM', '05 0 07 0 12 0 05 09 01 27 20 00', '2027-01-09 00:07:05'), ('BCD, 12-hour, 12 PM', '05 0 07 0 92 0 05 09 01 27 20 00', '2027-01-09 12:07:05'),
                              ('BCD, 12-hour, 11 AM', '59 0 59 0 11 0 05 09 10 27 20 00', '2027-10-09 11:59:59')):
            t, c = go([(P, 'HELLO\r'), (P, '')], on.path, env={'WEBSTEPS_RTC': r}); l, _ = log(c)
            rep('the clock in ' + what, l[-1] == want + ' HELLO', l[-1])

    def errors(rep):
        # ---- a card that fails on the log's sectors: every program runs as ever, nothing else on the card is changed
        d = open(on.path, 'rb').read(); f = int.from_bytes(d[SELF * 512 + 11:SELF * 512 + 15], 'big')
        for what, bad in (('reading LBA 86', 'r86'), ('reading LBA 87', 'r87'), ('reading the log', ' '.join('r%d' % (f + i) for i in range(128))), ('writing the log', ' '.join('w%d' % (f + i) for i in range(128))), ('writing LBA 86', 'w86')):
            t, c = go([(P, 'HELLO\r'), (P, 'JOB\r'), (P, 'HELLO | WC\r'), (P, '')], on.path, {'/JOB.SH': W.lines('HELLO')}, dict(CLK, WEBSTEPS_BAD=bad))
            rep('card error, ' + what + ': the programs run', t.count('Hello from HELLO') == 2 and re.search(r'\n *2 +\d+ +\d+', t) is not None and not fsck(c), (t[-500:], fsck(c)))

    def fromide(rep):
        t, c = go([(P, 'IDE X.C\r'), ('Quit', '\x0b'), ('@2', ' '), ('@2', 'b'), ('worked', ''), ('Quit', 'N'), ('@1', 'r'), ('a key to go back', ' '), ('Quit', '\x11'), (P, 'HELLO\r'), (P, '')], on.path,
                  {'/X.C': W.lines('void main() {', '  print("one\\n");', '}')}); l, _ = log(c); n = names(l)[4:]
        rep('from IDE: IDE once, what it builds with and the program run', n[:2] == ['LTOS START', 'IDE'] and n.count('IDE') == 1 and n[-2:] == ['X', 'HELLO'] and 'SH' not in n, (n, t[-300:]))

    # ---- each of these starts from a card of its own: side by side
    def part(f):
        said = []
        try: f(lambda *a: said.append(a))
        except Exception as e: said.append((f.__name__ + ': stopped', False, repr(e)[-900:]))      # (the other parts still tell)
        return said
    parts = (restarts, scripts, full, update, password, cron, fromlc, fromide, clocks, errors, deleted, others)
    with ThreadPoolExecutor(8) as ex:
        for f in [ex.submit(part, f) for f in parts if f.__name__ in sys.argv[1:] or not sys.argv[1:]]:
            for a in f.result(): rep(*a)
    return rep.end()


if __name__ == '__main__': sys.exit(0 if main() else 1)
