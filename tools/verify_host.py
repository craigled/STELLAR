# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""PRINT PUT GET BACKUP SYNC (LTOS, hostq.inc) and elf2k-term's jobs (tools/elf2kterm.py), on the simulated Elf2K
(the real ROM and LTOS, 19200 baud). Each command typed at the prompt; its APC found as elf2k-term finds it; the
job done by elf2kterm.job, as in the terminal:
  1 PUT: the card's file on the Mac, the same bytes        2 PRINT: an EROFF file made into its PDF (not printed)
  3 GET in /DOCS: a Mac file onto the card; again: Y/N asked, Y replaces   4 GET of no Mac file: refused, prompt back
  5 BACKUP from /DOCS: every file on the Mac, LTOS back in /DOCS          6 SYNC STATUS: the plan, nothing changed
  7 no elf2k-term: PUT says so, the prompt back, nothing hangs

    python3 tools/verify_host.py [-v]
"""
import os, shutil, sys, tempfile
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, '..', 'LTOS')); sys.path.insert(0, HERE)
os.environ['ELF2KTERM_NOPRINT'] = '1'
import verify_phase0 as V
import verify_phase1 as P1
import verify_phase2 as P2
import verify_xfer as VX
import verify_cardfiles as VC
import build, cardsync as CS, macsync as MS, ltprint as LP
import elf2kterm as T

NB = 16384


def main():
    v = '-v' in sys.argv
    ok = True
    def report(label, e):
        nonlocal ok
        print('%s: %s' % (label, 'OK' if not e else 'FAIL')); [print('    ' + x) for x in e[:15]]; ok &= not e
    say = print if v else (lambda *a: None)
    kimg, _ = build.kernel(); mem, _, _ = build.build(kimg)
    cf, _, _ = P1.installed_full(mem, NB)
    letter = b'\\fBDear Craig\\fR,\r\nA letter.\r\n\x0cPage two.\r\n'
    files = {'/DOCS/NOTE.TXT': b'a note on the card\r\n' * 40, '/DOCS/LETTER.TXT': letter, '/DOCS/OLD.TXT': b'old\r\n'}
    def act(m):
        for p, d in files.items():
            q = os.path.join(m, *p.strip('/').split('/')); os.makedirs(os.path.dirname(q), exist_ok=True); open(q, 'wb').write(d)
        for dd, ds, fs in os.walk(m):
            for f in fs:
                if f.startswith('._'): os.remove(os.path.join(dd, f))
    img, _ = P2.mac(V.image(cf, NB), act); P1.load_image(cf, img)

    work = tempfile.mkdtemp()
    T.DOCS = LP.OUT = os.path.join(work, 'docs'); os.makedirs(T.DOCS)
    T.START = os.path.join(work, 'here'); os.makedirs(T.START)
    MS.MAC = os.path.join(work, 'mac'); os.makedirs(MS.MAC)
    MS.mac_running = lambda: False                # (a real elf2k open on this Mac: SYNC would refuse, rightly)
    open(os.path.join(MS.MAC, 'card.img'), 'wb').write(V.image(cf, NB))
    open(os.path.join(T.START, 'mac.txt'), 'wb').write(b'from the Mac\n')
    open(os.path.join(T.START, 'OLD.TXT'), 'wb').write(b'the Mac\'s newer one\n')
    open(os.path.join(T.START, 'my notes.txt'), 'wb').write(b'spaces in its name\n')
    backup = os.path.join(work, 'backup')
    keys = []
    screen = []
    def show(b): screen.append(b)
    def key(): return keys.pop(0) if keys else b'N'

    def one(line, answer=True):
        """line typed; its request found and done -> (the job's result, the request, the screen's text)"""
        del screen[:]
        yield from VC.CF.typed(line)
        apc, seen, reqs = T.APC(), b'', []
        while not reqs:
            d = yield ('recv', 1, 6.0)
            if not d: break
            sh, reqs = apc.feed(d); seen += sh
        if not reqs: return None, None, seen.decode('latin1')
        if not answer:                                # no elf2k-term: nothing answers
            rest, _ = yield from T.until([], 8.0)
            return None, reqs[0], (seen + rest).decode('latin1')
        r = yield from T.job(reqs[0][0], reqs[0][1], say, lambda q, c, d: d, show, key)
        return r, reqs[0], (seen + b''.join(screen)).decode('latin1')

    res = {}
    def session():
        yield from VC.CF.start(False)
        res[1] = yield from one('PUT /DOCS/NOTE.TXT')
        res[2] = yield from one('PRINT /DOCS/LETTER.TXT')
        yield from VC.CF.typed('CD /DOCS'); yield from T.until([], 10.0)
        res[3] = yield from one('GET mac.txt')
        keys[:] = [b'Y']
        res['3b'] = yield from one('GET OLD.TXT')
        res['3c'] = yield from one('GET my notes.txt')
        res['3d'] = yield from one('GET "my notes.txt" SPACED.TXT')
        res[4] = yield from one('GET nothere.txt')
        T.BACKUPS = backup
        res[5] = yield from one('BACKUP ' + backup)
        yield from VC.CF.typed(''); res['5p'] = yield from T.until([], 10.0)
        res[6] = yield from one('SYNC STATUS')
        res[7] = yield from one('PUT /DOCS/NOTE.TXT', answer=False)
        return True
    u, st, t = VC.session(cf, session(), cap=12_000_000_000)
    if v: print(t[-1500:])
    card = {k.replace(os.sep, '/').upper(): d for k, d in VX.files(bytes(V.image(cf, NB))).items()}

    e = []
    r, req, scr = res.get(1, (None, None, ''))
    if req != ('PUT', '/DOCS/NOTE.TXT'): e.append('request %r' % (req,))
    mac = os.path.join(T.DOCS, 'NOTE.TXT')
    if not os.path.exists(mac) or open(mac, 'rb').read() != files['/DOCS/NOTE.TXT']: e.append('not on the Mac as it was: %r' % scr[-200:])
    if '\x1b_' in scr: e.append('the APC reached the screen')
    report('1 PUT /DOCS/NOTE.TXT: the same bytes on the Mac, the request never on the screen', e)

    e = []
    r, req, scr = res.get(2, (None, None, ''))
    pdf = os.path.join(T.DOCS, 'LETTER.TXT.pdf')
    if r != letter: e.append('fetched %r' % (r,))
    if not os.path.exists(pdf) or b'/Courier-Bold' not in open(pdf, 'rb').read() or b'/Count 2' not in open(pdf, 'rb').read():
        e.append('no 2-page PDF with bold')
    report('2 PRINT /DOCS/LETTER.TXT: fetched, made into a 2-page PDF with its bold (the printer left out)', e)

    e = []
    r, req, scr = res.get(3, (None, None, ''))
    if card.get('DOCS/MAC.TXT') != b'from the Mac\n': e.append('/DOCS/MAC.TXT %r; %r' % (card.get('DOCS/MAC.TXT'), scr[-200:]))
    r, req, scr = res.get('3b', (None, None, ''))
    if '(Y/N)' not in scr: e.append('not asked: %r' % scr[-200:])
    if card.get('DOCS/OLD.TXT') != b'the Mac\'s newer one\n': e.append('/DOCS/OLD.TXT not replaced')
    for k, n in (('3c', 'DOCS/MYNOTES.TXT'), ('3d', 'DOCS/SPACED.TXT')):
        if card.get(n) != b'spaces in its name\n': e.append('%s: %r; %r' % (n, card.get(n), res.get(k, (0, 0, ''))[2][-150:]))
    report('3 GET mac.txt in /DOCS: onto the card as /DOCS/MAC.TXT; GET OLD.TXT: asked Y/N, Y replaced it; GET my notes.txt -> MYNOTES.TXT; GET "my notes.txt" SPACED.TXT', e)

    e = []
    r, req, scr = res.get(4, (None, None, ''))
    if r != 'nofile': e.append('result %r' % r)
    if not scr.endswith('LTOS /DOCS> '): e.append('prompt not back: %r' % scr[-60:])
    report('4 GET of no Mac file: refused, the prompt back', e)

    e = []
    r, req, scr = res.get(5, (None, None, ''))
    got = {os.path.relpath(os.path.join(d, f), backup).replace(os.sep, '/').upper() for d, ds, fs in os.walk(backup) for f in fs}
    if r != backup or 'DOCS/NOTE.TXT' not in got or 'MANIFEST.JSON' not in got: e.append('backup %r, %d files' % (r, len(got)))
    p5 = res.get('5p', (b'', False))[0]
    if not p5.endswith(b'LTOS /DOCS> '): e.append('not back in /DOCS: %r' % p5[-40:])
    report('5 BACKUP from /DOCS: %d files on the Mac with the manifest; LTOS back in /DOCS' % len(got), e)

    e = []
    r, req, scr = res.get(6, (None, None, ''))
    if not isinstance(r, dict) or 'plan' not in r: e.append('result %r' % (r,))
    report('6 SYNC STATUS: the plan shown, nothing changed', e)

    e = []
    r, req, scr = res.get(7, (None, None, ''))
    if 'No Mac terminal is listening' not in scr: e.append('screen %r' % scr[-200:])
    if not scr.endswith('LTOS /DOCS> '): e.append('prompt not back: %r' % scr[-60:])
    report('7 no elf2k-term: PUT says so after ~2 s, the prompt back', e)

    shutil.rmtree(work, ignore_errors=True)
    print('\nHOST: %s' % ('ALL PASS' if ok else 'FAIL'))
    return ok


if __name__ == '__main__':
    sys.exit(0 if main() else 1)
