#!/usr/bin/env python3
# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""tools/elf2kterm.py - elf2k-term: a terminal for the Elf2K, in Terminal on the Mac (instead of Serial), that
also does jobs LTOS asks of it: PRINT, PUT, GET, BACKUP and SYNC typed at the LTOS prompt.

    elf2k-term                the Elf2K's serial port, 19200 8N1 (Ctrl-] leaves, back to the Mac)
    elf2k-term --port DEV     another port

Everything goes both ways as in any terminal (a VT100: LTOS's editors and games work as in Serial). What LTOS's
PRINT ... programs send is an APC - ESC _ LTOS;NAME;words ESC \\ - which a terminal never shows; elf2k-term sees
it, answers (hostq.inc), and does the job:
  PRINT name           XFER -S fetches it; printed with ltprint (its margin, the printer's paper)
  PUT name [mac]       XFER -S: into ~/Documents/Elf2K (or mac: a name, a folder, a full path)
  GET mac [name]       XFER -R: the Mac's file (here, where elf2k-term started, or ~/Documents/Elf2K) onto the card;
                       a name with spaces as it is, or in quotes: GET my notes.txt NOTES.TXT, GET "my notes.txt"
  BACKUP [folder]      the whole card into ~/Elf2K-backups/card-DATE (cardfiles.py's backup)
  SYNC [STATUS]        elf2k-sync (macsync.py) - asked here, in the terminal
LTOS comes back in the folder it was in. Keys typed while a job runs wait (a job's own questions take them).
"""
import datetime, json, os, re, select, shlex, sys, time
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE); sys.path.insert(0, os.path.join(HERE, '..', 'LTOS'))
import cardfiles as CF, cardsync as CS, macsync as MS, ltprint as LP
from ltcp import NAME83, short_for
E = CF.E

ACK, NAK = b'\x06', b'\x15'
DOCS = os.path.expanduser('~/Documents/Elf2K')
BACKUPS = os.path.expanduser('~/Elf2K-backups')
PROMPT_RE = re.compile(rb'(?:^|\n)LTOS( /[^\r\n>]*)?> $')
START = os.getcwd()


class APC:
    """The Elf2K's output -> what the screen gets, and LTOS's requests (taken out). An APC not LTOS's: dropped, as a
    VT100 would. A piece that may be the start of one waits for the next."""
    def __init__(s): s.buf = b''
    def feed(s, data):
        s.buf += data; show, reqs = b'', []
        while True:
            i = s.buf.find(b'\x1b_')
            if i < 0:
                cut = len(s.buf) - (1 if s.buf.endswith(b'\x1b') else 0)
                show += s.buf[:cut]; s.buf = s.buf[cut:]; return show, reqs
            show += s.buf[:i]
            j = s.buf.find(b'\x1b\\', i + 2)
            if j < 0:
                if len(s.buf) - i > 600: show += s.buf[i:]; s.buf = b''    # (not an APC after all)
                else: s.buf = s.buf[i:]
                return show, reqs
            body = s.buf[i + 2:j].decode('latin1'); s.buf = s.buf[j + 2:]
            if body.startswith('LTOS;'):
                name, _, words = body[5:].partition(';')
                reqs.append((name.upper(), words.strip()))


# ---------------------------------------------------------------------------------------------------- the jobs
def until(pats, quiet=20.0, most=600.0):
    """To one of pats, or LTOS's prompt (any folder): -> (the bytes, True if it was the prompt)."""
    got, t0 = b'', time.time()
    while time.time() - t0 < most:
        d = yield ('recv', 1, quiet)
        if not d: break
        got += d
        if any(got.endswith(p) for p in pats): return got, False
        if got.endswith(b'> ') and PROMPT_RE.search(got): return got, True
    return got, False


def answer(line):
    """ACK, then the line for the program to run - a character at a time, each echoed - and CR."""
    yield ('send', ACK)
    for ch in (line + '\r').encode('latin1'):
        yield ('send', bytes([ch]))
        yield ('recv', 1, 4.0)


def text(b): return b.decode('latin1')


def refuse(show):
    """NAK: the program ends (exit status 1); its prompt shown."""
    yield ('send', NAK)
    got, _ = yield from until([], 10.0)
    show(got)


def folder_of(prompt):
    m = PROMPT_RE.search(prompt)
    return (m.group(1) or b' /')[1:].decode('latin1') if m else '/'


def mac_file(src):
    """A Mac name as GET gives it -> (the file found or None, the places looked)."""
    src = os.path.expanduser(src)
    cands = [src] if os.path.isabs(src) else [os.path.join(START, src), os.path.join(DOCS, src)]
    hit = [c for c in cands if os.path.isfile(c)]
    return (hit[0] if hit else None), cands


def get_names(words):
    """GET's words -> (the Mac name, the card name or None, the Mac file found or None, the places looked).
    A Mac name may have spaces: in quotes ("my notes.txt", 'my notes.txt'), with a backslash (my\\ notes.txt), or as
    it is - then the whole line is the Mac name if there is such a file, else all but its last word (that word
    the card name)."""
    words = words.strip()
    if any(q in words for q in '"\'\\'):
        try:
            w = shlex.split(words)
            if w:
                hit, cands = mac_file(w[0])
                return w[0], (w[1] if len(w) > 1 else None), hit, cands
        except ValueError: pass                      # (a quote not closed: taken as it is)
    hit, cands = mac_file(words)
    if hit: return words, None, hit, cands
    if ' ' in words:
        head, last = words.rsplit(' ', 1)
        h2, c2 = mac_file(head.strip())
        if h2: return head.strip(), last, h2, c2
    first = words.split()[0] if words.split() else words
    hit, cands = mac_file(first)
    rest = words.split()[1:]
    return first, (rest[0] if rest else None), hit, cands


def job(name, words, say, ask, show, key):
    """One request (a generator: the Elf2K's steps). say: a line for the screen; show: LTOS's own text, as it came;
    ask(question, choices, default); key(): a key from the keyboard. -> a short result (for the tests)."""
    w = words.split()
    if name == 'CPU':                                  # (an emulator's command: web/js/ltos-host.js answers it)
        say('CPU: this is the real Elf2K - its 1802 runs at the crystal\'s 3 MHz, so there is no speed to set.')
        say('     CPU slows the web Elf2K (the LTOS page) or elf2k on the Mac.')
        yield from refuse(show); return 'cpu'
    usage = {'PRINT': 'PRINT name', 'PUT': 'PUT name [macname]', 'GET': 'GET macfile [name]'}
    if name in usage and not w:
        say('Usage: ' + usage[name]); yield from refuse(show); return 'usage'

    if name in ('PRINT', 'PUT'):
        card = w[0]
        if name == 'PUT':
            mac = os.path.expanduser(w[1]) if len(w) > 1 else DOCS
            if len(w) > 1 and not os.path.isabs(mac): mac = os.path.join(DOCS, mac)
            if os.path.isdir(mac) or mac.endswith('/'): mac = os.path.join(mac, card.rsplit('/', 1)[-1].upper())
            if not os.path.isdir(os.path.dirname(mac)): say('** no Mac folder ' + os.path.dirname(mac)); yield from refuse(show); return 'nofolder'
        yield from answer('XFER -S ' + card)
        got, at_prompt = yield from until([b'Ctrl-C stops.\r\n'])
        show(got)
        if at_prompt or not got.endswith(b'Ctrl-C stops.\r\n'): return 'refused'
        data = yield from E.xpull(say)
        got, _ = yield from until([], 10.0)
        if data is None: say('** not fetched'); show(got); return 'failed'
        if name == 'PUT':
            open(mac, 'wb').write(data)
            say('-> %s (%d bytes) on the Mac' % (mac, len(data)))
        else:
            if b'\0' in data.split(b'\x1a')[0]: say('** %s is not a text file: not printed' % card); show(got); return 'binary'
            pdf, what = LP.make(card, data, copy=False)
            why = LP.lp(card, pdf) if not os.environ.get('ELF2KTERM_NOPRINT') else None
            say(('** ' + why) if why else 'Printing %s on the Mac (%s)' % (card, what))
        show(got)
        return data

    if name == 'GET':
        src, card, hit, cands = get_names(words)
        if not hit:
            say('** no Mac file %s (looked in %s)' % (src, ', '.join(os.path.dirname(c) for c in cands))); yield from refuse(show); return 'nofile'
        made = ''
        if not card:
            card = os.path.basename(hit).upper()
            if not NAME83.match(card) and NAME83.match(short_for(os.path.basename(hit)) or '-'):
                card = short_for(os.path.basename(hit)); made = ' as ' + card      # (my notes.txt -> MYNOTES.TXT)
        hit = [hit]
        if not NAME83.match(card.rsplit('/', 1)[-1].upper()):
            say('** %s is not an LTOS name (8 letters, a dot, 3): GET %s NEWNAME.TXT' % (card, shlex.quote(src))); yield from refuse(show); return 'name'
        data = open(hit[0], 'rb').read()
        yield from answer('XFER -R ' + card)
        while True:
            got, at_prompt = yield from until([b'Ctrl-C stops.\r\n', b'(Y/N) '])
            show(got)
            if not got.endswith(b'(Y/N) '): break
            k = key(); yield ('send', k)                       # its question: the user's answer
        if at_prompt or not got.endswith(b'Ctrl-C stops.\r\n'): return 'refused'
        ok = yield from E.xput(data, say)
        got, _ = yield from until([], 10.0)
        say(('<- %s (%d bytes) from the Mac%s' % (hit[0], len(data), made)) if ok else '** not copied')
        show(got)
        return 'ok' if ok else 'failed'

    if name not in ('BACKUP', 'SYNC'):
        say('** elf2k-term does not know %s' % name); yield from refuse(show); return 'unknown'
    # BACKUP, SYNC: the program ends; the card driven from the prompt as the card tool does; back to the folder
    yield from answer('')
    got, at_prompt = yield from until([], 10.0)
    if not at_prompt: show(got); say('** LTOS did not come back to its prompt'); return 'lost'
    where = folder_of(got)
    if name == 'BACKUP':
        folder = os.path.expanduser(w[0]) if w else os.path.join(BACKUPS, 'card-' + datetime.datetime.now().strftime('%Y-%m-%d-%H%M'))
        t0 = time.time()
        man, datas = yield from CF.backup_session(say, cr=True)
        out = None
        if man is not None:
            CF.save_backup(folder, man, datas)
            say('Backed up %d files (%d bytes) to %s in %d s%s' % (len(datas), sum(map(len, datas.values())), folder,
                time.time() - t0, ('; NOT read: ' + ', '.join(man['not_read'])) if man['not_read'] else ''))
            out = folder
    else:
        mode = 'status' if w and w[0].upper() == 'STATUS' else 'sync'
        out = None
        if MS.mac_running(): say("** the Mac's LTOS (elf2k, lt ...) is running: close it first")
        else:
            rec = os.path.join(MS.MAC, 'macsync.json')
            state = json.load(open(rec)) if os.path.exists(rec) else {}
            out = yield from MS.session(CS.Serial(), CS.Image(os.path.join(MS.MAC, 'card.img'), check=False), state, say, mode, ask)
            if out is not None and mode != 'status':
                tmp = rec + '.tmp'; json.dump(state, open(tmp, 'w'), indent=1, sort_keys=True); os.replace(tmp, rec)
                say('Done: %d to the Mac, %d to the Elf2K, %d deleted, %d left as they were%s' % (
                    len(out['to_img']), len(out['to_elf']), len(out['deleted']), len(out['left']),
                    ('\n** FAILED: ' + ', '.join(out['failed'])) if out['failed'] else ''))
    yield ('send', b'\r')                                       # LTOS's prompt again (in its folder)
    got, _ = yield from until([], 10.0)
    if where != '/':
        yield from CF.typed('CD ' + where)
        got, _ = yield from until([], 10.0)
    show(got[got.rfind(b'\n') + 1:] if b'\n' in got else got)
    return out


# ---------------------------------------------------------------------------------------------------- the terminal
def main(argv):
    if '-h' in argv or '--help' in argv: print(__doc__.split('\n', 2)[2].rstrip()); return 0
    if '--port' in argv: E.DEV = argv[argv.index('--port') + 1]
    import termios, tty
    try: fd = E.open_port()
    except OSError as e:
        print('elf2k-term: the serial port is busy or not there (%s). Quit Serial first.' % e); return 1
    out = sys.stdout.buffer
    def put(b): out.write(b); out.flush()
    def say(s): put(('\r\n' + s.replace('\n', '\r\n')).encode('latin1', 'replace') + b'\r\n')
    def show(b): put(b)
    def key():
        while True:
            k = os.read(0, 1)
            if k: return k
    def ask(q, choices, default):
        put(('\r\n' + q).encode('latin1'))
        line = b''
        while True:
            k = key()
            if k in (b'\r', b'\n'): break
            if k in (b'\x7f', b'\x08'):
                if line: line = line[:-1]; put(b'\x08 \x08')
                continue
            line += k; put(k)
        put(b'\r\n')
        c = (line.decode('latin1').strip().lower() or default)[:1]
        return c if c in choices else default

    def drive(gen):
        """A job's steps on the port (as cardsync's Port.run)."""
        try: req = next(gen)
        except StopIteration as e: return e.value
        while True:
            val = None
            if req[0] == 'send': E.writeall(fd, req[1])
            else:
                n, q = req[1], req[2]; val = b''; last = time.time()
                while len(val) < n and time.time() - last < q:
                    r, _, _ = select.select([fd], [], [], 0.02)
                    if r:
                        try: d = os.read(fd, n - len(val))
                        except BlockingIOError: d = b''
                        if d: val += d; last = time.time()
            try: req = gen.send(val)
            except StopIteration as e: return e.value

    old = termios.tcgetattr(0) if os.isatty(0) else None
    if old: tty.setraw(0)
    put(b'elf2k-term on %s - Ctrl-] leaves. PRINT PUT GET BACKUP SYNC at the LTOS prompt are done here.\r\n' % E.DEV.encode())
    apc = APC()
    try:
        while True:
            r, _, _ = select.select([0, fd], [], [])
            if 0 in r:
                d = os.read(0, 256)
                if not d or b'\x1d' in d: break
                k = bytearray(); i = 0
                while i < len(d):
                    c = d[i]
                    if c == 0x7F: k.append(0x08)                       # the Mac's Backspace is DEL; LTOS's is BS
                    elif c == 0x1B and i + 2 < len(d) and d[i + 1] == 0x4F and 0x41 <= d[i + 2] <= 0x48:   # arrows: ESC O A -> ESC [ A
                        k += bytes([0x1B, 0x5B, d[i + 2]]); i += 2
                    else: k.append(c)
                    i += 1
                if 0x1B in k:                       # an arrow's ESC [ A a byte at a time: back to back, LTPLAN and others miss some
                    for b in k: E.writeall(fd, bytes([b])); time.sleep(0.005)
                else: E.writeall(fd, bytes(k))
            if fd in r:
                try: d = os.read(fd, 4096)
                except BlockingIOError: d = b''
                shown, reqs = apc.feed(d)
                if shown: put(shown)
                for name, words in reqs:
                    try: drive(job(name, words, say, ask, show, key))
                    except Exception as e: say('** %s: %s' % (name, e))
    finally:
        if old: termios.tcsetattr(0, termios.TCSADRAIN, old)
        os.close(fd)
        print()
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
