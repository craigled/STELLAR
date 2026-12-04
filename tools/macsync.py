#!/usr/bin/env python3
# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""tools/macsync.py - keeps the Mac's LTOS card (~/Elf2K-Mac/card.img, the card the elf2k / lt / ltplan ... commands
use) and the Elf2K's own card in step, both ways, over the serial cable.

    python3 tools/macsync.py [status]     what a sync would do; nothing copied
    python3 tools/macsync.py sync         do it (the list shown and asked first)
    python3 tools/macsync.py fresh        the first time: the Mac's documents made the same as the Elf2K's (what that
                                          replaces or takes off the Mac is kept in ~/Elf2K-Mac/set-aside)
    options:
      --card IMAGE   the Mac's card (default ~/Elf2K-Mac/card.img)
      --port PORT    the Elf2K's serial port (as cardsync.py)
      --yes          no questions: what changed on one side is copied; a file changed on both sides is left as it is
                     (nothing is lost) and one deleted on one side is put back from the other
      --force        the record was made with another Elf2K card: use it anyway

Only the documents are synced: the folders /DOCS /PLANS /SRC /BASIC (and every folder inside them), and the files in
the root ending .TXT .CLC .CSV .PLN .RF .SH .SC .BAS .C - except LTOS's own (README.TXT, HELP.TXT, ABOUT.TXT ...).
Programs, /BIN, /MAN, /MUSIC and /BIBLE stay as each card has them.

The record (~/Elf2K-Mac/macsync.json) holds each file's size and date on BOTH cards at the last sync, so:
  changed on one card only       copied to the other
  new on one card                copied to the other
  changed on both                asked: keep the Elf2K's or the Mac's (the other is saved in ~/Elf2K-Mac/set-aside)
  deleted on one card            asked: delete it on the other too (the Elf2K: DELETE, to /TRASH; the Mac: saved in
                                 set-aside first), or put it back
  on both, never synced          the same: noted; different: asked, as "changed on both"
