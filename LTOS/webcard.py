# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""webcard.py - for tests: LTOS on a card with every system file in its place (layout.txt), and commands typed on it in the web
Elf2K (webrun.cjs). Written straight into the image, nothing mounted: a second or two for dozens of commands. The card
is made once for a build and kept in out/tests.

    import webcard as W
    got, after = W.run({'/A.TXT': b'...'}, ['DIR', 'CAT A.TXT'], prgs=['cat'])     got['DIR']: its lines; after.read('/B.TXT')
"""
import glob, hashlib, json, os, re, subprocess, sys, tempfile
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path[:0] = [HERE, os.path.join(HERE, '..', 'tools')]
import build, cardsync, verify_phase0 as V, verify_phase1 as P1
NODE = (sorted(glob.glob(os.path.expanduser('~/.nvm/versions/node/*/bin/node'))) or ['node'])[-1]
N = 16384


def where():
    """layout.txt: {'CAT.PRG': '/BIN', ...}"""
    w, d = {}, None
    for l in open(os.path.join(HERE, 'layout.txt')):
        if l.startswith('#') or not l.strip(): continue
        m = re.match(r'(/\S*): (.*)', l)
        if m: d, l = m.groups()
        for n in l.split(): w[n] = d
    return w


def name(n): n = n.decode() if isinstance(n, bytes) else n; return n[:8].strip() + ('.' + n[8:].strip() if n[8:].strip() else '')


class Card:
    def __init__(s, path):
        s.path = path; s.im = cardsync.Image(path, check=False); cardsync.run(s.im.open(lambda *a: None))
        s.tree = cardsync.run(s.im.walk(lambda *a: None))
    def write(s, files):
        dirs = set()
        for f in files:
            d = os.path.dirname(f)
            while d not in ('/', ''): dirs.add(d); d = os.path.dirname(d)
        cardsync.run(s.im.write(sorted(dirs), list(files.items()), lambda *a: None))
        for o in vars(s.im).values():
            if hasattr(o, 'flush'): o.flush()
    def remove(s, f):
        """A file of the root folder taken off"""
        a, _, b = f.lstrip('/').partition('.'); d = open(s.path, 'r+b'); t = d.read(); n = (a.ljust(8) + b.ljust(3)).encode(); at = t.find(n)
        while at % 32: at = t.find(n, at + 1)
        assert at > 0; d.seek(at); d.write(b'\xe5'); d.close()
    def read(s, f):
        try: return cardsync.run(s.im.get(f, lambda *a: None))
        except Exception: return None


_base = None


def base():
    """-> the image file of a card as a fresh install leaves it"""
    global _base
    if _base and os.path.exists(_base): return _base
    kimg, _ = build.kernel(); mem, _, _ = build.build(kimg); w = where()
    files = {w.get(name(n), '').rstrip('/') + '/' + name(n): b for n, b in build.system_files()}
    key = hashlib.sha256(bytes(kimg) + repr(sorted(files.items())).encode()).hexdigest()[:16]
    d = os.path.join(HERE, 'out', 'tests'); os.makedirs(d, exist_ok=True); p = os.path.join(d, 'web-%s.img' % key)
    if not os.path.exists(p):
        cf, _, _ = P1.installed(mem, N); t = '%s.%d' % (p, os.getpid())
        open(t, 'wb').write(V.image(cf, N)); Card(t).write(files); os.replace(t, p)
        for f in glob.glob(os.path.join(d, 'web-*.img')):       # (a build before this one's)
            if f != p: os.remove(f)
    _base = p; return p


def run(files, cmds, env={}, remove=()):
    """These files added to the card (remove: files taken off its root), these commands typed -> ({command: its lines}, the card afterwards)"""
    t = tempfile.mkdtemp(); a, b = os.path.join(t, 'a.img'), os.path.join(t, 'b.img')
    open(a, 'wb').write(open(base(), 'rb').read())
    if files: Card(a).write(files)
    for f in remove: Card(a).remove(f)
    r = subprocess.run([NODE, os.path.join(HERE, 'webrun.cjs'), a, b], input=json.dumps(cmds), capture_output=True, text=True, env=dict(os.environ, **env))
    if r.returncode: raise RuntimeError(r.stderr[-2000:])
    got = json.loads(r.stdout)
    if '_stuck' in got: raise RuntimeError('stuck at %r: %r' % (got['_stuck'], got.get(got['_stuck'])))
    return got, Card(b)


def steps(files, st, env={}, img=None):
    """Keys typed by websteps.cjs: [(what to wait for, keys), ...] ('@0.3': 0.3 s) -> (all that was shown, the card afterwards)"""
    t = tempfile.mkdtemp(); a, b = os.path.join(t, 'a.img'), os.path.join(t, 'b.img')
    open(a, 'wb').write(open(img or base(), 'rb').read())
    if files: Card(a).write(files)
    r = subprocess.run([NODE, os.path.join(HERE, 'websteps.cjs'), a, b], input=json.dumps([list(x) for x in st]), capture_output=True, text=True, env=dict(os.environ, **env))
    if r.returncode: raise RuntimeError(r.stderr[-2000:])
    got = steps.got = json.loads(r.stdout)
    if got['stuck']: raise RuntimeError('waited for %r: %r' % (got['stuck'], got['text'][-600:]))
    return got['text'], Card(b)


class Screen:
    """The terminal, 24 x 80: .text() its rows, .rev() the parts in reverse video [(row, column, text)], .row .col the cursor (from 1)"""
    def __init__(s, t=''):
        s.c = [[(' ', 0)] * 80 for _ in range(24)]; s.row = s.col = 1; s.r = 0; s.hid = 0; s.feed(t)
    def feed(s, t):
        for m in re.finditer(r'\x1b\[([?\d;]*)([A-Za-z])|(.)', t, re.S):
            a, f, ch = m.groups()
            if ch is None:
                n = [int(x or 0) for x in a.lstrip('?').split(';')]
                if f == 'H': s.row, s.col = max(n[0], 1), max((n + [1])[1], 1)
                elif f == 'J': s.c = [[(' ', 0)] * 80 for _ in range(24)]
                elif f == 'K': s.c[s.row - 1][s.col - 1:] = [(' ', 0)] * (81 - s.col)
                elif f == 'C': s.col = min(80, s.col + max(n[0], 1))
                elif f == 'D': s.col = max(1, s.col - max(n[0], 1))
                elif f == 'm': s.r = int(n[0] == 7)
                elif f in 'hl' and n[0] == 25: s.hid = int(f == 'l')
                else: raise ValueError(repr(m.group()))
            elif ch == '\r': s.col = 1
            elif ch == '\b': s.col = max(1, s.col - 1)
            elif ch == '\n':
                if s.row < 24: s.row += 1
                else: s.c = s.c[1:] + [[(' ', 0)] * 80]
            elif ch >= ' ':
                if s.col > 80: s.feed('\r\n')
                s.c[s.row - 1][s.col - 1] = (ch, s.r); s.col += 1
    def text(s): return [''.join(c for c, _ in r).rstrip() for r in s.c]
    def rev(s): return [(y + 1, m.start() + 1, ''.join(c for c, _ in r[m.start():m.end()])) for y, r in enumerate(s.c) for m in re.finditer('1+', ''.join(str(b) for _, b in r))]


def lines(*l): return ('\r\n'.join(l) + '\r\n').encode('latin-1')


class Report:
    def __init__(s, title): s.title = title; s.bad = 0
    def __call__(s, label, good, got=''):
        print('  %-62s %s' % (label, 'OK' if good else 'FAIL %r' % (got,))); s.bad += not good
    def end(s):
        print('%s: %s' % (s.title, 'ALL PASS' if not s.bad else '%d FAILED' % s.bad)); return not s.bad
