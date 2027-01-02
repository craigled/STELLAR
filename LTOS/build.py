# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""Build LTOS: assemble with a18, finish the boot sector, write INSTALL.HEX.      python3 LTOS/build.py

  boot.asm    -> boot.bin   (LBA 0, 512 bytes; its checksum byte set so the Elf2K BIOS accepts it)
  monstub.asm -> MON's last step (runs at $3000), into MON.PRG and STELLAR.PRG as out/monstub.inc
  kernel.asm  -> out/kernel.bin, loaded to $0300 by the boot sector
  install.asm -> the installer at $3000; with boot.bin at $4200, the kernel at $4400, the sample files at $6000
              -> INSTALL.HEX (Intel HEX, 16 bytes a record: paste it into the monitor, then CALL 3000)
"""
import os, re, subprocess, sys
HERE = os.path.dirname(os.path.abspath(__file__))
A18 = os.path.join(HERE, '..', 'Firmware-Math', 'scratchpad', 'a18')
OUT = os.path.join(HERE, 'out')


def assemble(name, src=None):
    """a18 name.asm (or src) -> {address: byte}, {symbol: value}."""
    os.makedirs(OUT, exist_ok=True)
    src = src or os.path.join(HERE, name + '.asm')
    lst, hexf = os.path.join(OUT, name + '.lst'), os.path.join(OUT, name + '.a18.hex')
    # each run to its own files, moved into place at the end: tests run side by side (run_tests.py) and two of
    # them assembling the same program at once read each other's half-written listing (phase4's KeyError BACKN)
    tag = '.%d' % os.getpid()
    r = subprocess.run([A18, src, '-l', lst + tag, '-o', hexf + tag], capture_output=True, text=True, cwd=HERE)
    errs = re.findall(r'^.*Error.*$|^\S.*\b[A-Z] Error\b.*$', r.stdout, re.M)
    listing = open(lst + tag).read()
    hexlines = open(hexf + tag).read().split('\n')
    os.replace(lst + tag, lst); os.replace(hexf + tag, hexf)
    bad = [l for l in listing.split('\n') if re.match(r'^[A-Z]  ', l) or re.match(r'^[A-Z] \d', l)]
    if r.returncode or bad or 'Errors' in r.stdout and not re.search(r'\b0 Errors?\b|No Errors', r.stdout, re.I):
        print(r.stdout); print('\n'.join(bad[:20])); raise SystemExit('%s: a18 reported errors' % name)
    mem = {}
    for ln in hexlines:
        ln = ln.strip()
        if not ln.startswith(':') or ln[7:9] != '00': continue
        n, a = int(ln[1:3], 16), int(ln[3:7], 16)
        for i in range(n): mem[a + i] = int(ln[9 + 2 * i:11 + 2 * i], 16)
    syms = {}                                   # a18's symbol table lines: "0140  CKSUM         0003  DATPORT ..."
    for ln in listing.split('\n'):
        if re.fullmatch(r'(\s*[0-9a-fA-F]{4}  [A-Z_][A-Z0-9_]*)+\s*', ln):
            for v, n in re.findall(r'([0-9a-fA-F]{4})  ([A-Z_][A-Z0-9_]*)', ln): syms[n] = int(v, 16)
    return mem, syms


def btcheck(sector):
    """The Elf2K BIOS's boot check (bios.asm btcheck, 1.0.6 and later), instruction by instruction:
    GLO RD / ADD / IRX / SHL / SHR / SHLC / PLO RD over $0100-$0140; it must end as $60."""
    d = 0
    for b in sector[:0x41]:
        s = d + b; d, df = s & 0xFF, s >> 8          # ADD
        df, d = d >> 7, (d << 1) & 0xFF               # SHL
        df, d = d & 1, d >> 1                         # SHR
        d = ((d << 1) | df) & 0xFF                    # SHLC
    return d


def boot_sector():
    mem, syms = assemble('boot')
    sec = bytearray(512)
    for a, b in mem.items():
        assert 0x100 <= a < 0x300, 'boot.asm put a byte at $%04X' % a
        sec[a - 0x100] = b
    end = syms.get('BOOTEND')
    assert end is not None and end <= 0x2BE, 'the boot code ends at $%04X, past the partition table at $02BE' % (end or 0)
    ck = syms['CKSUM'] - 0x100
    for v in range(256):
        sec[ck] = v
        if btcheck(sec) == 0x60: break
    else: raise SystemExit('no checksum byte makes the boot check come out $60')
    assert sec[0x1FE:0x200] == b'\x55\xAA'
    return bytes(sec), end, v


def intel_hex(mem):
    out, addrs = [], sorted(mem)
    i = 0
    while i < len(addrs):
        a = addrs[i]; run = [mem[a]]
        while i + len(run) < len(addrs) and addrs[i + len(run)] == a + len(run) and len(run) < 16: run.append(mem[a + len(run)])
        rec = [len(run), a >> 8, a & 0xFF, 0] + run
        out.append(':' + ''.join('%02X' % x for x in rec) + '%02X' % (-sum(rec) & 0xFF))
        i += len(run)
    return '\n'.join(out + [':00000001FF']) + '\n'


def help_records():
    """help.txt -> [('h', heading)] / [('c', [names], summary, [page lines])], in order."""
    recs = []
    for ln in open(os.path.join(HERE, 'help.txt')).read().split('\n'):
        if ln.startswith(';'): continue
        assert len(ln) < 78 and all(32 <= ord(ch) < 127 for ch in ln), 'help.txt: %r' % ln
        if ln.startswith('#'): recs.append(('h', ln[1:].strip()))
        elif ln.startswith('@'):
            nm, _, summ = ln[1:].partition(' ')
            recs.append(('c', nm.upper().split(','), summ.strip(), [], []))
        elif ln.startswith('+'):                              # other words HELP -f finds it by (nowhere shown)
            assert recs[-1][0] == 'c', 'help.txt: %r' % ln
            recs[-1][4].extend(ln[1:].split())
        elif recs and recs[-1][0] == 'c': recs[-1][3].append(ln.rstrip())
    for r in recs:
        if r[0] == 'c':
            while r[3] and not r[3][-1]: r[3].pop()
    return recs


def help_list():
    """HELP alone: the title, then each group's commands - as HELP.PRG prints it (LF line ends)."""
    t = 'LTOS %s - the commands.  HELP name: more about one.  HELP -f word: finds some.\n' % LTOS_VERSION
    for r in help_records():
        if r[0] == 'h': t += '\n' + r[1] + '\n'
        else: t += '  ' + (' '.join(r[1]).ljust(11) + ' ') + r[2] + '\n'
    return t


HELPMOST = 12900                                               # a help part's bytes at most: they fit in HELP.PRG's memory (prg() checks it)


def help_dats(most=HELPMOST):
    """HELP.HLP, HELP2.HLP ... HELP7.HLP: the records split where one starts, each ending with a 0 - so each fits in
    one part of LTOS-SYSTEM, and in memory: HELP.PRG holds one at a time (the next once it reaches one's end).
    most: RECV takes 13,312 bytes a file ($3800-$6BFF), HELP.PRG 13,156 ($389C-$6BFF); 12,500 since HELP LC
    (2026-11-23: at 12,000 the records' cuts needed a fifth part); 13,000 since HELP CC (2026-11-28); 13,200 since TYPE in HELP BASICLANG (2026-11-30); 12,900 since HELP -f
    made HELP.PRG longer (2026-12-27)."""
    b = help_dat()[:-1]
    starts = [i for i in range(len(b)) if b[i] in (1, 2) and (i == 0 or b[i - 1] == 0)] + [len(b)]
    parts, at = [], 0
    while at < len(b):
        cut = max(i for i in starts if i <= at + most - 1)
        assert cut > at, 'a help record is too big'
        parts.append(b[at:cut] + b'\0'); at = cut
    assert len(parts) <= 7, 'the help needs a HELP8.HLP (HELP.PRG and MAN.PRG read 7 parts at most; 7 since the groups of 2026-12-23)'
    return [((b'HELP%-4sHLP' % (b'' if k == 0 else str(k + 1).encode())), p) for k, p in enumerate(parts)]


def help_idx():
    """HELP.IDX, which HELP name and MAN name look in first: for each command NAME[,OTHER...], 0, its part (1-7), its
    record's offset in that part (2 bytes, high first); then a 0. (hlpseek.inc)"""
    out = bytearray()
    for k, (_, p) in enumerate(help_dats()):
        at = 0
        while p[at]:
            end = p.index(0, at)
            if p[at] == 2:                                     # 2 names 0 summary 0 page 0
                out += p[at + 1:end + 1] + bytes([k + 1, at >> 8, at & 0xFF])
                end = p.index(0, p.index(0, end + 1) + 1)
            at = end + 1
    return bytes(out) + b'\0'


def help_idx2():
    """HELP2.IDX, which HELP -f looks through: help_dat()'s records, each page's place taken by its other words."""
    b = bytearray()
    for r in help_records():
        if r[0] == 'c': b += b'\x02' + ','.join(r[1]).encode() + b'\0' + r[2].encode() + b'\0' + ' '.join(r[4]).encode() + b'\0'
    assert len(b) < HELPMOST, 'HELP2.IDX: %d bytes' % len(b)
    return bytes(b) + b'\0'


def help_dat():
    """help.txt -> HELP.DAT's bytes (HELP.PRG loads them: 1 heading 0 / 2 names 0 summary 0 page 0 / 0)."""
    b = bytearray()
    for r in help_records():
        if r[0] == 'h': b += b'\x01' + r[1].encode() + b'\0'
        else: b += (b'\x02' + ','.join(r[1]).encode() + b'\0' + r[2].encode() + b'\0' +
                    ''.join(l + '\n' for l in r[3]).encode() + b'\0')
    b += b'\0'
    return bytes(b)