Close the Mac's LTOS (elf2k, ltplan ...) first: it holds the card image open.
"""
import datetime, json, os, re, subprocess, sys, time, zlib
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import cardsync as CS
CF = CS.CF

MAC = os.path.expanduser('~/Elf2K-Mac')
FOLDERS = ('/DOCS', '/PLANS', '/SRC', '/BASIC')
EXTS = ('TXT', 'CLC', 'CSV', 'PLN', 'RF', 'SH', 'SC', 'BAS', 'C')
SYSTEM = {'/README.TXT', '/HELP.TXT', '/ABOUT.TXT', '/LICENSE.TXT', '/RCBASIC.TXT', '/CRON.TAB'}


def is_doc(p):
    up = p.upper()
    if any(up.startswith(f + '/') for f in FOLDERS): return True
    if up.count('/') != 1 or up in SYSTEM: return False
    return '.' in up and up.rsplit('.', 1)[1] in EXTS


def docs_elf(card, say):
    """The Elf2K's documents: the root's own, then each document folder walked -> ({path: (size, date, hidden)}, folders)."""
    files, dirs = {}, set()
    for n, sz, d, h in (yield from CF.listing('/', say)):
        p = CF.join('/', n)
        if sz is None:
            if p.upper() in FOLDERS:
                dirs.add(p); f, ds = yield from card.walk(say, p); files.update(f); dirs |= ds
        elif is_doc(p): files[p] = (sz, d, h)
    return files, dirs


def docs_img(card, say):
    f, ds = yield from card.walk(say)
    return ({p: x for p, x in f.items() if is_doc(p)},
            {d for d in ds if any(d.upper() == x or d.upper().startswith(x + '/') for x in FOLDERS)})


def img_delete(img, path):
    """A file off the image (its clusters freed, its entry marked deleted); written when the image is saved."""
    folder, name = path.rsplit('/', 1)
    o, found = img.entry(folder or '/', name)
    if not found: return
    for c in img.chain(int.from_bytes(img.img[o + 26:o + 28], 'little')): img.setfat(c, 0)
    img.img[o] = 0xE5


def crc(data): return '%08x' % zlib.crc32(data)


def mac_running():
    try: return subprocess.run(['pgrep', '-f', 'elf2kmac.mjs'], capture_output=True).returncode == 0
    except OSError: return False


def plan(E, I, S):
    """-> [(path, action)]: action one of to_img, to_elf, same?, both, gone_img (deleted on the image), gone_elf."""
    out = []
    for p in sorted(set(E) | set(I)):
        e, i, s = E.get(p), I.get(p), S.get(p)
        ec = e and (s is None or list(e[:2]) != s['e'])
        ic = i and (s is None or list(i[:2]) != s['i'])
        if e and i:
            if s is None: out.append((p, 'same?'))
            elif ec and ic: out.append((p, 'both'))
            elif ec: out.append((p, 'to_img'))
            elif ic: out.append((p, 'to_elf'))
        elif e:
            out.append((p, 'to_img' if s is None or ec else 'gone_img'))
        else:
            out.append((p, 'to_elf' if s is None or ic else 'gone_elf'))
    return out


WORDS = {'to_img': 'Elf2K -> Mac', 'to_elf': 'Mac -> Elf2K', 'both': 'changed on BOTH', 'same?': 'on both, never synced',
         'gone_img': 'deleted on the Mac', 'gone_elf': 'deleted on the Elf2K',
         'to_img!': 'Elf2K -> Mac (replaced)', 'drop_img': 'off the Mac (not on the Elf2K)'}


def session(elf, img, state, say, mode='status', ask=None, force=False):
    """The whole sync (a generator: the Elf2K's steps). ask(question, choices, default) -> a choice; None: --yes."""
    name = yield from elf.open(say)
    if name is None: return None
    if (yield from img.open(say)) is None: return None
    say('The Elf2K\'s card: %s' % name)
    if state.get('card') and state['card'] != name and not force:
        say('** The record was made with another card (%s). --force to use it anyway.' % state['card']); return None
    t0 = time.time()
    E, edirs = yield from docs_elf(elf, say)
    I, idirs = yield from docs_img(img, say)
    S = state.setdefault('files', {})
    say('Documents: %d on the Elf2K, %d on the Mac (%.0f s to list)' % (len(E), len(I), time.time() - t0))
    if mode == 'fresh': S.clear()                # (the Mac's documents made the Elf2K's: the old record goes)
    todo = plan(E, I, S)
    # the Mac's file dated anew but its bytes as at the last sync (an LTOS update of the Mac's card writes the
    # samples in /SRC /BASIC again, say): not a change - only the record's date moves on
    redated, kept = [], []
    for p, a in todo:
        s = S.get(p)
        if a in ('to_elf', 'both') and s and s.get('h') and p in I and crc((yield from img.get(p, say))) == s['h']:
            redated.append(p)
            if a == 'both': kept.append((p, 'to_img'))
            continue
        kept.append((p, a))
    todo = kept
    if redated:
        say('%d on the Mac with a new date but the same bytes as at the last sync: not copied' % len(redated))
        if mode != 'status':
            for p in redated: S[p]['i'] = list(I[p][:2])
    if mode != 'status':                         # (a record from before the bytes were kept: filled in, where the
        for p in I:                              #  Mac's file is as the record has it)
            s = S.get(p)
            if s and 'h' not in s and list(I[p][:2]) == s['i']: s['h'] = crc((yield from img.get(p, say)))
    # on both, never synced: the same bytes -> only recorded
    same, changes = [], []
    for p, a in todo:
        if a == 'same?':
            d = yield from elf.get(p, say)
            if d is not None and d == (yield from img.get(p, say)): same.append(p); continue
            a = 'both'
        changes.append((p, a))
    if mode == 'fresh':
        changes = [(p, {'both': 'to_img!', 'to_elf': 'drop_img'}.get(a, a)) for p, a in changes]
    for p, a in changes:
        say('  %-22s %s' % (WORDS[a], p))
    out = {'to_img': [], 'to_elf': [], 'deleted': [], 'left': [], 'failed': [], 'same': same}
    if mode == 'status' or not changes:
        if not changes: say('Nothing to do: the two cards have the same documents.')
        out['plan'] = changes
        if mode != 'status':
            for p in same: S[p] = {'e': list(E[p][:2]), 'i': list(I[p][:2]), 'h': crc((yield from img.get(p, say)))}
            state['card'] = name
        return out
    if ask and ask('Go ahead? (Y/n) ', 'yn', 'y') != 'y': say('Nothing done.'); return None

    aside = os.path.join(MAC, 'set-aside', datetime.datetime.now().strftime('%Y-%m-%d-%H%M%S'))
    def keep(p, data, who):
        q = os.path.join(aside, who, *p.strip('/').split('/')); os.makedirs(os.path.dirname(q), exist_ok=True)
        open(q, 'wb').write(data); say('  saved %s\'s copy of %s in %s' % (who, p, os.path.dirname(q)))

    to_img, to_elf, del_elf, del_img = [], [], [], []
    for p, a in changes:
        if a == 'to_img!':
            keep(p, (yield from img.get(p, say)), 'Mac'); to_img.append(p)
        elif a == 'drop_img': del_img.append(p)
        elif a == 'both':
            c = ask('%s changed on both: keep the E(lf2K)\'s, the M(ac)\'s, or S(kip)? ' % p, 'ems', 's') if ask else 's'
            if c == 'e':
                keep(p, (yield from img.get(p, say)), 'Mac'); to_img.append(p)
            elif c == 'm':
                d = yield from elf.get(p, say)
                if d is not None: keep(p, d, 'Elf2K')
                to_elf.append(p)
            else: out['left'].append(p)
        elif a == 'gone_img':
            c = ask('%s was deleted on the Mac: delete it on the Elf2K too (to /TRASH)? (y/N) ' % p, 'yn', 'n') if ask else 'n'
            (del_elf if c == 'y' else to_img).append(p)
        elif a == 'gone_elf':
            c = ask('%s was deleted on the Elf2K: delete it on the Mac too? (y/N) ' % p, 'yn', 'n') if ask else 'n'
            (del_img if c == 'y' else to_elf).append(p)
        else: (to_img if a == 'to_img' else to_elf).append(p)

    # Elf2K -> Mac (and the Mac's deletions), then the image written in one go
    puts = []
    for p in to_img:
        d = yield from elf.get(p, say)
        if d is None or len(d) != E[p][0]: out['failed'].append(p); say('** %s: not read' % p); continue
        puts.append((p, d))
    for p in del_img:
        keep(p, (yield from img.get(p, say)), 'Mac')
        img_delete(img, p); out['deleted'].append(p + ' (Mac)')
    mk = sorted({'/'.join(p.split('/')[:k]) for p, _ in puts for k in range(2, p.count('/') + 1)} - idirs, key=lambda x: x.count('/'))
    if puts or del_img:
        bad = yield from img.write(mk, puts, say)
        out['failed'] += bad; out['to_img'] = [p for p, _ in puts if p not in bad]
    # Mac -> Elf2K
    puts = []
    for p in to_elf: puts.append((p, (yield from img.get(p, say))))
    mk = sorted({'/'.join(p.split('/')[:k]) for p, _ in puts for k in range(2, p.count('/') + 1)} - edirs, key=lambda x: x.count('/'))
    if puts:
        bad = yield from elf.write(mk, puts, say)
        out['failed'] += bad; out['to_elf'] = [p for p, _ in puts if p not in bad]
    for p in del_elf:
        yield from CF.cmd('DELETE ' + p); out['deleted'].append(p + ' (Elf2K)'); say('  deleted %s on the Elf2K (in /TRASH)' % p)

    # the record: both cards' sizes and dates, now, for every document the same on both
    E2, _ = yield from docs_elf(elf, say)
    I2, _ = yield from docs_img(img, say)
    done = set(same) | set(out['to_img']) | set(out['to_elf'])
    for p in done:
        if p in E2 and p in I2 and E2[p][0] == I2[p][0]:
            S[p] = {'e': list(E2[p][:2]), 'i': list(I2[p][:2]), 'h': crc((yield from img.get(p, say)))}
        elif p not in out['failed']: out['failed'].append(p); say('** %s: not the same size on both cards after' % p)
    for p, a in changes:                         # unchanged entries, kept as they were (a conflict stays one)
        if p not in E2 and p not in I2: S.pop(p, None)
    state['card'] = name
    state['synced'] = datetime.datetime.now().isoformat(timespec='seconds')
    yield from elf.close()
    return out


def main(argv):
    a = list(argv)
    flags = {f for f in ('--yes', '--force') if f in a}
    a = [x for x in a if x not in flags]
    opt = {}
    for o in ('--card', '--port'):
        if o in a: i = a.index(o); opt[o] = a[i + 1]; del a[i:i + 2]
    if any(x.startswith('-') for x in a) or len(a) > 1 or (a and a[0] not in ('status', 'sync', 'fresh')): raise SystemExit(__doc__)
    mode = a[0] if a else 'status'
    path = os.path.abspath(os.path.expanduser(opt.get('--card', os.path.join(MAC, 'card.img'))))
    if mac_running():
        raise SystemExit('Close the Mac\'s LTOS first (elf2k, ltplan ... in another Terminal window): it has the card open.')
    rec = os.path.join(os.path.dirname(path), 'macsync.json')
    state = json.load(open(rec)) if os.path.exists(rec) else {}
    say = lambda s: print(s, flush=True)
    def ask(q, choices, default):
        if '--yes' in flags: return default
        while True:
            c = (input(q).strip().lower() or default)[:1]
            if c in choices: return c
    say('%s: the Elf2K\'s card <-> %s' % (mode, path))
    t0 = time.time()
    gen = session(CS.Serial(), CS.Image(path, check=False), state, say, mode, ask, '--force' in flags)
    out = CS.run_port(gen, opt.get('--port'))
    if out is None: raise SystemExit(1)
    if mode != 'status':
        tmp = rec + '.tmp'; json.dump(state, open(tmp, 'w'), indent=1, sort_keys=True); os.replace(tmp, rec)
    if mode != 'status':
        say('Done: %d to the Mac, %d to the Elf2K, %d deleted, %d left as they were (%.0f s)%s' % (
            len(out['to_img']), len(out['to_elf']), len(out['deleted']), len(out['left']), time.time() - t0,
            ('\n** FAILED: ' + ', '.join(out['failed'])) if out['failed'] else ''))
    if out['failed']: raise SystemExit(1)


if __name__ == '__main__':
    main(sys.argv[1:])
