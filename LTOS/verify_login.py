# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""LOGIN, PASSWD and LOGOUT on LTOS in the web Elf2K under Node (websteps.cjs), several cards at once: no password (LTOS
starts as ever); setting, changing and removing one; wrong tries, their waits and the lock, a reset during it; keys that
must not get round it; a STELLAR app's end (not asked; with -x y asked) and LC's; the record against a Python XTEA; the
record gone; the installer's U (keeps the login) and L (takes it off). fsck_msdos checks each card after.

    python3 LTOS/verify_login.py [-v]
"""
import glob, json, os, re, shutil, struct, subprocess, sys, tempfile, time
from concurrent.futures import ThreadPoolExecutor
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import verify_phase0 as V
import verify_phase1 as P1
import verify_phase2 as P2
import build

N = 16384
P, PW = 'LTOS> ', 'Password: '
NOW, NEW, AGAIN = 'The password now: ', 'characters): ', 'The same again: '
NEEDS = ['CD', 'LOGIN', 'LOGOUT', 'PASSWD', 'ECHO', 'DIR', 'TYPE', 'SH', 'STELLAR', 'LC', 'RM', 'PROTECT', 'HELLO', 'ATTACH']


def xtea(pw, salt, rounds=12):
    k = struct.unpack('<4I', pw.encode().ljust(16, b'\0')); a, b = struct.unpack('<2I', salt); M = 0xFFFFFFFF
    for _ in range(rounds):
        s = 0
        for _ in range(32):
            a = (a + ((((b << 4) ^ (b >> 5)) + b) ^ (s + k[s & 3]))) & M
            s = (s + 0x9E3779B9) & M
            b = (b + ((((a << 4) ^ (a >> 5)) + a) ^ (s + k[(s >> 11) & 3]))) & M
    return struct.pack('<2I', a, b)


def record(img):
    """(the login line, the record's 512 bytes) as the boot sector points to it"""
    line = img[0x35:0x3B]
    lba = int.from_bytes(img[0x3B:0x3F], 'big')
    return line, img[lba * 512:lba * 512 + 512]


def bootsum(img):
    d = 0
    for x in img[:0x41]: d = (d + x) * 2 & 255
    return d


def drive(img, steps):
    """-> (what the screen said, the card after, fsck's answer, the step it stuck at, when each step's text came)"""
    tmp = tempfile.mkdtemp(); a, b = os.path.join(tmp, 'a.img'), os.path.join(tmp, 'b.img'); open(a, 'wb').write(img)
    node = (sorted(glob.glob(os.path.expanduser('~/.nvm/versions/node/*/bin/node'))) or ['node'])[-1]
    r = subprocess.run(['nice', node, os.path.join(HERE, 'websteps.cjs'), a, b], input=json.dumps([list(s) + [200] * (3 - len(s)) for s in steps]),
                       capture_output=True, text=True, check=True, env=dict(os.environ, WEBSTEPS_CLOCK='10:00:00', WEBSTEPS_DATE='2026-12-31'))
    j = json.loads(r.stdout); out = open(b, 'rb').read(); shutil.rmtree(tmp)
    return j['text'].replace('\r', ''), out, P2.fsck_free(out)[0], j['stuck'], j['at']


def main():
    v, ok = '-v' in sys.argv, True
    def report(label, e):
        nonlocal ok
        print('%s: %s' % (label, 'OK' if not e else 'FAIL')); [print('    ' + x) for x in e[:14]]; ok &= not e
    full = [(n.ljust(8).encode() + b'PRG', build.prg(n.lower())) for n in ['RECV', 'MON', 'STLRX'] + NEEDS] + [(b'LC%d     OVL' % k, p) for k, p in enumerate(build.lc_ovl())]
    build.samples = lambda: full                                 # (only what is used here: assembling all 200 takes half a minute)
    kimg, _ = build.kernel(); mem, _, _ = build.build(kimg); cf, e2k, _ = P1.installed(mem, N); base = V.image(cf, N)
    sysf = {n[:8].decode().strip() + '.' + n[8:].decode().strip(): d for n, d in build.samples()}
    fw = bytes(V.Elf2K(P1.CV.CF(sectors=N), keys=b'').c.M[0:0x2F00])
    bounce = build.stl_of(open(os.path.join(HERE, '..', 'APPLICATIONS', 'Bounce.lst')).read())

    def card(cfg=True, login=True):
        def go(m):
            os.makedirs(m + '/BIN/SYSTEM'); os.makedirs(m + '/G')
            if cfg: os.makedirs(m + '/CFG')
            for n in list(sysf):
                if n[:-4] in NEEDS or n[:2] == 'LC' and n[-3:] == 'OVL':
                    if n == 'LOGIN.PRG' and not login: continue
                    if os.path.exists(m + '/' + n): os.remove(m + '/' + n)
                    d = '/BIN/SYSTEM/' if n[:-4] in ('LOGIN', 'LOGOUT', 'PASSWD', 'LC') else '/BIN/'
                    open(m + d + n, 'wb').write(sysf[n])
            open(m + '/STELLAR.BIN', 'wb').write(fw); open(m + '/G/BOUNCE.STL', 'wb').write(bounce)
            open(m + '/OUT.SH', 'wb').write(b'ECHO one\r\nLOGOUT\r\nECHO two\r\n')
        return P2.mac(base, go)[0]
    c0 = card()

    # one card, step by step: no password, then "Elf2000"
    first = [(P, 'LOGOUT\r'), (P, 'LOGIN\r'), (P, 'PASSWD -s\r'), (P, 'PASSWD -r\r'), (P, 'PASSWD -z\r'), (P, 'PASSWD -t 100\r'), (P, 'PASSWD -w 256\r'), (P, 'PASSWD -x\r'),
             (P, 'PASSWD\r'), (NEW, 'abc\r'), (NEW, 'abcd\r'), (AGAIN, 'abce\r'), (P, 'PASSWD\r'), (NEW, '\r'),
             (P, 'PASSWD\r'), (NEW, 'zz\x1b'), ('@1', 'Elg\x7ff20001\x08\r'), (AGAIN, 'Elf2000\r'), (P, 'PASSWD -s\r'), (P, '')]
    t1, i1, r1, s1, _ = drive(c0, first)
    if v: print(t1)
    e = ['stuck at %r: %r' % (s1, t1[-300:])] if s1 else []
    if t1.count('Password: '): e.append('asked with none set')
    for w, n in (('No password is set, so there is no login: PASSWD sets one.', 1), ('No password is set: PASSWD sets one.', 3), ('PASSWD         set or change', 4)):
        if t1.count(w) != n: e.append('%d x %r, not %d' % (t1.count(w), w, n))
    report('no password: LTOS starts as ever; LOGOUT, LOGIN, -s and -r say so; usage for what is not an option', e)
    e = [w for w in ('Too short', 'Those two are not the same.\nNothing changed.', 'The password is set.', 'A password is set. Changed:  2026-', 'Last login:                  never\n', '5 wrong tries, then a wait of 60 seconds. After a STELLAR app: not asked.',
                     ) if w not in t1]
    line, rec = record(i1)
    if line != b'LOGIN\0': e.append('boot sector %r' % line)
    if bootsum(i1) != 0x60: e.append('the boot check gives $%02X' % bootsum(i1))
    if rec[64:68] != b'PW1\0' or rec[76:84] != xtea('Elf2000', rec[68:76]): e.append('the record: %s' % rec[64:100].hex())
    if b'Elf2000' in i1 or 'Elf2000' in t1: e.append('the password itself is on the card or the screen')
    if s1: report('PASSWD', e); return False
    seen = []
    P2.mac(i1, lambda m: seen.append((os.stat(m + '/CFG/PASSWD.CFG').st_flags, open(m + '/CFG/PASSWD.CFG', 'rb').read())))
    if seen[0][1] != rec or not seen[0][0] & 0x8000 or not seen[0][0] & 2: e.append('PASSWD.CFG: flags $%X, the same %s' % (seen[0][0], seen[0][1] == rec))
    if r1: e.append('fsck %r' % r1)
    report('PASSWD: too short, two that differ, Enter: nothing changed; Backspace and Esc; the hash = Python\'s; hidden, protected; boot check $60', e)

    A = [(PW, '\x03\x1b[A'), ('@1', '\r'), (PW, 'elf2000\r'), (PW, '\x03\x03Elf2000\r'), (P, 'CD G\r'), ('LTOS /G> ', 'LOGOUT\r'), (PW, 'Elf2000\r'), (P, 'OUT\r'), (PW, 'Elf2000\r'),
         (P, 'LOGIN > F\r'), (PW, 'Elf2000\r'), (P, 'PASSWD\r'), (NOW, 'wrong\r'), (P, 'PASSWD\r'), (NOW, 'Elf2000\r'), (NEW, '16 characters ok'), ('@2', '\r'), (AGAIN, '16 characters ok\r'),
         (P, 'LOGOUT\r'), (PW, 'Elf2000\r'), (PW, '16 characters ok\r'), (P, 'PASSWD -l\r'), (P, 'PASSWD -l > LOG.TXT\r'), (P, '')]
    B = [(PW, 'Elf2000\r'), (P, 'PASSWD -t 3\r'), (NOW, 'Elf2000\r'), (P, 'PASSWD -w 20\r'), (NOW, 'Elf2000\r'), (P, ''), ('@reset', ''),
         (PW, 'a\r'), ('Wrong', ''), ('@reset', ''), (PW, 'b\r'), ('Wrong', ''), (PW, 'c\r'), ('Locked for 20 seconds.', 'Elf2000\r'), ('@5', ''), ('@power', ''),
         ('Locked for 20 seconds.', ''), (PW, 'Elf2000\r'), (P, 'PASSWD -r\r'), (NOW, 'no\r'), (P, 'PASSWD -r\r'), (NOW, 'Elf2000\r'), (P, ''), ('@reset', ''), (P, 'PASSWD -s\r'),
         (P, 'PASSWD\r'), (NEW, 'four\r'), (AGAIN, 'four\r'), (P, 'LOGOUT\r'), (PW, 'four\r'), (P, 'PASSWD -s\r'), (P, '')]
    C = [(PW, 'Elf2000\r'), (P, 'STELLAR /G/BOUNCE.STL\r'), ('@8', '\x1b'), (P, 'ECHO back\r'), (P, 'PASSWD -x y\r'), (NOW, 'Elf2000\r'), (P, 'STELLAR /G/BOUNCE.STL\r'), ('@8', '\x1b'),
         (PW, 'Elf2000\r'), (P, 'PASSWD -x N\r'), (NOW, 'Elf2000\r'), (P, ''), ('@reset', ''), (PW, 'Elf2000\r'), (P, '')]
    D = [(PW, 'Elf2000\r'), (P, 'CD /G\r'), ('LTOS /G> ', 'LC\r'), ('@6', '\x1b[B'), ('@2', '\r'), ('@12', '\x1b'), ('BOUNCE', ''), ('@8', ''), ('@reset', ''), (PW, 'Elf2000\r'), (P, '')]
    gone = bytearray(i1); lba = int.from_bytes(i1[0x3B:0x3F], 'big'); gone[lba * 512:lba * 512 + 512] = b'x' * 512
    def rm(m):
        os.chflags(m + '/CFG/PASSWD.CFG', 0); os.remove(m + '/CFG/PASSWD.CFG')
    noname = P2.mac(i1, rm)[0]
    G = [('not on the card as PASSWD left it', '\x03\r\rDIR\r'), ('@3', '')]
    H = [(PW, 'Elf2000\r'), (P, '')]
    X = [(P, 'PASSWD\r'), (NEW, 'four\r'), (AGAIN, 'four\r'), (P, 'PASSWD -s\r'), (P, '')]
    Y = [(P, 'PASSWD\r'), (P, '')]
    def inst(key):
        cfx = P1.CV.CF(sectors=N); P1.load_image(cfx, i1); _, ek, st = P1.installed(mem, N, key, cf=cfx); return ek.text(), V.image(cfx, N)
    t0 = time.time()
    with ThreadPoolExecutor(4) as ex:
        js = [ex.submit(drive, i, s) for i, s in ((i1, A), (i1, B), (i1, C), (i1, D), (bytes(gone), G), (noname, H), (card(cfg=False), X), (card(login=False), Y))]
        ju, jl = ex.submit(inst, b'U'), ex.submit(inst, b'L')
        R = [j.result() for j in js]; (tu, iu), (tl, il) = ju.result(), jl.result()
    print('(%.0f s on the Mac)' % (time.time() - t0))
    if v: [print('=' * 30, k, '\n', r[0]) for k, r in zip('ABCDGHXY', R)]; print(tu, tl)
    st = lambda r: ['stuck at %r: %r' % (r[3], r[0][-400:])] if r[3] else []
    fs = lambda r: ['fsck %r' % r[2]] if r[2] else []

    t, img, _, _, at = R[0]; e = st(R[0]) + fs(R[0])
    if not e:
        need = ['Wrong password.\n', 'Last login: 2026-', '1 wrong try since then.', 'Logged out.', 'one\n', 'Wrong password. Nothing changed.', 'The password is changed.', '  login, wrong tries before it: 1\n', '  logout\n']
        e += ['no %r' % w for w in need if w not in t] + ['%r shown' % w for w in ('two\n', 'elf2000', 'Elf2000', '16 char' if '16 characters ok' in t else '\0') if w in t]
        if record(img)[1][76:84] != xtea('16 characters ok', record(img)[1][68:76]): e.append('the 16-character hash')
        got = []; P2.mac(img, lambda m: got.append((open(m + '/LOG.TXT', 'rb').read().decode() if os.path.exists(m + '/LOG.TXT') else None, os.path.exists(m + '/F') and os.path.getsize(m + '/F'))))
        said = t.split('PASSWD -l\n')[1].split(P)[0]
        if (got[0][0] or '').replace('\r', '') != said: e.append('-l > LOG.TXT: %r, the screen %r' % (got[0][0], said))
        if [l.split('  ')[1].split(',')[0] for l in said.strip().split('\n')] != ['login', 'logout', 'login', 'logout', 'login', 'login', 'logout', 'login']: e.append('the log %r' % said)
        if got[0][1]: e.append('LOGIN > F: %r bytes in F' % got[0][1])
    report('asked at a start; Ctrl-C, an arrow, Enter get nowhere; LOGOUT from a folder and a script; changed (16 characters); the log, and > a file', e)
    t, img, _, _, at = R[1]; e = st(R[1]) + fs(R[1])
    if not e:
        k = [i for i, s in enumerate([s for s in B if s[0][0] != '@']) if s[0].startswith('Locked')]     # (at: since the last reset, both here)
        e += ['no %r' % w for w in ('3 wrong tries, then a wait of 20 seconds', 'Last login:                  2026-', '3 wrong tries since then.', 'The password is off', 'Wrong password. Nothing changed.') if w not in t]
        wait = (at[k[1] + 1] - at[k[1]]) / 375000
        if not 18 < wait < 23: e.append('the lock after power off and on: %.1f s, not 20' % wait)
        if not t.rstrip().endswith('3 wrong tries, then a wait of 20 seconds. After a STELLAR app: not asked.\n' + P.rstrip()): e.append('a new password after -r did not keep the settings: %r' % t[-200:])
    report('-t 3 -w 20: a try counts though reset at once; the third locks; power off does not end the lock; -r; the settings kept for the next', e)
    t = R[2][0]; e = st(R[2]) + fs(R[2])
    if t.count(PW) != 3 + 0: e.append('asked %d times, not 3' % t.count(PW))
    if 'back\n' not in t or 'asked too.' not in t: e.append(t[-300:])
    report('a STELLAR app\'s end: not asked, asked with -x y; a reset asks', e)
    t = R[3][0]; e = st(R[3]) + fs(R[3])
    if t.count(PW) != 2: e.append('asked %d times, not 2' % t.count(PW))
    report('LC runs an app: LC back with no asking; a reset after it: asked, then the prompt', e)
    e = st(R[4]) + (['it went on: %r' % R[4][0][-200:]] if P in R[4][0] else [])
    report('the record overwritten: says so and stops', e)
    report('PASSWD.CFG deleted (its sector still there): asked all the same', st(R[5]))
    e = st(R[6]) + fs(R[6])
    report('no /CFG folder: %s' % ('made or said' if not e else ''), e + ([] if 'There is no /CFG folder' in R[6][0] or 'A password is set.' in R[6][0] else [R[6][0][-300:]]))
    e = st(R[7]) + ([] if 'LOGIN.PRG is not in /BIN' in R[7][0] and R[7][1][0x35:0x3F] == bytes(10) else [R[7][0][-300:]])
    report('no LOGIN.PRG: PASSWD sets nothing', e)
    e = [] if iu[0x35:0x40] == i1[0x35:0x40] and bootsum(iu) == 0x60 else ['U: %s, check $%02X' % (iu[0x35:0x41].hex(), bootsum(iu)), tu[-300:]]
    if il[0x35:0x40] != bytes(11) or bootsum(il) != 0x60 or 'The login password is off' not in tl: e += ['L: %s, check $%02X' % (il[0x35:0x41].hex(), bootsum(il)), tl[-300:]]
    if il[512:] != i1[512:]: e.append('L changed more than the boot sector')
    tz = drive(il, [(P, 'ECHO in\r'), (P, '')])
    e += st(tz) + (['still asked'] if PW in tz[0] else [])
    report('INSTALL: U keeps the login; L takes it off, nothing else on the card changed, and LTOS starts at its prompt', e)
    print('\nLOGIN, PASSWD, LOGOUT: %s' % ('ALL PASS' if ok else 'FAIL'))
    return ok


if __name__ == '__main__':
    sys.exit(0 if main() else 1)