def fat_now():
    import datetime
    t = datetime.datetime.now()
    time = (t.hour << 11) | (t.minute << 5) | (t.second // 2)
    date = ((t.year - 1980) << 9) | (t.month << 5) | t.day
    return time, date


def shstub():
    """shstub.asm (SH's way back after an outside command, at $2E00) -> out/shstub.inc, for sh.asm to copy there."""
    stub, ss = assemble('shstub')
    lo, hi = min(stub), max(stub)
    assert lo == 0x2E00 and hi < 0x2E98, 'SH\'s stub must fit in $2E00-$2E97 (its state is at $2E98)'
    body = bytes(stub.get(a, 0) for a in range(lo, hi + 1))
    with open(os.path.join(OUT, 'shstub.inc'), 'w') as f:
        f.write('SS_SUM  EQU     0%04XH\nSTUBN   EQU     %d\n' % (ss['SSUMIT'], len(body)))
        for i in range(0, len(body), 16):
            f.write('        DB      ' + ', '.join('0%02XH' % b for b in body[i:i + 16]) + '\n')


def lc_ovl():
    """LC's parts: LC0.OVL View and Info (lcov0.asm), LC1.OVL Rename Move MkDir Delete (lcov1.asm), LC2.OVL Help
    (lcov2.asm), LC3.OVL Copy (lcov3.asm), LC4.OVL Run (lcov4.asm) - each assembled at OVLA with LC.PRG's names (out/lcsyms.inc, from
    lc.asm's listing), each its own file (one is up to OVSECS sectors; RECV SYSTEM takes ~13 KB a file). -> [bytes]"""
    mem, syms = assemble('lc')
    assert syms['VEND'] <= syms['CORETOP'], 'LC.PRG runs to $%04X, past $%04X' % (syms['VEND'], syms['CORETOP'])
    skip = set()
    for f in ('ltos.inc', 'kapi.inc', 'lc.inc'):
        skip |= set(re.findall(r'^([A-Z_][A-Z0-9_]*)\s+EQU\b', open(os.path.join(HERE, f)).read(), re.M))
    lines = ['%-10s EQU     0%04XH' % (n, v) for n, v in sorted(syms.items())
             if 0x3000 <= v <= syms['VEND'] and n not in skip and not n.startswith('KS_')]
    open(os.path.join(OUT, 'lcsyms.inc'), 'w').write('; out/lcsyms.inc - LC.PRG\'s names for its parts (build.py lc_ovl)\n' + '\n'.join(lines) + '\n')
    parts = []
    for nm in ('lcov0', 'lcov1', 'lcov2', 'lcov3', 'lcov4'):
        m, sy = assemble(nm)
        room = syms['OVLA'] + syms['OVSECS'] * 512
        assert sy['OVEND'] <= room, '%s runs to $%04X, past $%04X' % (nm, sy['OVEND'], room)
        parts.append(bytes(m.get(a, 0) for a in range(syms['OVLA'], sy['OVEND'])))
    return parts


def cc_ovl():
    """CC1.OVL (ccend.asm): CC's end - CC.LIB's parts, the extern file, the strings and variables, the last sector -
    read by CC.PRG (MAIN2) into ENDWIN, over the code that compiles, once the program is compiled. Assembled with
    CC.PRG's names (out/ccsyms.inc: its main part's labels and its variables, from cc.asm's listing). -> bytes"""
    mem, syms = assemble('cc')
    skip = set()
    for f in ('ltos.inc', 'kapi.inc', 'cc.inc'):
        skip |= set(re.findall(r'^([A-Z_][A-Z0-9_]*)\s+EQU\b', open(os.path.join(HERE, f)).read(), re.M))
    keep = lambda n, v: n == 'SYMT' or (0x3000 <= v <= syms['CORE_END'] or syms['VARS'] <= v <= syms['VEND'])
    lines = ['%-10s EQU     0%04XH' % (n, v) for n, v in sorted(syms.items())
             if keep(n, v) and n not in skip and not n.startswith('KS_')]
    open(os.path.join(OUT, 'ccsyms.inc'), 'w').write("; out/ccsyms.inc - CC.PRG's names for CC1.OVL (build.py cc_ovl)\n" + '\n'.join(lines) + '\n')
    m, sy = assemble('ccend')
    used = set(re.findall(r'\b([A-Z_][A-Z0-9_]*)\b', open(os.path.join(HERE, 'ccend.asm'), encoding='latin-1').read() +
                         open(os.path.join(HERE, 'cclib.inc'), encoding='latin-1').read()))
    inwin = sorted(n for n in used if n in syms and keep(n, syms[n]) and syms['ENDWIN'] <= syms[n] < sy['OVEND'] and n not in sy)
    assert not inwin, 'CC1.OVL uses CC.PRG routines that it is read over: %s' % ', '.join(inwin)
    assert sy['OVEND'] <= syms['CORE_END'], 'CC1.OVL runs past CC.PRG\'s main part ($%04X)' % sy['OVEND']
    return bytes(m.get(a, 0) for a in range(syms['ENDWIN'], sy['OVEND']))


def say_ovl(n):
    """SAYn.OVL (say_gen.py makes it with saydata.inc): checked to fit between SAY's OVLA and $6C00."""
    d = open(os.path.join(HERE, 'say%d.ovl' % n), 'rb').read()
    syms = assemble('say')[1]
    assert syms['OVLA'] + len(d) <= 0x6C00, 'SAY%d.OVL runs past $6BFF (from OVLA $%04X)' % (n, syms['OVLA'])
    return d


def ltplan_ovl():
    """LTPLAN's parts: LTPLAN0.OVL the overview (ltplanov0.asm), assembled at OVLA with LTPLAN.PRG's names
    (out/ltplansyms.inc, from ltplan.asm's listing: every name it makes, its own EQUs too). -> [bytes]"""
    mem, syms = assemble('ltplan')
    skip = set(re.findall(r'^([A-Z_][A-Z0-9_]*)\s+EQU\b', open(os.path.join(HERE, 'ltos.inc')).read() +
                          open(os.path.join(HERE, 'kapi.inc')).read() + open(os.path.join(OUT, 'ksyms.inc')).read(), re.M))
    lines = ['%-10s EQU     0%04XH' % (n, v) for n, v in sorted(syms.items()) if n not in skip and not n.startswith('KS_')]
    open(os.path.join(OUT, 'ltplansyms.inc'), 'w').write("; out/ltplansyms.inc - LTPLAN.PRG's names for its parts (build.py ltplan_ovl)\n" + '\n'.join(lines) + '\n')
    parts = []
    for nm in ('ltplanov0', 'ltplanov1', 'ltplanov2', 'ltplanov3'):
        m, sy = assemble(nm)
        top = syms['OVTOP'] if nm == 'ltplanov0' else syms['FBTOP']    # the overview: no project open; the rest: its tasks kept
        assert sy['OVEND'] <= top, '%s runs to $%04X, past $%04X' % (nm, sy['OVEND'], top)
        parts.append(bytes(m.get(a, 0) for a in range(syms['OVLA'], sy['OVEND'])))
    return parts


def awk2c_lib():
    """AWK2C.LIB, AWK2C2.LIB .. (awk2clib.py: AWK's runtime for the C programs AWK2C makes) -> [(8.3 name, bytes)]"""
    import awk2clib
    text, names, missing, clash = awk2clib.make()
    assert not missing and not clash and names <= 850, 'AWK2C.LIB: %s %s %d names' % (missing, clash, names)
    return [(n.split('.')[0].ljust(8).encode() + b'LIB', t.encode('latin-1')) for n, t in awk2clib.files(text)]


def file_lib():
    """/LIB/FILE.LIB (file.lib.in: writing files, for CC programs): this kernel's addresses put in -> out/FILE.LIB"""
    ks = dict(re.findall(r'^(KS_\w+)\s+EQU\s+(\w+)', open(os.path.join(OUT, 'ksyms.inc')).read(), re.M))
    t = re.sub(r'\bKS_\w+', lambda m: ks[m.group()], open(os.path.join(HERE, 'file.lib.in')).read())
    with open(os.path.join(OUT, 'FILE.LIB'), 'w') as f: f.write(t)
    return t.encode('latin-1')


def logsec():
    """logsec.asm, the run log's two sectors (LBA 86 and 87) -> out/logsec.inc, for LOG.PRG; what it takes for granted checked."""
    mem, s = assemble('logsec'); k = {n: int(v, 16) for n, v in re.findall(r'KS_(\w+) +EQU 0([0-9A-F]{4})H', open(os.path.join(OUT, 'ksyms.inc')).read())}
    eq = lambda f, n: eval(re.search(r'(?m)^%s +EQU +([^;\n]+)' % n, open(os.path.join(HERE, f)).read())[1].strip().replace('02E98H', '0x2E98').replace('2E98H', '0x2E98').replace('ST +', '0x2E98 +'))
    assert k['UKW'] == k['FNAME'] + s['UKWOFF'] and s['SARGT0'] == eq('shstate.inc', 'SARGT'), 'logsec.asm: UKW or SH\'s $0 has moved'
    assert s['P1END'] <= 0x6E00 and s['P2END'] <= 0x7900, 'logsec.asm is over its two sectors'
    assert all(s[n] >> 8 == 0x6C for n in ('LSCUR', 'RDJ', 'WRJ', 'HDR', 'TSPEC', 'CTAB', 'GO')) and all(s[n] >> 8 == 0x77 for n in ('OWN', 'OWNSH', 'TPIPE', 'TLC', 'TWORD', 'STXT')), 'logsec.asm: a table out of its page'
    log = open(os.path.join(HERE, 'log.asm')).read()
    for a, n in (('O_ON', 'LSON'), ('O_ALL', 'LSALL'), ('O_LBA', 'LSLBA'), ('O_SECS', 'LSSECS'), ('O_CUR', 'LSCUR')):
        assert int(re.search(r'(?m)^%s +EQU +(\d+)' % a, log)[1]) == s[n] - 0x6C00, 'log.asm\'s %s' % a
    h = re.findall(r"(?m)^HDR: +DB +('[^']+',0)", log + open(os.path.join(HERE, 'logsec.asm')).read()); assert len(h) == 2 and h[0] == h[1]
    ker = open(os.path.join(HERE, 'kernel.asm')).read()         # LOGR: the three words, and how it knows a start from a program
    assert re.search(r'DW +SECBUF\n +DW +FNAME, IDERD, IDEWR\n', ker) and re.search(r'DW +LOGR\n +LOAD', ker) and re.search(r'DW +LOGR\n +SEP +R4\n +DW +PROGHDR', ker) and ker.count('LOGR\n') == 2
    with open(os.path.join(OUT, 'logsec.inc'), 'w') as f:
        for a0, lab in ((0x6C00, ''), (0x7700, 'CODE2:')):
            b = bytes(mem.get(a0 + i, 0) for i in range(512))
            for i in range(0, 512, 16): f.write('%-8sDB      ' % (lab if not i else '') + ', '.join('0%02XH' % x for x in b[i:i + 16]) + '\n')


def dates_lib():
    """/LIB/DATES.LIB (dates.lib.in: dates and events, for CC programs; TODAY's), LOAD written out -> out/DATES.LIB; and for
    agenda.asm the same routines and FORM.LIB's, with put(): show() straight to the screen -> out/agenda_lib.inc"""
    d = open(os.path.join(HERE, 'dates.lib.in')).read()
    t = re.sub(r'(?m)^(\w+:|)[ \t]+LOAD\t(\w+), *([^\t;\n]+?)[ \t]*(;.*)?$', lambda m: '%s\tLDI\tHIGH(%s)%s\n\tPHI\t%s\n\tLDI\tLOW(%s)\n\tPLO\t%s' % (m[1], m[3], '\t' + m[4] if m[4] else '', m[2], m[3], m[2]), d)
    assert 'LOAD' not in t and t.count(';@+STD.LIB\n') == 1
    with open(os.path.join(OUT, 'DATES.LIB'), 'w') as f: f.write(t)
    i, j = d.index('; begins('), d.index('; show(')             # (AGENDA has no fgets)
    a = d[:i] + d[j:]; i, j = d.index('show:'), d.index('d_cum:')
    put = d[i:j].replace('show:', 'put:').replace('d_sh', 'd_pt').replace('0FF03H', 'k_txb')
    assert put.count('k_txb') == 1
    form = form_lib().decode('latin-1')
    with open(os.path.join(OUT, 'agenda_lib.inc'), 'w') as f:
        f.write('; made by build.py (dates_lib) from dates.lib.in and form.lib.in\n' + a[:a.index(';@+')] + put + form[:form.index(';@+')])
    return t.encode('latin-1')


def form_lib():
    """/LIB/FORM.LIB (form.lib.in: menus and forms, for CC programs), its keys read by ttykey.inc's routines, as TODO's and MAN's: their
    labels in small letters after k_, the ring anywhere in memory; LOAD written out -> out/FORM.LIB"""
    k = open(os.path.join(HERE, 'ttykey.inc')).read()
    for a, b in (("        LDI     HIGH(RING)\n        PHI     RD\n        GHI     RF\n", "        ADI     LOW(RING)\n        PLO     RD\n        LDI     HIGH(RING)\n        ADCI    0\n        PHI     RD\n        GHI     RF\n"),
                 ("        PLO     RD\n        LDI     HIGH(RING)\n        PHI     RD\n        LDN     RD\n        SMI     0 ", "        ADI     LOW(RING)\n        PLO     RD\n        LDI     HIGH(RING)\n        ADCI    0\n        PHI     RD\n        LDN     RD\n        SMI     0 ")):
        assert k.count(a) == 1; k = k.replace(a, b)
    out = []
    for l in k.split('\n'):                                     # (its comments left out)
        l = re.sub(r"\s*;.*", '', l) if "';'" not in l else l
        if l.strip(): out.append(l)
    k = '\n'.join(out)
    names = set(re.findall(r'^(\w+):', k, re.M)) | {'RING', 'RHEAD', 'RTAIL', 'LETT', 'DIGT'}
    k = re.sub(r'\b[A-Z]\w*\b', lambda m: 'k_' + m.group().lower() if m.group() in names else {'SELPORT': '2', 'DATPORT': '3'}.get(m.group(), m.group()), k)
    k = re.sub(r'(?m)^(\w+:)? +(\w+) *', lambda m: '%s\t%s\t' % (m[1] or '', m[2]), k)
    t = open(os.path.join(HERE, 'form.lib.in')).read(); assert t.count(';@KEYS\n') == 1
    t = t.replace(';@KEYS\n', k.rstrip() + '\n')
    t = re.sub(r'(?m)^(\w+:|)[ \t]LOAD\t(\w+), *([^\t;\n]+?)[ \t]*(;.*)?$', lambda m: '%s\tLDI\tHIGH(%s)%s\n\tPHI\t%s\n\tLDI\tLOW(%s)\n\tPLO\t%s' % (m[1], m[3], '\t' + m[4] if m[4] else '', m[2], m[3], m[2]), t)
    head, *rest = t.split('\n')                                 # (its comments out: under 13 KB, for the bundle)
    t = '\n'.join([head] + [re.sub(r'[ \t]*;(?!@).*', '', l) for l in rest if not re.match(r';[^@]', l)])
    t = re.sub(r'(?m)[ \t]+$', '', t); bad = [l for l in t.split('\n') if 'LOAD' in l or 'RING' in l]; assert not bad, bad[:5]
    with open(os.path.join(OUT, 'FORM.LIB'), 'w') as f: f.write(t)
    return t.encode('latin-1')


def ovl_lib():
    """/LIB/OVL.LIB (ovl.lib.in: a program's parts, for CC's overlay): this kernel's addresses put in, its comments (but
    the first line) left out -> out/OVL.LIB"""
    ks = dict(re.findall(r'^(KS_\w+)\s+EQU\s+(\w+)', open(os.path.join(OUT, 'ksyms.inc')).read(), re.M))
    head, *rest = open(os.path.join(HERE, 'ovl.lib.in')).read().split('\n')
    t = '\n'.join([head] + [re.sub(r'\s*;.*', '', l) for l in rest if not l.startswith(';')])
    t = re.sub(r'\bKS_\w+', lambda m: ks[m.group()], t)
    with open(os.path.join(OUT, 'OVL.LIB'), 'w') as f: f.write(t)
    return t.encode('latin-1')


def prg(name):
    """A program (its 6-byte header just before its load address: $3000, $4000 for STELLAR, $6800 for SAVE, DUMP and MON) -> the
    .PRG file's bytes."""
    if name == 'sh': shstub()
    if name == 'log': logsec()                                  # the run log's code, in LOG.PRG
    if name == 'agenda': dates_lib()                            # the dates, the form and the keys, for AGENDA
    if name == 'cosmo':                                         # COSMO KID's screens, packed from cosmo_gen.py
        import cosmo_gen; cosmo_gen.write()
    if name == 'atman':                                        # AT-MAN's maze, checked, from atman_gen.py
        import atman_gen; atman_gen.write()
    if name == 'xray':                                         # XRAY's lessons, from xray/*.ASM
        import xray_gen; xray_gen.write()
    src = None
    if name == 'awk2c':                                         # AWK2C.PRG: awk.asm with AWK2C = 1 (the C writer)
        src = os.path.join(OUT, 'awk2c.asm')
        t = open(os.path.join(HERE, 'awk.asm'), encoding='latin-1').read()
        assert t.count('AWK2C   EQU     0') == 1
        os.makedirs(OUT, exist_ok=True)
        open(src, 'w', encoding='latin-1').write(t.replace('AWK2C   EQU     0', 'AWK2C   EQU     1'))
    if name == 'dbgp':                                          # DBGP.PRG: dbg.asm, its C level below the parts' window
        src = os.path.join(OUT, 'dbgp.asm')
        t = open(os.path.join(HERE, 'dbg.asm'), encoding='latin-1').read()
        for a, b in (('PARTS   EQU     0', 'PARTS   EQU     1'), ('CBASE   EQU     6330H', 'CBASE   EQU     5330H')):
            assert t.count(a) == 1; t = t.replace(a, b)
        open(src, 'w', encoding='latin-1').write(t)
    if name == 'ltwriter':                                      # LTWRITER.PRG: enano.asm with LTW = 1 (ltwc.inc its own code)
        src = ltwriter_src()
    mem, syms = assemble(name, src)
    if name == 'csv2clc':                                       # it knows how much a sheet of LTCALC's holds
        lt = assemble('ltcalc')[1]; room = lt['POOLE'] - lt['POOL']
        assert syms['CLMAX'] == room, 'CSV2CLC: CLMAX is %d, LTCALC has room for %d bytes' % (syms['CLMAX'], room)
        assert syms['TBYTES'] + 2 <= syms['IBUF'] and syms['IBUF'] + 6144 <= syms['OBUF'] and syms['OBUF'] + room + 70 <= 0x6C00, 'CSV2CLC: its buffers overlap'
    if name == 'cosmo':                                         # its map (a screen) below LTOS's buffers
        assert syms['MAP'] + 22 * 79 <= 0x6C00, 'COSMO.PRG: its map runs past $6BFF'
    if name == 'sh':                                            # SH: its code $4000-$6BFF, its buffers $7700-$79FF
        assert syms['START'] == 0x4000 and syms['PEND'] <= 0x6C00, 'SH.PRG runs to $%04X - past $6BFF' % syms['PEND']
        assert syms['RAWL'] >= 0x7700 and syms['VEND2'] <= 0x7C00, 'SH.PRG: its buffers not in $7700-$7BFF'

    lo = min(a for a in mem if a >= 0x2FFA) + 6
    if 'AWKEND' in syms:                                       # AWK: its buffers end below LTOS's ($6C00)
        assert syms['AWKEND'] <= 0x6C00, 'AWK.PRG: its buffers run to $%04X' % syms['AWKEND']
        assert syms['RUNEND'] <= syms['PEND'], 'AWK.PRG: the buffers for running ($%04X) pass the compiler ($%04X)' % (syms['RUNEND'], syms['PEND'])
        assert syms['LOOPSE'] <= 0x7C00 and syms['TMPE'] <= 0x7C00, 'AWK.PRG: past $7BFF'
        assert syms['CEND'] <= syms['STEPB'], 'AWK.PRG: its variables ($%04X) run into the steps ($%04X)' % (syms['CEND'], syms['STEPB'])
    if 'DIFFEND' in syms:                                      # DIFF: its two heaps end below LTOS's buffers
        assert syms['DIFFEND'] <= 0x6C00 and syms['HSZ'] >= 2048, 'DIFF.PRG: heaps $%04X, %d bytes each' % (syms['DIFFEND'], syms['HSZ'])
    if 'HXPEND' in syms:                                        # RECV's HEX loop / STLRX's D-line loop: one page
        assert syms['HXPEND'] - 1 < (lo & 0xFF00) + 0x100, '%s: its receive loop crosses a page' % name
    if 'RXPEND' in syms:                                        # XFER's frame loop: one page
        assert syms['RXL'] & 0xFF00 == (syms['RXPEND'] - 1) & 0xFF00, '%s: its receive loop crosses a page' % name
        assert syms['BUF'] + 516 <= 0x6A00, '%s: BUF runs into its CRC tables at $6A00' % name
    if 'FWMSGN' in syms:                                       # FW.PRG: its last line fits over the stub's
        assert syms['FWMSGN'] <= syms['MS_MSOKN'], 'FW.PRG: its message is longer than the stub\'s'
    if name == 'stellar':                                       # at $4000: clear of $3000-$3FFF (MON's stub, the jobs,
        assert lo == 0x4000 and syms['PEND'] <= syms['ATTORG'], 'STELLAR.PRG runs into ATTACH.PRG ($%04X)' % syms['ATTORG']
        assert syms['VEND'] <= 0x6C00, 'STELLAR.PRG: its variables past $6C00'  #  ATTACH's note, the kept slots)
        assert syms['VARS'] >= 0x6B00, 'STELLAR.PRG: its variables below $6B00 (ATTACH.PRG may run to $6AFF)'
        assert 0x3000 + syms['MSTUBN'] <= syms['BACKS'] and syms['BACKS'] + syms['BACKN'] <= syms['MR1'], \
            'STELLAR.PRG: BACK\'s copy ($%04X) meets MON\'s stub or MR1' % syms['BACKS']
    if name == 'attach':                                        # at ATTORG, clear of STELLAR.PRG's variables
        assert lo == syms['ATTORG'] and syms['PEND'] <= 0x6B00, 'ATTACH.PRG runs into STELLAR.PRG\'s variables'
    if name == 'ltwriter':                                      # as NANO, but the text ends at $5B00: its own code there
        assert syms['OVLHD'] == 0x5B00 == syms['TEND'] and syms['LTWCE'] <= 0x6900, 'LTWRITER: ltwc.inc passes $68FF ($%04X)' % syms['LTWCE']
        assert syms['OVLAE'] <= 0x6E00 and syms['OVLEND'] <= 0x7C00 and syms['OVLTMP'] + 0xA00 == syms['TEND'], 'LTWRITER.OVL: a half passes its room'
        assert syms['LOGB'] == 0x7000 and syms['LOGE'] == syms['RING'] == 0x7100
        mem = {a: v for a, v in mem.items() if a < syms['TEND']}
        assert lo == 0x3000 and syms['ENDA'] <= 0x3300, 'LTWRITER.PRG: its first part runs into the note ($%04X)' % syms['ENDA']
        assert syms['CODEB'] == 0x3400 and syms['RESEND'] <= syms['ATTORG'], 'LTWRITER.PRG runs into ATTACH.PRG ($%04X)' % syms['RESEND']
        assert syms['PEND'] <= syms['CFGLP'] and syms['CFGB'] <= syms['CFGP'], 'LTWRITER.PRG: its start-up code runs into its .CFG bytes ($%04X)' % syms['PEND']
        assert syms['NOTE'] + syms['V_VEND'] <= syms['NAMEZ'] and syms['V_WID'] > syms['V_DNX'] + 1, 'LTWRITER.PRG: its variables'
    if name == 'enano':                                         # its code around ATTACH's note, clear of ATTACH.PRG
        assert syms['OVLHD'] == 0x6800 == syms['TEND'] and syms['OVLAE'] <= 0x6E00, 'NANO.OVL\'s first half is not in $6800-$6DFF ($%04X)' % syms['OVLAE']
        assert syms['OVLEND'] <= 0x7C00, 'NANO.OVL\'s second half passes $7BFF ($%04X)' % syms['OVLEND']
        mem = {a: v for a, v in mem.items() if a < 0x6800}      # (NANO.OVL: enano_ovl())
        assert lo == 0x3000 and syms['ENDA'] <= 0x3300, 'NANO.PRG: its first part runs into the note ($%04X)' % syms['ENDA']
        assert syms['CODEB'] == 0x3400 and syms['RESEND'] <= syms['ATTORG'], 'NANO.PRG runs into ATTACH.PRG ($%04X)' % syms['RESEND']
        assert syms['PEND'] <= syms['CFGP'], 'NANO.PRG: its start-up code runs into its NANO.CFG bytes ($%04X)' % syms['PEND']
        assert syms['NOTE'] + syms['V_VEND'] <= syms['NAMEZ'], 'NANO.PRG: its variables run into NAMEZ'
    if name == 'cc':                                            # CC: its main part below its names (its start-up part under them), its variables in LINE
        assert syms['CORE_END'] <= syms['SYMT'] and syms['PEND'] <= syms['SYMTOP'], 'CC.PRG: its start-up part runs past $%04X ($%04X)' % (syms['SYMTOP'], syms['PEND'])
        assert syms['VARS'] == 0x7000 and syms['OVDST'] + 2 <= 0x7100 and syms['SUM'] >= 0x7110 and syms['VEND'] <= 0x7180, \
            'CC.PRG: its variables are not in $7000-$70FF and $7110-$717F (between the kernel\'s NUMBUF and PWDB)'
    if name == 'man':                                           # its code below the text it shows (TXT)
        assert syms['CEND'] <= syms['TXT'], 'MAN.PRG runs into its text ($%04X)' % syms['CEND']
        assert syms['MLIST'] == syms['TXT'] and syms['PEND'] <= syms['TAB'] and syms['PEND'] - syms['KTXT'] <= 0x300, 'MAN.PRG: MAN alone runs into its table ($%04X)' % syms['PEND']
    if name == 'sc':                                            # its code below the .STL it makes, its variables in $7A00-$7BFF
        assert syms['CEND'] <= syms['HDR'] and syms['VEND'] <= 0x7C00, 'SC.PRG runs into the .STL it makes ($%04X)' % syms['CEND']
    if name == 'log': assert syms['PEND'] <= syms['SB'], 'LOG.PRG runs into its buffers ($%04X)' % syms['PEND']
    if name == 'agenda':                                        # its code and variables below the events (EVT)
        assert syms['VEND'] <= syms['EVT'], 'AGENDA.PRG runs into its events ($%04X)' % syms['VEND']
    if name == 'todo':                                          # its code below the tasks (RECS), its variables in $7800-$7BFF
        assert syms['CEND'] <= syms['RECS'] and syms['VEND'] <= syms['KEYB'] and syms['KEYB'] + syms['PEND'] - syms['KTXT'] <= 0x7C00, 'TODO.PRG runs into its tasks ($%04X)' % syms['CEND']
    if name == 'ltide':                                         # its code below the files it lists (FT)
        assert syms['PEND'] <= syms['FT'], 'IDE.PRG runs into its list ($%04X)' % syms['PEND']
    if name == 'hexedit':                                       # its code below the file (BUF)
        assert syms['PEND'] <= syms['BUF'], 'HEXEDIT.PRG runs into the file ($%04X)' % syms['PEND']
    if name == 'xray':                                          # its code and the lesson below the sandbox; its first part in it
        assert max(syms['LEND'], syms['INITE']) <= syms['SBOX'], 'XRAY.PRG runs into its sandbox ($%04X)' % syms['LEND']
        assert syms['PEND'] <= 0x6C00, 'XRAY.PRG: its first part runs to $%04X' % syms['PEND']
        assert syms['HIEND'] <= 0x7D00 and syms['PEND'] + syms['HIEND'] - syms['HIC'] <= 0x6C00, 'XRAY.OVL is too big ($%04X, $%04X)' % (syms['HIEND'], syms['PEND'])
        assert all(mem[syms[l]] == 0xC0 for l in ('KWJ', 'JMP', 'SHJ')), 'XRAY.PRG: a jump whose address is put in was made short'
        return bytes(mem.get(a, 0) for a in range(0x2FFA, syms['INITE']))          # (the rest: XRAY.OVL, xray_ovl)
    if name == 'help':                                          # a help part fits below LTOS's buffers
        assert syms['TEXT'] + HELPMOST <= 0x6C00, 'HELP.PRG leaves no room for a help part ($%04X)' % syms['TEXT']
    if name == 'chart':                                         # its rows below LTOS's buffers
        assert syms['ROWSE'] <= 0x6C00, 'CHART.PRG: its rows run to $%04X' % syms['ROWSE']
    if name == 'xraystl':                                       # its code below its steps back
        assert syms['REND'] <= syms['SBOX'] and syms['PEND'] <= 0x6C00, 'XRAYSTL.PRG runs into its 3 KB ($%04X)' % syms['REND']
        assert mem[syms['JMP']] == 0xC0, 'XRAYSTL.PRG: the jump whose address is put in was made short'
    if name == 'du':                                            # its rows below LTOS's buffers
        assert syms['DUEND'] <= 0x6C00, 'DU.PRG: its variables run to $%04X' % syms['DUEND']
    if name == 'tr':                                            # its code below its tables (MAP)
        assert syms['PEND'] <= syms['MAP'], 'TR.PRG runs into its tables ($%04X)' % syms['PEND']
    if name == 'primegen':                                      # its code below the sieve (BITS)
        assert syms['PEND'] <= syms['BITS'], 'PRIMEGEN.PRG runs into its sieve ($%04X)' % syms['PEND']
    if name == 'cron':                                          # its code below its table (TAB, $5000)
        assert syms['PEND'] <= syms['TAB'], 'CRON.PRG runs into its table ($%04X)' % syms['PEND']
    if name == 'stlrx':                                         # its code in $7700-$7BFF, its variables $7C00 up
        assert lo == 0x7700 and syms['PEND'] <= 0x7C00, 'STLRX.PRG is not in $7700-$7BFF'
        assert 0x7C00 <= syms['NTXT'] and syms['STLVEND'] <= 0x7D00, 'STLRX.PRG\'s variables must sit at $7C00-$7CFF'
    if name in ('dbg', 'dbgp'):                                         # its first part at $3000, then its resident part,
        assert syms['RORG'] == 0x7600 and syms['REND'] <= syms['V'], 'DBG: its resident part runs into its variables ($%04X)' % syms['REND']
        assert syms['VEND'] <= 0x7D40 and syms['SX'] >> 8 == syms['SAVE'] >> 8, 'DBG: its variables'  #  copied to $7600 up
        assert syms['CEND'] <= syms['CBASE'] + 0x8D0 and syms['CIMG'] + syms['CEND'] - syms['CBASE'] <= syms['CBASE'], 'DBG: its C part'  # (and its C part, for CBASE up)
        return (bytes(mem.get(a, 0) for a in range(0x2FFA, syms['IMG'])) + bytes(mem.get(a, 0) for a in range(0x7600, syms['REND']))
                + bytes(mem.get(a, 0) for a in range(syms['CBASE'], syms['CEND'])))
    hdr = min(a for a in mem if a >= 0x2FFA)
    end = max(a for a in mem if a >= 0x2FFA) + 1
    return bytes(mem.get(a, 0) for a in range(hdr, end))


def ltcalc_ovl():
    """LTCALC.OVL: three parts of 1,024 bytes - LTCALC's ^B, the column as bars (ltcalcb.asm), its ^C and ^V, copy and
    paste (ltcalcc.asm), and its ^K, all the keys (ltcalck.asm) - each read into the kernel's two file buffers ($7200-$75FF: exactly two sectors, so the kernel
    reads them straight there, not through the first of them); they use LTCALC's own routines (out/ltcsyms.inc,
    out/ltccsyms.inc)."""
    _, s = assemble('ltcalc')
    out = b''
    for name, inc, end in (('ltcalcb', 'ltcsyms.inc', 'BEND'), ('ltcalcc', 'ltccsyms.inc', 'CEND'), ('ltcalck', 'ltcksyms.inc', 'KEND')):
        src = open(os.path.join(HERE, name + '.asm')).read()
        skip = set(re.findall(r'^(\w+)(?::|\s+EQU)', src, re.M))
        for f in ('ltos.inc', 'kapi.inc'): skip |= set(re.findall(r'^(\w+)(?::|\s+EQU)', open(os.path.join(HERE, f)).read(), re.M))
        used = set(re.findall(r'\b[A-Z][A-Z0-9_]+\b', re.sub(r"'[^']*'|;.*", '', src)))
        with open(os.path.join(OUT, inc), 'w') as f:
            f.write('; out/%s - made by build.py from ltcalc.asm\n' % inc + ''.join('%-7s EQU     0%04XH\n' % (n, s[n]) for n in sorted((used & set(s)) - skip)))
        mem, g = assemble(name)
        assert s['KS_DATBUF'] + 512 == s['KS_OBUF'] and g[end] <= s['KS_DATBUF'] + 1024, 'LTCALC.OVL: %s is too big ($%04X)' % (name, g[end])
        out += bytes(mem.get(a, 0) for a in range(s['KS_DATBUF'], s['KS_DATBUF'] + 1024))
    return out


def ltwriter_src():
    """out/ltwriter.asm: enano.asm with LTW = 1 (LTWRITER: NANO's code, its own in ltwc.inc)."""
    src = os.path.join(OUT, 'ltwriter.asm')
    t = open(os.path.join(HERE, 'enano.asm'), encoding='latin-1').read()
    assert t.count('LTW     EQU     0') == 1
    os.makedirs(OUT, exist_ok=True)
    open(src, 'w', encoding='latin-1').write(t.replace('LTW     EQU     0', 'LTW     EQU     1'))
    return src


def ltwriter_ovl():
    """LTWRITER.OVL: the overlay's first half ($6900-$6DFF), its second ($7700 on, padded to 1,280 bytes), then
    ltwc.inc ($5B00 on) - loaded at $5100 it lands in its place; the two halves are copied to theirs."""
    mem, syms = assemble('ltwriter', ltwriter_src())
    return (bytes(mem.get(a, 0) for a in range(0x6900, 0x6E00)) + bytes(mem.get(a, 0) for a in range(0x7700, 0x7C00)) +
            bytes(mem.get(a, 0) for a in range(syms['TEND'], syms['LTWCE'])))


def ltwriter_hlp():
    """LTWRITEH.OVL (ltwriter.hlp: its ^G screen): lines end CR LF, runs of 2+ spaces packed as NANO's help is
    (80H + n: n spaces), 0s to the sector's end (^G prints a sector at a time, to a 0) -> bytes"""
    out = bytearray()
    for line in open(os.path.join(HERE, 'ltwriter.hlp')).read().rstrip('\n').split('\n'):
        for m in re.finditer(r' {2,}|[^ ]+| ', line.rstrip()):
            t = m.group(0)
            out += bytes([0x80 + len(t)]) if t.startswith('  ') else t.encode('ascii')
        out += b'\r\n'
    out = bytes(out[:-2]) + b'\x00'
    out += b'\x00' * (-len(out) % 512)
    assert len(out) <= 6 * 512 and all(b for b in out.rstrip(b'\x00')), 'LTWRITER.HLP'
    return out


def ltwriter_ovs():
    """LTWRITER's overlays: LTWRITE1.OVL (ltwov1.asm: Enter, Tab, Shift-Tab on an outline line) and OV2 (ltwov2.asm:
    Alt-N) .. OV7 (ltwov7.asm: an outline item's other lines: the wrap, the re-indent), assembled at OVBASE (IB: ltwovl.inc) with LTWRITER's names (out/ltwsyms.inc, from its listing) -> [bytes]"""
    mem, syms = assemble('ltwriter', ltwriter_src())
    skip = set(re.findall(r'^([A-Z_][A-Z0-9_]*)\s+EQU\b', open(os.path.join(HERE, 'ltos.inc')).read() +
                          open(os.path.join(HERE, 'kapi.inc')).read() + open(os.path.join(OUT, 'ksyms.inc')).read(), re.M))
    lines = ['%-10s EQU     0%04XH' % (n, v) for n, v in sorted(syms.items()) if n not in skip and not n.startswith('KS_')]
    open(os.path.join(OUT, 'ltwsyms.inc'), 'w').write("; out/ltwsyms.inc - LTWRITER's names for its gap overlays (build.py ltwriter_ovs)\n" + '\n'.join(lines) + '\n')
    parts = []
    for i in (1, 2, 3, 4, 5, 6, 7):
        m, sy = assemble('ltwov%d' % i)
        size = sy['OVEND'] - syms['OVBASE']
        assert size <= 1024, 'LTWRITE%d.OVL: %d bytes, more than IB and OB (1,024)' % (i, size)
        if 'SEC1E' in sy:
            assert sy['SEC1E'] <= syms['OVBASE'] + 512, 'LTWRITE%d.OVL: its first sector too big' % i
        parts.append(bytes(m.get(a, 0) for a in range(syms['OVBASE'], sy['OVEND'])))
    return parts


def xray_ovl():
    """XRAY.OVL: XRAY's start-up code, its menu and its lessons, loaded once where its sandbox then is."""
    import xray_gen; xray_gen.write()
    mem, syms = assemble('xray')
    return bytes(mem.get(a, 0) for a in list(range(syms['SBOX'], syms['PEND'])) + list(range(syms['HIC'], syms['HIEND'])))     # (HIC: START puts it at $7C9A)


def xray_part(name):
    """XRAYG.OVL (xrayg.asm, the lessons where you type), XRAYL.OVL (xrayl.asm, the nine lessons), XRAYH.OVL (the ? screen),
    XRAYS.OVL (saving): parts of XRAY loaded into its sandbox, the last two where its steps back are; they use XRAY's own routines (out/xraysyms.inc)."""
    import xray_gen; xray_gen.write()
    _, s = assemble('xray')
    src = open(os.path.join(HERE, name + '.asm')).read()
    skip = set(re.findall(r'^(\w+)(?::|\s+EQU)', src, re.M))
    for f in ('ltos.inc', 'kapi.inc'): skip |= set(re.findall(r'^(\w+)(?::|\s+EQU)', open(os.path.join(HERE, f)).read(), re.M))
    used = set(re.findall(r'\b[A-Z][A-Z0-9_]+\b', re.sub(r"'[^']*'|;.*", '', src)))
    with open(os.path.join(OUT, 'xraysyms.inc'), 'w') as f:
        f.write('; out/xraysyms.inc - made by build.py from xray.asm\n' + ''.join('%-7s EQU     0%04XH\n' % (n, s[n]) for n in sorted((used & set(s)) - skip)))
    mem, g = assemble(name)
    if name == 'xrayg': assert g['GSTART'] == s['SBOX'] + 0x102 and g['GEND'] <= 0x6C00, 'XRAYG.OVL is too big ($%04X)' % g['GEND']
    else: assert g['LPEND'] <= (0x6C00 if name == 'xrayl' else s['RING']), '%s.OVL is too big ($%04X)' % (name.upper(), g['LPEND'])
    return bytes(mem.get(a, 0) for a in (range(s['SBOX'] + 0x100, g['GVEND']) if name == 'xrayg' else range(s['SBOX' if name == 'xrayl' else 'HIST'], g['LPEND'])))


def enano_ovl():
    """NANO.OVL: NANO's code that is not in NANO.PRG - $6800-$6DFF (1,536 bytes, padded), then $7700 on. NANO.PRG
    loads it once ATTACH.PRG has run and puts the two halves in place: the screen, the keys, the mark."""
    mem, syms = assemble('enano')
    return bytes(mem.get(a, 0) for a in range(0x6800, 0x6E00)) + bytes(mem.get(a, 0) for a in range(0x7700, syms['OVLEND']))


def sysparts():
    """The system bundle's files, in the order they are sent: LTOS-SYSTEM.HEX, then 2, 3 ... (as many as there are)."""
    return [n for n in ['LTOS-SYSTEM.HEX'] + ['LTOS-SYSTEM%d.HEX' % k for k in range(2, SYSMAX + 1)] if os.path.exists(os.path.join(OUT, n))]


def songs():
    """PLAY's songs (music/*.MUS) for /MUSIC: in the system bundle only (SYSRX and RECV put a .MUS in /MUSIC)."""
    d = os.path.join(HERE, 'music')
    return [((f.upper().split('.')[0].ljust(8) + 'MUS').encode(), open(os.path.join(d, f), 'rb').read()) for f in sorted(os.listdir(d)) if f.upper().endswith('.MUS')]


def srcfiles():
    """The Stellar C and CC examples (src/*.SC, *.C, *.MK) and XRAY's lessons (xray/*.ASM) for /SRC: in the system bundle
    only (SYSRX puts a .SC, .C, .MK or .ASM in /SRC). Not TODAY.C: its DATES.LIB is not on a card."""
    d = os.path.join(HERE, 'src')
    if not os.path.isdir(d): return []                         # (an older LTOS, built by verify_update: none)
    return [((f.upper().split('.')[0].ljust(8) + f.upper().split('.')[1].ljust(3)).encode(),
             open(os.path.join(d, f), 'rb').read().replace(b'\r\n', b'\n').replace(b'\n', b'\r\n'))
            for d in (d, os.path.join(HERE, 'xray')) if os.path.isdir(d)
            for f in sorted(os.listdir(d)) if f.upper().endswith(('.SC', '.C', '.MK', '.ASM')) and f.upper() != 'TODAY.C']


def lessonfiles():
    """XRAY's guided lessons (lessons/XRAY/*.LSN, CR LF) for /LESSONS/XRAY: in the system bundle only (SYSRX puts a .LSN
    there). 767 bytes at most each: XRAYG.OVL reads no more."""
    d = os.path.join(HERE, 'lessons', 'XRAY')
    if not os.path.isdir(d): return []
    out = [((f.upper().split('.')[0].ljust(8) + 'LSN').encode(), open(os.path.join(d, f), 'rb').read().replace(b'\r\n', b'\n').replace(b'\n', b'\r\n'))
           for f in sorted(os.listdir(d)) if f.upper().endswith('.LSN')]
    for n, t in out: assert len(t) <= 767, '%s: %d bytes with CR LF, 767 at most' % (n.decode(), len(t))
    return out


def stl_lessons():
    """/LIB/XRAYSTL.LIB: XRAY -m STELLAR's menu and its nine lessons (lessons/STELLAR/MENU.TXT, 1.LSN ... 9.LSN), one after the other, CR LF.
    1,000 bytes at most each, the CRs not counted: XRAYSTL.PRG has room for 1,020 and does not keep them."""
    d = os.path.join(HERE, 'lessons', 'STELLAR'); out = b''
    for f in ['MENU.TXT'] + ['%d.LSN' % i for i in range(1, 10)]:
        t = open(os.path.join(d, f), 'rb').read().replace(b'\r\n', b'\n').replace(b'\n', b'\r\n')
        n = len(t) - t.count(b'\r'); assert n <= 1000, '%s: %d bytes without the CRs, 1,000 at most' % (f, n)
        assert (t[:2] == b'N:') == (f != 'MENU.TXT') and t.count(b'\nN') == 0, '%s: one N line, its first' % f
        out += t
    return out


def basfiles():
    """RCBASIC's games (basic/*.BAS) and the text their TYPE reads (basic/*.BTX) for /BASIC: in the system bundle only
    (SYSRX puts a .BAS or .BTX in /BASIC)."""
    d = os.path.join(HERE, 'basic')
    if not os.path.isdir(d): return []
    return [((f.upper().split('.')[0].ljust(8) + f.upper().split('.')[1]).encode(), open(os.path.join(d, f), 'rb').read())
            for f in sorted(os.listdir(d)) if f.upper().endswith(('.BAS', '.BTX'))]


def stories():
    """[('/GAMES/ZORK1.Z3', bytes) ...]: ZPLAY's story files (stories/*.Z3; stories/README.TXT has each one's terms). Too
    big for the bundle: the cards made on the Mac, the web card and LT-INSTALL's portal have them. ZPLAY.MAN goes with them."""
    d = os.path.join(HERE, 'stories')
    return [('/GAMES/' + f, open(os.path.join(d, f), 'rb').read()) for f in sorted(os.listdir(d)) if f.endswith('.Z3')]


def manfiles():
    """The user manuals (man/*.MAN, CR LF) for /MAN: in the system bundle only (SYSRX puts a .MAN in /MAN). Each must
    fit in one part of the bundle (LTPLAN's is in two: LTPLAN.MAN, LTPLAN2.MAN), and in
    MAN's memory: 12,287 bytes, CR LF counted (a longer one: MAN shows the HELP page instead, and says nothing)."""
    d = os.path.join(HERE, 'man')
    if not os.path.isdir(d): return []
    out = [((f.upper().split('.')[0].ljust(8) + 'MAN').encode(), open(os.path.join(d, f), 'rb').read().replace(b'\r\n', b'\n').replace(b'\n', b'\r\n'))
            for f in sorted(os.listdir(d)) if f.upper().endswith('.MAN')]
    for n, t in out: assert len(t) <= 12287, '%s: %d bytes with CR LF, MAN takes 12,287' % (n.decode(), len(t))
    return out


def system_files():
    """Everything the system bundle carries: samples(), PLAY's songs, the Stellar C examples, RCBASIC's games, the
    user manuals and XRAY's guided lessons."""
    return samples() + songs() + srcfiles() + basfiles() + manfiles() + lessonfiles()


DICKEY = 8                       # a block's key: its first word's first 7 letters, 0s after


def spell_dic(words, notice=b''):
    """A word list for SPELL (spell.asm): the words (lower case, a-z and '), sorted, in 512-byte sectors.
        sector 0       'SDIC', the blocks (2 bytes, high first), the directory's first sector (2), its sectors (1),
                       the first block's sector (2), the words (3); then a line of text
        then           the notice (text, if any), the directory: each block's key (DICKEY bytes: its first word's
                       first 7 letters, 0s after), then the blocks, a sector each
        a block        each word as: how many letters it shares with the word before (0-30; 0 for a block's first),
                       then the rest of it, its last letter + $80; $FF after the last
    A block starts only where the first 7 letters change, so a word is always in the block its key picks."""
    words = sorted(set(words), key=lambda w: w.encode())
    for w in words: assert 0 < len(w) <= 30 and all(c == "'" or 'a' <= c <= 'z' for c in w), w
    def enc(ws, prev):
        out = bytearray()
        for w in ws:
            n = 0
            while n < min(len(w), len(prev)) and w[n] == prev[n]: n += 1
            out += bytes([n]) + w[n:-1].encode() + bytes([ord(w[-1]) | 0x80]); prev = w
        return bytes(out)
    groups = []                                     # the words, in runs with the same first 7 letters
    for w in words:
        if groups and groups[-1][-1][:7] == w[:7]: groups[-1].append(w)
        else: groups.append([w])
    blocks, cur, prev = [], [], ''
    for g in groups:
        if cur and len(enc(cur, '')) + len(enc(g, cur[-1])) > 511:
            blocks.append(cur); cur = []
        cur += g
        assert len(enc(cur, '')) <= 511, 'a run too long for a block: %s' % g[0]
    blocks.append(cur)
    blocks = [(b[0][:7].encode().ljust(DICKEY, b'\0'), enc(b, '')) for b in blocks]
    sec = lambda b: b + b'\0' * (-len(b) % 512)
    ntc = sec(notice) if notice else b''
    dir_ = sec(b''.join(k for k, _ in blocks))
    d0 = 1 + len(ntc) // 512; nd = len(dir_) // 512; b0 = d0 + nd
    assert nd < 256
    head = (b'SDIC' + len(blocks).to_bytes(2, 'big') + d0.to_bytes(2, 'big') + bytes([nd]) + b0.to_bytes(2, 'big') +
            len(words).to_bytes(3, 'big') + b'\r\nA word list for SPELL. ' + (b'Its notice follows.\r\n' if notice else b'\r\n'))
    return sec(head) + ntc + dir_ + b''.join(b + b'\xff' * (512 - len(b)) for _, b in blocks)


def spell_files():
    """[(card path, bytes)] - SPELL's English words (SCOWL, its notice inside the file): /LIB/ENGLISH.DIC"""
    sp = os.path.join(HERE, 'spell')
    words = open(os.path.join(sp, 'english.txt')).read().split()
    notice = b'The words are from SCOWL (http://wordlist.aspell.net):\r\n\r\n' + \
        open(os.path.join(sp, 'SCOWL-COPYRIGHT.txt'), 'rb').read().replace(b'\r\n', b'\n').replace(b'\n', b'\r\n')
    return [('/LIB/ENGLISH.DIC', spell_dic(words, notice))]


def kjv_dic():
    """/BIBLE/KJV.DIC: the King James words (from KJV.WRD's list) that ENGLISH.DIC hasn't - SPELL looks there too on
    the big cards (bible_files)"""
    import re as _re
    eng = set(open(os.path.join(HERE, 'spell', 'english.txt')).read().split())
    wrd = open(os.path.join(HERE, '..', 'BIBLE', 'KJV.WRD'), 'rb').read()
    nw, ws = int.from_bytes(wrd[4:6], 'big'), int.from_bytes(wrd[8:11], 'big')
    out, at = [], ws
    for _ in range(nw):
        e = wrd.index(b'\0', at); out.append(wrd[at:e].decode().lower()); at = e + 6
    return spell_dic([w for w in out if w not in eng])


def ltwriter_files():
    """[(11-byte name, bytes)] - LTWRITER (the new one, NANO's code: enano.asm with LTW = 1) and its parts, SPELL and
    the program (its English word list, 170 KB, is too big for a part: spell_files, put on the card by itself) - 2026-12-12."""
    out = [(b'LTWRITERPRG', prg('ltwriter')), (b'LTWRITEROVL', ltwriter_ovl())]
    out += [(b'LTWRITE%dOVL' % (k + 1), o) for k, o in enumerate(ltwriter_ovs())]
    out += [(b'LTWRITEHOVL', ltwriter_hlp()), (b'SPELL   PRG', prg('spell'))]
    return out


def bible_files():
    """[(card path, bytes)] - VERSE, SEARCH and the King James Bible (5.5 MB): only for cards of 32 MB and more
    (Craig 2026-12-09), so they are not in the system bundle - ~/Elf2K-tools/bible_put.py puts them on a big card.
    MEMVERSE (small) stays in the bundle, for every card."""
    out = [('/BIN/VERSE.PRG', prg('verse')), ('/BIN/SEARCH.PRG', prg('search'))]
    for n in ('KJV.IDX', 'KJV.WRD', 'KJV.TXT'):
        out.append(('/BIBLE/' + n, open(os.path.join(HERE, '..', 'BIBLE', n), 'rb').read()))
    out.append(('/BIBLE/KJV.DIC', kjv_dic()))
    return out


def splash_def():
    """SPLASH.DEF (splash.def): the headings and names SPLASH shows. A Mac's one-character ... is made three dots, lines end CR LF."""
    t = open(os.path.join(HERE, 'splash.def'), encoding='utf-8').read().replace('\u2026', '...')
    return t.replace('\r\n', '\n').replace('\n', '\r\n').encode('ascii')


def crlf(name):
    """A text file of LTOS/ as the card has it: lines end CR LF. (menu.def: what /SRC/MENU.C shows; README.1ST: the first thing to read.)"""
    return open(os.path.join(HERE, name), 'rb').read().replace(b'\r\n', b'\n').replace(b'\n', b'\r\n')


def samples():
    """[(11-byte name, bytes)] - every file LTOS puts on the card besides STELLAR.BIN, most needed first: the
    installer takes as many as fit; LTOS-SYSTEM.HEX (RECV SYSTEM) carries them all."""
    return [(b'RECV    PRG', prg('recv')), (b'MON     PRG', prg('mon')), (b'STLRX   PRG', prg('stlrx')), (b'TYPE    PRG', prg('type')), (b'HELP    TXT', help_list().encode('ascii')), (b'ABOUT   TXT', open(os.path.join(HERE, 'ABOUT.TXT'), 'rb').read().replace(b'\r\n', b'\n').replace(b'\n', b'\r\n')),
            (b'DIR     PRG', prg('dir')), (b'SAVE    PRG', prg('save')), (b'LOAD    PRG', prg('load')), (b'DUMP    PRG', prg('dump')), (b'VER     PRG', prg('ver')),
            (b'FREE    PRG', prg('free')), (b'DISKINFOPRG', prg('diskinfo')), (b'COPY    PRG', prg('copy')), (b'HEX     PRG', prg('hexd')),
            (b'HELLO   PRG', prg('hello')), (b'1802    PRG', prg('1802')), (b'STELLAR PRG', prg('stellar')), (b'APPS    PRG', prg('apps')), (b'FW      PRG', prg('fw')),
            (b'DATE    PRG', prg('date')), (b'TIME    PRG', prg('time')), (b'MKDIR   PRG', prg('mkdir')),
            (b'RMDIR   PRG', prg('rmdir')), (b'MV      PRG', prg('mv')),
            (b'RM      PRG', prg('rm')), (b'DEL     PRG', prg('rm')), (b'REN     PRG', prg('ren')), (b'CLS     PRG', prg('cls')), (b'CD      PRG', prg('cd')),
            (b'WC      PRG', prg('wc')), (b'GREP    PRG', prg('grep')), (b'FIND    PRG', prg('find')), (b'TREE    PRG', prg('tree')), (b'SEND    PRG', prg('send')), (b'FSCK    PRG', prg('fsck')), (b'XFER    PRG', prg('xfer')), (b'AWK     PRG', prg('awk')),
            (b'ECHO    PRG', prg('echo')), (b'CAT     PRG', prg('cat')), (b'HEAD    PRG', prg('head')), (b'TAIL    PRG', prg('tail')), (b'TOUCH   PRG', prg('touch')), (b'SH      PRG', prg('sh')), (b'EROFF   PRG', prg('eroff')), (b'PWD     PRG', prg('pwd')), (b'SORT    PRG', prg('sort')), (b'UNIQ    PRG', prg('uniq')), (b'PIPE    PRG', prg('pipe')), (b'DIFF    PRG', prg('diff')), (b'TR      PRG', prg('tr')), (b'PRIMEGENPRG', prg('primegen')), (b'MAN     PRG', prg('man')), (b'HEXEDIT PRG', prg('hexedit')),
            (b'ATTACH  PRG', prg('attach')), (b'HELP    PRG', prg('help')), (b'NANO    PRG', prg('enano')), (b'NANO    OVL', enano_ovl()),
            (b'GETSTR  PRG', prg('getstr')), (b'FETCH   PRG', prg('fetch')), (b'POS     PRG', prg('pos')),
            (b'DELETE  PRG', prg('delete')), (b'EMPTY   PRG', prg('empty')), (b'RUNNING PRG', prg('running')), (b'ZPLAY   PRG', prg('zplay')), (b'MEMVERSEPRG', prg('memverse')), (b'TIMER   PRG', c_prg('timer')), (b'LTCALC  PRG', prg('ltcalc')), (b'LTCALC  OVL', ltcalc_ovl()), (b'CSV2CLC PRG', prg('csv2clc')), (b'SED     PRG', prg('sed')), (b'SAWK    PRG', sawk_prg()), (b'SYSRX   PRG', prg('sysrx')), (b'SQUEEZE PRG', prg('squeeze')), (b'HIDE    PRG', prg('hide')), (b'PROTECT PRG', prg('protect')), (b'PRINT   PRG', prg('print')), (b'PUT     PRG', prg('put')), (b'GET     PRG', prg('get')), (b'BACKUP  PRG', prg('backup')), (b'SYNC    PRG', prg('sync')), (b'CPU     PRG', prg('cpu')), (b'PLAY    PRG', prg('play')), (b'SAY     PRG', prg('say')), (b'SAY1    OVL', say_ovl(1)), (b'SAY2    OVL', say_ovl(2)), (b'NL      PRG', prg('nl')), (b'MORSE   PRG', prg('morse')), (b'EARTEST PRG', prg('eartest')), (b'CAL     PRG', prg('cal')), (b'SLEEP   PRG', prg('sleep')), (b'DEROFF  PRG', prg('deroff')), (b'FILE    PRG', prg('file')), (b'MAKE    PRG', prg('make')), (b'IDE     PRG', prg('ltide')), (b'CFMT    PRG', prg('cfmt')), (b'DBG     PRG', prg('dbg')), (b'DBGP    PRG', prg('dbgp')), (b'XRAY    PRG', prg('xray')), (b'XRAY    OVL', xray_ovl()), (b'XRAYG   OVL', xray_part('xrayg')), (b'XRAYL   OVL', xray_part('xrayl')), (b'XRAYH   OVL', xray_part('xrayh')), (b'XRAYS   OVL', xray_part('xrays')), (b'XRAYSTL PRG', prg('xraystl')), (b'XRAYSTL LIB', stl_lessons()), (b'ASM     PRG', prg('asm')), (b'SC      PRG', prg('sc')), (b'CC      PRG', prg('cc')), (b'CC1     OVL', cc_ovl()), (b'CC      LIB', open(os.path.join(HERE, 'cc.lib'), 'rb').read()), (b'STD     LIB', open(os.path.join(HERE, 'std.lib'), 'rb').read()), (b'FILE    LIB', file_lib()), (b'FORM    LIB', form_lib()), (b'CLOCK   LIB', open(os.path.join(HERE, 'clock.lib'), 'rb').read()), (b'OVL     LIB', ovl_lib()), (b'AWK2C   PRG', prg('awk2c'))] + awk2c_lib() + [ (b'RCBASIC PRG', prg('rcbasic')), (b'RCBASIC TXT', open(os.path.join(HERE, 'RCBASIC.TXT'), 'rb').read().replace(b'\r\n', b'\n').replace(b'\n', b'\r\n')), (b'CONTACTSPRG', prg('contacts')), (b'TODO    PRG', prg('todo')), (b'LTPLAN  PRG', prg('ltplan')), (b'LTPSYNC PRG', prg('ltpsync')), (b'CRON    PRG', prg('cron')), (b'COSMO   PRG', prg('cosmo')), (b'AT-MAN  PRG', prg('atman')), (b'DESCEND PRG', prg('descend')), (b'LC      PRG', prg('lc'))] + [(b'LC%d     OVL' % k, p) for k, p in enumerate(lc_ovl())] + [(b'LTPLAN%d OVL' % k, p) for k, p in enumerate(ltplan_ovl())] + [(b'SPLASH  PRG', c_prg('splash')), (b'SPLASH  DEF', splash_def()), (b'MENU    DEF', crlf('menu.def')), (b'README  1ST', crlf('README.1ST')), (b'SNAP    PRG', prg('snap')), (b'LOGIN   PRG', prg('login')), (b'LOGOUT  PRG', prg('logout')), (b'PASSWD  PRG', prg('passwd')), (b'NOTE    PRG', c_prg('note')), (b'AGENDA  PRG', prg('agenda')), (b'TODAY   PRG', c_prg('today')), (b'LOG     PRG', prg('log')), (b'DU      PRG', prg('du')), (b'SEQ     PRG', prg('seq')), (b'CALC    PRG', prg('calc')), (b'CHART   PRG', prg('chart'))] + ltwriter_files() + help_dats() + [(b'HELP    IDX', help_idx()), (b'HELP2   IDX', help_idx2())]


def stl_of(lst):
    """What RECV NAME.STL makes of a STELLAR .lst: only its 'D aaaa bb ...' lines (and a '; VERSION:  v02 ...' line); sector 0 =
    'STL1', the block count, each 512-byte block's address (in the order its first byte appears), at +128 the version;
    then the blocks (undefined bytes 0)."""
    import re
    order, blocks, ver = [], {}, bytearray(17)
    for line in lst.replace('\r', '\n').split('\n'):
        v = re.match(r'; VERSION: *([^ ]+)', line)                     # "; VERSION:  v02 ...": the app's version (its first
        if v:                                                   #  word), sector 0 at +128: 15 bytes at most, a 0 after each (as RECV keeps it)
            for k, c in enumerate(v.group(1).encode('utf-8')[:15]): ver[k], ver[k + 1] = c, 0
            continue
        m = re.match(r'D +([0-9A-F]{4})((?: +[0-9A-F]{2})+) *$', line)
        if not m: continue
        a = int(m.group(1), 16)
        for k, x in enumerate(m.group(2).split()):
            blk = (a + k) >> 9
            if blk not in blocks: blocks[blk] = bytearray(512); order.append(blk)
            blocks[blk][(a + k) & 511] = int(x, 16)
    head = b'STL1' + bytes([len(order)]) + b''.join(bytes([(b << 9) >> 8, 0]) for b in order)
    return (head.ljust(128, b'\0') + bytes(ver)).ljust(512, b'\0') + b''.join(bytes(blocks[b]) for b in order)


def stl_version(stl):
    """The version an .STL carries (sector 0 at +128), as APPS shows it; '' if none."""
    return stl[128:144].split(b'\0')[0].decode('latin-1')


def vms_of(stl):
    """The VMs an .STL runs in, as APPS lists them: a VM's block ($4000/$5000/$6000/$7000) that starts with $CD."""
    return [(stl[5 + 2 * i] >> 4) - 3 for i in range(stl[4])
            if stl[5 + 2 * i] in (0x40, 0x50, 0x60, 0x70) and stl[512 * (i + 1)] == 0xCD]


def pak(files):
    """A bundle of files for RECV: 'LPAK', a count, name (11) / offset (2) / length (2) each, then the bytes."""
    head = 5 + 15 * len(files); body = b''; ents = b''
    for name, data in files:
        ents += name + bytes([(head + len(body)) >> 8, (head + len(body)) & 0xFF, len(data) >> 8, len(data) & 0xFF])
        body += data
    return b'LPAK' + bytes([len(files)]) + ents + body


SYSPARTS = []
SYSMAX = 96                                                   # LTOS-SYSTEM's parts at most (each one RECV SYSTEM)


def build(kernel=b''):
    boot, bend, ck = boot_sector()
    open(os.path.join(OUT, 'boot.bin'), 'wb').write(boot)
    mem, syms = assemble('install')
    assert mem[0x3003] == 0xC0 and mem[0x3004] << 8 | mem[0x3005] == syms['ADD2'], 'CALL 3003 is not the jump to ADD2 (START must be a long jump)'
    assert syms['INSTEND'] <= syms['BOOTIMG'], 'the installer runs into the boot image ($%04X)' % syms['INSTEND']
    for i, b in enumerate(boot): mem[syms['BOOTIMG'] + i] = b
    nk = (len(kernel) + 511) // 512
    assert not kernel or (kernel[7] <= 9 and kernel[8] <= 9), 'the installer writes the version as one digit each (LTOSx.y)'
    assert nk <= 31, 'the kernel is %d sectors; there are 31' % nk
    assert syms['KERNIMG'] + nk * 512 <= syms['FTABMAX'], 'the kernel image runs past $%04X' % syms['FTABMAX']
    for i, b in enumerate(kernel.ljust(nk * 512, b'\0')): mem[syms['KERNIMG'] + i] = b
    mem[syms['KSECTS']] = nk
    tm, dt = fat_now()                                         # the files' time and date
    for i, v in enumerate((tm & 0xFF, tm >> 8, dt & 0xFF, dt >> 8)): mem[syms['DATEV'] + i] = v
    files = samples()                                          # FTAB: count, then name size where; bytes after -
    def fits(fl):                                              # the gap biggest-first, the rest after the table
        g = syms['INSTEND']; t = syms['KERNIMG'] + nk * 512 + 1 + 15 * len(fl)
        for d in sorted((d for n, d in fl), key=len, reverse=True):
            if g + len(d) <= syms['BOOTIMG']: g += len(d)
            else: t += len(d)
        return t <= syms['SBUF']
    while not fits(files): files = files[:-1]                  # as many as fit, in the order of samples()
    sysall = system_files()                                    # LTOS-SYSTEM.HEX (+ 2.HEX ..): all of them, and PLAY's songs
    rbuf = assemble('recv')[1]['BUF']                          # RECV keeps a HEX file from BUF up to PTOP:
    room = 0x6C00 - rbuf - 1                                   #  as many as fit in the first, the rest in a second
                                                               #  (its last byte below $6BFF: RECV's end check)
    parts = []                                                 # each file into the first part it fits in
    for f in sysall:
        for p in parts:
            if len(pak(p + [f])) <= room: p.append(f); break
        else: parts.append([f])
    assert SYSMAX <= assemble('sysrx')[1]['PLANN'], 'SYSRX.PRG\'s PLAN has room for fewer parts than SYSMAX'
    assert len(parts) <= SYSMAX and all(len(pak(p)) <= room for p in parts), 'LTOS-SYSTEM does not fit in %d parts' % SYSMAX
    sy = assemble('sysrx')[1]                                  # LTOS-ALL.PAK (SYSRX, elfser.py system): one file, in 512-byte
    assert all(len(pak(p)) + 511 & ~511 <= 0x6C00 - sy['BUF'] for p in parts), 'a part is too big for SYSRX.PRG'
    paks = [pak(p).ljust((len(pak(p)) + 511) // 512 * 512, b'\0') for p in parts]      # blocks: first the plan, then the parts
    plan = sum(map(len, paks)).to_bytes(4, 'little') + bytes([len(paks)]) + bytes(len(x) // 512 for x in paks)
    open(os.path.join(OUT, 'LTOS-ALL.PAK'), 'wb').write(plan.ljust(512, b'\0') + b''.join(paks))
    for k in range(SYSMAX):                                    # LTOS-SYSTEM.HEX, LTOS-SYSTEM2.HEX .. (as many as needed)
        nm = 'LTOS-SYSTEM%s' % ('' if k == 0 else str(k + 1))
        if k < len(parts):
            sp = pak(parts[k])
            open(os.path.join(OUT, nm + '.HEX'), 'w').write(intel_hex({i: b for i, b in enumerate(sp)}))
            open(os.path.join(OUT, nm + '.PAK'), 'wb').write(sp)
        else:
            for ext in ('.HEX', '.PAK'):
                if os.path.exists(os.path.join(OUT, nm + ext)): os.remove(os.path.join(OUT, nm + ext))
    SYSPARTS[:] = [len(p) for p in parts]
    syslen = sum(len(pak(p)) for p in parts)                    # (one pack of them all would pass 64 KB)
    ftab = syms['KERNIMG'] + nk * 512                          #  or in the gap after the installer's variables
    mem[syms['FTABP']], mem[syms['FTABP'] + 1] = ftab >> 8, ftab & 0xFF
    at = ftab + 1 + 15 * len(files)
    gap0 = gat = syms['INSTEND']
    mem[ftab] = len(files)
    clusters = 24
    ingap = set()                                              # the gap: filled biggest-first with what fits
    for k in sorted(range(len(files)), key=lambda k: -len(files[k][1])):
        if gat + len(files[k][1]) <= syms['BOOTIMG']: ingap.add(k); gat += len(files[k][1])
    gat = gap0
    for k, (name, data) in enumerate(files):
        e = ftab + 1 + 15 * k
        if k in ingap: w = gat; gat += len(data)
        else: w = at; at += len(data)
        for i, b in enumerate(name): mem[e + i] = b
        mem[e + 11], mem[e + 12], mem[e + 13], mem[e + 14] = len(data) >> 8, len(data) & 0xFF, w >> 8, w & 0xFF
        for i, b in enumerate(data): mem[w + i] = b
        clusters += (len(data) + 511) // 512
    assert at <= syms['SBUF'], 'the files for the card run to $%04X, into the installer\'s buffers' % at
    assert clusters + 2 < 256, 'the files need more clusters than one FAT sector holds'
    # CHKTAB: the installer checks what it was loaded with, range by range, before it writes anything
    ranges = [(0x3000, syms['CODEEND'] - 0x3000), (syms['BOOTIMG'], 512), (syms['KERNIMG'], nk * 512), (ftab, at - ftab),
              (gap0, gat - gap0)]
    t = syms['CHKTAB']
    for k, (a0, n) in enumerate(ranges):
        missing = [a for a in range(a0, a0 + n) if a not in mem]
        assert not missing, 'CHKTAB range %d has bytes INSTALL.HEX does not load ($%04X...)' % (k, missing[0])
        sm = sum(mem[a] for a in range(a0, a0 + n)) & 0xFFFF
        for i, v in enumerate((a0 >> 8, a0 & 0xFF, n >> 8, n & 0xFF, sm >> 8, sm & 0xFF)): mem[t + 6 * k + i] = v
    ks = sum(kernel.ljust(nk * 512, b'\0')) & 0xFFFF       # the boot sector checks the sum of all nk sectors
    mem[syms['KSUM']], mem[syms['KSUM'] + 1] = ks >> 8, ks & 0xFF
    open(os.path.join(OUT, 'INSTALL.HEX'), 'w').write(intel_hex(mem))
    # INSTALL2.HEX (CALL 3003 after F): the files INSTALL.HEX had no room for, in samples() order, as many as fit at
    # I2AT (the kernel image's place, on the card by then) below SBUF, in the root's first sector and the FAT's
    m2, a2 = {}, syms['I2AT'] + 4
    rest = [f for f in samples()[len(files):] if f[0] in (b'RECV    PRG', b'MON     PRG', b'MKDIR   PRG', b'SYSRX   PRG')]   # (RECV SYSTEM: the rest, into /BIN)
    files2 = []
    for n, d in rest:                                          # 16 entries: the label, STELLAR.BIN, the files
        if (a2 + 1 + 15 * (len(files2) + 1) + sum(len(x) for _, x in files2) + len(d) > syms['SBUF']
                or 2 + len(files) + len(files2) + 1 > 16 or clusters + (len(d) + 511) // 512 + 2 >= 256): break
        files2.append((n, d)); clusters += (len(d) + 511) // 512
    assert files2 and files2[0][0] == b'RECV    PRG' or files and files[0][0] == b'RECV    PRG', 'RECV.PRG is in neither INSTALL file'
    m2[a2] = len(files2)
    at2 = a2 + 1 + 15 * len(files2)
    for k, (name, data) in enumerate(files2):
        e = a2 + 1 + 15 * k
        for i, b in enumerate(name): m2[e + i] = b
        m2[e + 11], m2[e + 12], m2[e + 13], m2[e + 14] = len(data) >> 8, len(data) & 0xFF, at2 >> 8, at2 & 0xFF
        for i, b in enumerate(data): m2[at2 + i] = b
        at2 += len(data)
    n2 = at2 - a2
    s2 = sum(m2[a] for a in range(a2, at2)) & 0xFFFF
    for i, v in enumerate((s2 >> 8, s2 & 0xFF, n2 >> 8, n2 & 0xFF)): m2[syms['I2AT'] + i] = v
    open(os.path.join(OUT, 'INSTALL2.HEX'), 'w').write(intel_hex(m2))
    mc, sc = assemble('cardchk')                               # CARDCHK.HEX: the card tool asks what is on a card from the
    assert sc['CEND'] <= 0x3400, 'CARDCHK runs into its sector buffer'   #  monitor (no BOOT: a blank card would hang it)
    open(os.path.join(OUT, 'CARDCHK.HEX'), 'w').write(intel_hex(mc))
    build.install2_files = [n for n, d in files2]
    print('boot sector: code to $%04X (the table starts at $02BE), checksum byte $%02X -> the BIOS check gives $%02X'
          % (bend, ck, btcheck(boot)))
    print('installer:   $3000-$%04X, %d kernel sectors, %d of the %d files (INSTALL2.HEX: %d more); INSTALL.HEX = %d records; '
          'LTOS-SYSTEM.HEX: %d files, %d bytes' % (syms['INSTEND'] - 1, nk, len(files), len(sysall), len(files2),
          intel_hex(mem).count('\n') - 1, len(sysall), syslen))
    build.installed_files = [n for n, d in files]
    return mem, syms, boot


LTOS_VERSION = '0.6'                                           # (kernel.asm's, ver.asm's, help.asm's, install.asm's too)
KSECMAX = 21                                                  # $0300-$2CFF; its variables $2D00-$2DFF; programs at $3000


def kernel():
    """monstub.asm (runs at $3000) -> out/monstub.inc; kernel.asm (at $0300, includes it) -> its bytes."""
    stub, ss = assemble('monstub')
    lo, hi = min(stub), max(stub)
    body = bytes(stub.get(a, 0) for a in range(lo, hi + 1))
    assert lo == 0x3000 and hi < 0x31FF, 'MON\'s stub must end before its job list (MACT, $31FF)'
    with open(os.path.join(OUT, 'monstub.inc'), 'w') as f:
        for i in range(0, len(body), 16):
            f.write('        DB      ' + ', '.join('0%02XH' % b for b in body[i:i + 16]) + '\n')
    with open(os.path.join(OUT, 'monstub_syms.inc'), 'w') as f:    # FW.PRG puts its own last line over MSOK's
        f.write('MS_MSOK EQU     0%04XH\nMS_MSOKN EQU    %d\n' % (ss['MSOK'], ss['MSGO'] - ss['MSOK']))
    mem, syms = assemble('kernel')
    end = syms['KEND']
    assert syms['FREADX'] == syms['FREAD'] + 6, 'wkeep.inc\'s FREADX'
    assert end <= 0x0300 + KSECMAX * 512, 'the kernel runs to $%04X - more than %d sectors' % (end, KSECMAX)
    assert syms['KV1END'] <= 0x2E00 and syms['KVEND'] <= 0x3000, 'the kernel\'s variables run to $%04X, into $2E00-$2EFF (STLCHK compares it)' % max(syms['KV1END'], syms['KVEND'])
    tm, dt = fat_now()                                         # DATEV: files' date when there is no clock
    for i, v in enumerate((tm & 0xFF, tm >> 8, dt & 0xFF, dt >> 8)): mem[syms['DATEV'] + i] = v
    import zlib                                                # KSTAMP: which kernel the system programs
    kb = bytearray(mem.get(a, 0) for a in range(0x0300, end))    #  (VER.PRG ...) were built against - from its
    for x in list(range(syms['DATEV'], syms['DATEV'] + 4)) + [syms['KSTAMP'], syms['KSTAMP'] + 1]:
        kb[x - 0x0300] = 0                                     #  bytes (not the build's date): the same source,
    stamp = (zlib.crc32(bytes(kb)) & 0xFFFF) or 1              #  the same stamp
    mem[syms['KSTAMP']], mem[syms['KSTAMP'] + 1] = stamp >> 8, stamp & 0xFF
    # places inside the kernel's own routines, which no program calls: left out of ksyms.inc, because the card's ASM
    # has room for 900 names in all and CAL is near it (verify_asm.py)
    KPRIVATE = ('DCC', 'DCN', 'DCW', 'FKW', 'FREADX', 'KCT', 'LFA', 'LFB', 'LFC', 'LFD', 'LFH', 'LGLBA', 'LGLINE', 'RETMK',
                'LOGR', 'LOGX', 'PIPE1', 'PIPE2', 'PIPEF', 'PIPNM', 'QF9', 'QFIND')
    with open(os.path.join(OUT, 'ksyms.inc'), 'w') as f:       # their include: every kernel symbol, KS_name
        f.write('; ksyms.inc - written by build.py: the kernel\'s symbols, for the system programs on the card\n')
        f.write('KS_STAMPV EQU    0%04XH\n' % stamp)
        for n, v in sorted(syms.items()):
            if n.isidentifier() and n not in KPRIVATE: f.write('KS_%-12s EQU 0%04XH\n' % (n, v & 0xFFFF))
    img = bytes(mem.get(a, 0) for a in range(0x0300, end))
    assert img[3:7] == b'LTOS' and '%d.%d' % (img[7], img[8]) == LTOS_VERSION and b'LTOS ' + LTOS_VERSION.encode() in img
    open(os.path.join(OUT, 'kernel.bin'), 'wb').write(img)
    print('kernel:      $0300-$%04X, %d bytes = %d sectors (MON\'s stub %d bytes)' % (end - 1, len(img), (len(img) + 511) // 512, len(body)))
    return img, syms


def sawk_prg():
    """SAWK.PRG (APPLICATIONS/SAWK/sawkprg.asm: it starts STELLAR with SAWK.STL) built for this kernel - in the
    bundle, so a card's update keeps it with its kernel (SAWK.STL needs no kernel: put_apps.py puts it)."""
    sd = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'APPLICATIONS', 'SAWK')
    text = open(os.path.join(sd, 'sawkprg.asm')).read()
    text = text.replace('"../../LTOS/out/', '"%s/' % OUT).replace('"../../LTOS/', '"%s/' % HERE)
    text = text.replace('"sawkmap.inc"', '"%s/sawkmap.inc"' % os.path.abspath(sd))
    os.makedirs(OUT, exist_ok=True)
    src = os.path.join(OUT, 'sawkprg_%d.asm' % os.getpid()); open(src, 'w').write(text)
    try: mem, syms = assemble('sawkprg', src)
    finally: os.remove(src)
    lo = min(mem)
    assert lo == 0x6000 - 6 and syms['FLBUF'] + 260 <= 0x6C00, 'SAWK.PRG is not in $6000-$6BFF'
    return bytes(mem.get(a, 0) for a in range(lo, max(mem) + 1))


def c_prg(name):
    """A program written in Tiny C (src/NAME.C or SC/native/NAME.C) -> its .PRG file's bytes, by SC/tsn.py: the same .ASM, line
    for line, as CC.PRG writes on the Elf2K (verify_cc), and the same bytes as LTOS's ASM makes of it (tsn_asm_verify)."""
    sd = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'SC')     # (not HERE: verify_update builds in a copy)
    if sd not in sys.path: sys.path.insert(0, sd)
    import tsn
    src = os.path.join(HERE, 'src', name.upper() + '.C')            # (NOTE.C: one of /SRC's examples, a program in /BIN too)
    if not os.path.exists(src): src = os.path.join(sd, 'native', name.upper() + '.C')
    dirs = list(tsn.EXTDIRS)
    if 'FORM.LIB' in open(src, encoding='latin-1').read(): file_lib(); form_lib()
    if re.search(r'DATES\.LIB', open(src, encoding='latin-1').read()): file_lib(); form_lib(); dates_lib()
    if 'FILE.LIB' in open(src, encoding='latin-1').read(): file_lib()    # (with this build's kernel addresses)
    tsn.EXTDIRS[:0] = [HERE, OUT]
    try: text = tsn.compile_text(open(src, encoding='latin-1').read())
    finally: tsn.EXTDIRS[:] = dirs
    return tsn.assemble(text, os.path.join(OUT, name.lower() + '_c'))[0]


def native_prog(name, load=0x3000):
    """A native program (cftest, cfscan): -> out/NAME.HEX (the code only, for the monitor's CALL) and
    out/NAME.PRG (the LTOS program file: its 6-byte header, then the code)."""
    mem, syms = assemble(name)
    if 'FPEND' in syms:                                         # CFSCAN's short-branch loops: one page
        assert syms['FRD'] >> 8 == (syms['FPEND'] - 1) >> 8, 'FRD..FCMP cross a page'
    end = max(a for a in mem if a >= load) + 1
    code = bytes(mem.get(a, 0) for a in range(load, end))
    hdr = bytes(mem[a] for a in range(load - 6, load))
    assert (hdr[0] << 8 | hdr[1]) == load, '%s: the header does not load at $%04X' % (name, load)
    open(os.path.join(OUT, name.upper() + '.PRG'), 'wb').write(hdr + code)
    open(os.path.join(OUT, name.upper() + '.HEX'), 'w').write(intel_hex({load + i: b for i, b in enumerate(code)}))
    print('%-12s $%04X-$%04X, %d bytes; %s.HEX = %d records' % (name, load, end - 1, len(code), name.upper(),
                                                              (len(code) + 15) // 16))
    return mem, syms


def lint_load_d():
    """LOAD (LDI / PHI / LDI / PLO) leaves D = the address's low byte: a LOAD followed by an instruction that uses
    D, before anything sets it, is a bug (it bit LTOS five times). -> the places, as 'file:line'."""
    import re, glob
    use = {'STR', 'STXD', 'PHI', 'PLO', 'XRI', 'ANI', 'ORI', 'ADI', 'SMI', 'SDI', 'ADCI', 'SMBI', 'XOR', 'OR', 'AND',
           'ADD', 'SM', 'SD', 'LBZ', 'LBNZ', 'BZ', 'BNZ', 'SHR', 'SHL', 'SHLC', 'SHRC'}
    bad = []
    for f in sorted(glob.glob(os.path.join(HERE, '*.asm')) + glob.glob(os.path.join(HERE, '*.inc'))):
        lines = open(f).read().splitlines()
        for i, l in enumerate(lines):
            if not re.match(r'^\w*:?\s+LOAD\s', l): continue
            for l2 in lines[i + 1:i + 6]:
                m = re.match(r'^(\w+:)?\s+([A-Z]+)', l2)
                if not m: continue
                if m.group(2) == 'LOAD': continue
                if m.group(1): break                             # a label: other paths come in there
                if m.group(2) in use: bad.append('%s:%d' % (os.path.basename(f), i + 2))
                break
        if f.endswith('.inc'): continue
        for i, l in enumerate(lines):                          # a18: HIGH / LOW bind looser than + and -:
            code = l.split(';')[0]                             #  HIGH(X)+1 is HIGH(X+1) - write HIGH(X+100H)
            if "'" not in code and re.search(r'\b(HIGH|LOW)\s*\([^)]*\)\s*[-+]', code):
                bad.append('%s:%d (HIGH/LOW then + or -)' % (os.path.basename(f), i + 1))
    return bad


def prebuild():
    """Build once and keep the results (out/prebuilt.pkl): with LTOS_PREBUILT=1 the verifiers use them and do not
    assemble again - so several can run at once (run_tests.py) without writing out/ under each other."""
    import pickle
    k = kernel(); b = build(k[0]); sm = samples()
    with open(os.path.join(OUT, 'prebuilt.pkl'), 'wb') as f:
        pickle.dump({'kernel': k, 'build': b, 'samples': sm, 'installed_files': build.installed_files,
                     'install2_files': build.install2_files, 'SYSPARTS': list(SYSPARTS)}, f)


if os.environ.get('LTOS_PREBUILT'):
    import pickle as _pk
    _C = _pk.load(open(os.path.join(OUT, 'prebuilt.pkl'), 'rb'))
    SYSPARTS[:] = _C['SYSPARTS']
    def kernel(): return _C['kernel']
    def build(kernel=b''):
        assert kernel == _C['kernel'][0], 'LTOS_PREBUILT: build() with another kernel'
        return _C['build']
    build.installed_files = _C['installed_files']; build.install2_files = _C['install2_files']
    def samples(): return _C['samples']


if __name__ == '__main__':
    bad = lint_load_d()
    assert not bad, 'D used right after a LOAD (it holds the address\'s low byte): ' + ', '.join(bad)
    build(kernel()[0])
    native_prog('cftest')
    native_prog('cfscan')
    native_prog('cfdiag3')
    native_prog('cfdiag4')
