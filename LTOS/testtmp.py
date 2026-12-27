# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""testtmp.py - the tests' temporary files and mounted card images, put away however a test ends.

  * each process that imports this has one folder, ltostest-..., in the Mac's temporary folder. In a test (verify_X.py
    or X_verify.py) everything made with tempfile goes into it;
  * at the end (passed, failed, Ctrl-C or told to stop) its card images are ejected and the folder is deleted;
  * a killed test cannot do that, so the next one to start does it instead. A test's folder is locked while it runs:
    one that is in use is never touched.

    with testtmp.card(img) as c:      the card image as a disk: c.disk, c.path (the image), c.dir (a folder for it)
"""
import atexit, contextlib, fcntl, os, re, shutil, signal, subprocess, sys, tempfile, threading, time
PRE = 'ltostest-'
BASE = os.path.realpath(tempfile.gettempdir())
WORK = None
_lock = _pid = None


def attached(folder):
    """The disks whose image files are in this folder: ['/dev/disk5', ...]"""
    r = subprocess.run(['hdiutil', 'info'], capture_output=True, text=True); out = []
    for part in re.split(r'^=+$', r.stdout, flags=re.M):
        p = re.search(r'^image-path\s*:\s*(.*)$', part, re.M); d = re.search(r'^(/dev/disk\d+)\s', part, re.M)
        if p and d and os.path.realpath(p.group(1)).startswith(os.path.realpath(folder) + os.sep): out.append(d.group(1))
    return out


def eject(disk):
    """Eject a disk, trying again while it is busy. -> did it go?"""
    for k in range(10):
        if subprocess.run(['hdiutil', 'detach', disk] + ['-force'] * (k > 0), capture_output=True).returncode == 0: return True
        if not os.path.exists(disk): return True
        time.sleep(0.5)
    return False


def remove(folder):
    """Eject what is attached from this folder, then delete it. A folder with a disk still in it is kept."""
    if sys.platform == 'darwin' and any(f.endswith('.img') for _, _, fs in os.walk(folder) for f in fs):
        if not all([eject(d) for d in attached(folder)]):
            print('testtmp: could not eject a card image in %s' % folder, file=sys.stderr); return False
    shutil.rmtree(folder, ignore_errors=True)
    return not os.path.exists(folder)


def sweep():
    """Put away what killed tests left. -> how many folders"""
    n = 0
    for f in os.listdir(BASE):
        d = os.path.join(BASE, f)
        if not f.startswith(PRE): continue
        try: h = open(os.path.join(d, 'lock'), 'r+')
        except OSError:                                         # (no lock yet: only just made, unless it is old)
            try: old = time.time() - os.path.getmtime(d) > 600
            except OSError: continue
            if old: n += remove(d)
            continue
        with h:
            try: fcntl.flock(h, fcntl.LOCK_EX | fcntl.LOCK_NB)
            except OSError: continue                            # in use
            n += remove(d)
    return n


def _end():
    if os.getpid() != _pid: return                              # (a forked worker: the folder is its parent's)
    for s in (signal.SIGTERM, signal.SIGHUP, signal.SIGINT):    # a second Ctrl-C must not stop the clean-up
        try: signal.signal(s, signal.SIG_IGN)
        except ValueError: pass
    os.chdir(BASE); remove(WORK)


def _stop(sig, frame):
    if os.getpid() != _pid: signal.signal(sig, signal.SIG_DFL); os.kill(os.getpid(), sig); return
    sys.exit(128 + sig)                                         # as an exception, so every finally: runs, then _end


def _start():
    global WORK, _lock, _pid
    sweep()
    WORK = tempfile.mkdtemp(prefix=PRE, dir=BASE); _pid = os.getpid()
    _lock = open(os.path.join(WORK, 'lock.new'), 'w'); fcntl.flock(_lock, fcntl.LOCK_EX)
    os.rename(os.path.join(WORK, 'lock.new'), os.path.join(WORK, 'lock'))
    atexit.register(_end)
    if threading.current_thread() is threading.main_thread():
        for s in (signal.SIGTERM, signal.SIGHUP):
            if signal.getsignal(s) == signal.SIG_DFL: signal.signal(s, _stop)
    if re.match(r'verify_.*\.py$|.*_verify\.py$', os.path.basename(sys.argv[0] if sys.argv else '')):
        tempfile.tempdir = WORK; os.environ['TMPDIR'] = WORK    # (and for the programs it starts)


class Card:
    def __init__(self, img):
        self.dir = tempfile.mkdtemp(dir=WORK); self.path = os.path.join(self.dir, 'card.img'); self.disk = None
        with open(self.path, 'wb') as f: f.write(img)
        r = subprocess.run(['hdiutil', 'attach', '-imagekey', 'diskimage-class=CRawDiskImage', '-nomount', self.path],
                           capture_output=True, text=True)
        self.out = r.stdout
        if r.returncode or not r.stdout.split(): raise RuntimeError('hdiutil attach: ' + r.stderr.strip())
        self.disk = r.stdout.split()[0]

    def eject(self):
        if self.disk and not eject(self.disk): raise RuntimeError('could not eject %s (%s)' % (self.disk, self.path))
        self.disk = None


@contextlib.contextmanager
def card(img):
    c = Card(img)
    try: yield c
    finally:
        c.eject(); shutil.rmtree(c.dir, ignore_errors=True)


_start()
