# Copyright (C) 2026 Craig Ledbetter
# SPDX-License-Identifier: GPL-3.0-or-later
"""Bake LTOS for the web: the web BIOS (js/webbios.js) and the demo CF card (ltos/ltos-card.bin).

    python3 web/build/gen_ltos.py [path/to/stellar-1802]

Run on the Mac (the card is made the way the LTOS tests make theirs: the installer's F run in the Python Elf2K,
then the files added through a mounted copy of the image).

The card: LTOS 0.6 installed (kernel, boot sector, STELLAR.BIN), every system program in /BIN with HELP.HLP,
STELLAR apps in /BIN as NAME.STL, scripts in the root (TEST.SH, DEMO.SH), documents in /DOCS.
"""
import os, sys, json, shutil, struct
WORK = sys.argv[1] if len(sys.argv) > 1 else os.path.expanduser('~/Projects/stellar-1802')
LTOS = os.path.join(WORK, 'LTOS')
WEB = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, LTOS)
os.chdir(LTOS)
import build
import verify_phase0 as V
import verify_phase1 as P1
import verify_phase2 as P2
import verify_phase3 as P3

SECTORS = 62720                                  # a 32 MB card, like Craig's SanDisk: room for both Bibles (Craig 2026-12-12)
SAMPLES = os.path.join(WEB, 'samples')
APPS = [                                         # (NAME on the card, the .lst)
    ('GALAXIA', os.path.join(WORK, 'APPLICATIONS', 'Galaxia', 'Galaxia.lst')),
    ('STWRITER', os.path.join(WORK, 'APPLICATIONS', 'Lite-Writer-3', 'Lite-Writer-3.lst')),
    ('FREEFALL', 'Freefall.lst'), ('BREAKOUT', 'Breakout.lst'), ('SNAKE', 'Snake.lst'),
    ('LANDER', 'Lunar-Lander.lst'), ('RACER', 'Racer.lst'), ('BOUNCE', 'Bounce.lst'), ('INVADERS', 'Invaders.lst'),
    ('TICTAC', 'Tic-Tac-Toe.lst'), ('MOONBASE', 'Moonbase.lst'), ('WARMER', 'Getting-Warmer.lst'),
    ('MANDEL', 'Mandelbrot.lst'), ('STARS', 'Starfield.lst'), ('BALL', 'Bouncing-Ball.lst'),
    ('STARSHIP', 'Starship.lst'), ('LIFELAB', 'Life-Lab.lst'), ('LIFE', 'Game-of-Life.lst'),
    ('SORTS', 'Sort-Visualiser.lst'), ('ELIZA', 'ELIZA.lst'), ('BANNER', 'Banner.lst'), ('PI', 'Pi-Spigot.lst'),
    ('PRIMES', 'Prime-Gen-v07.lst'), ('CALC', 'Simple-Calc-8.lst'), ('SEABATTL', 'Seabattle.lst'),
    ('CANNON', 'CanonBall-Solo.lst'), ('CLOCK', 'Big-Clock-v3.lst'),
    ('ORBIT', os.path.join(WEB, 'downloads', 'Stellar-Orbit.lst')), ('MAZE', os.path.join(WEB, 'downloads', 'Maze.lst')),
    ('MAZERACE', os.path.join(WEB, 'downloads', 'MazeRace.lst')),
    ('DICE', os.path.join(WORK, 'SC', 'examples', 'dice.lst')),
    ('WALK', os.path.join(WORK, 'SC', 'examples', 'walk.lst')),
]

TEST_SH = b'''echo "Testing the batch feature"
echo "1"
echo "2"
echo "3"
exit
'''

README = b'''LTOS 0.6 - LiteOS for the Elf2K, running in your browser.

The real kernel, shell and programs, on an emulated RCA 1802 with a CF card.
Some things to try:
  HELP              every command          HELP SCRIPTS   what a script can do
  DIR /BIN          the programs           TYPE DEMO.SH   a shell script
  DEMO you          run DEMO.SH            SH -x TEST     each line as it runs
  LTWRITER DOCS/LETTER.TXT  the word processor (^K: its keys)
  STWRITER DOCS/BOOK.TXT    Lite-Writer 3: a 20 KB file, a part at a time
  LTCALC DOCS/BUDGET        a small spreadsheet (= starts a formula)
  NANO DOCS/BOOK.TXT        a small editor; ^S saves, ^Q leaves (^K: keys)
  GALAXIA           a game (Esc quits)     ZPLAY /GAMES/ZORK1   Zork I
  EROFF EROFF.RF    a small nroff: plain text made into pages
  DIR /BIN | GREP PRG | WC     a pipe (HELP PIPE): SORT, UNIQ, AWK ... too
  AWK '{ s += $2 } END { print s }' DOCS/SALES.TXT
  PLAY -s 3 /MUSIC/ODE      music on Q: press Sound, clock Elf2K (3 MHz)
  CONTACTS  an address book   LTPLAN  a planner   SC PRIMES  Tiny Stellar C
  CC /SRC/MEMVERSE, then ASM /SRC/MEMVERSE   C compiled on the 1802
  ECHO hello > HI.TXT ; TYPE HI.TXT ; FSCK
Changes you make stay in this browser. "Restore the card" puts every file back.
Free software (GPL-3.0-or-later); programs you compile with SC or CC are yours.
'''

LETTER = b'''Dear reader,

This letter lives on an emulated CompactFlash card, in a FAT16 folder called
DOCS. LTOS reads and writes it a 512-byte sector at a time, exactly as it does
on Craig's Elf2K.

LTWRITER is the word processor, in 1802 code: word wrap, outlines, spelling
and more. Ctrl-K shows its keys; Ctrl-S writes the letter back onto the card,
and Ctrl-Q leaves.

Best wishes,
The 1802
'''

BUDGET = (b'A1 Item\nB1 Cost\nC1 Qty\nD1 Total\nA2 Paper\nB2 4.25\nC2 3\nD2 =B2*C2\nA3 Ink\nB3 18.50\nC3 2\nD3 =B3*C3\n'
          b'A4 Stamps\nB4 0.73\nC4 20\nD4 =B4*C4\nA6 Sum\nD6 =SUM(D2:D4)\nA7 Average\nD7 =AVG(D2:D4)\nA8 Largest\nD8 =MAX(D2:D4)\n')
BOOK = b''.join(b'Line %04d of a long document: STWRITER holds one part at a time.\n' % i for i in range(1, 341))

SALES = b'''north 120
south 75
east 210
west 95
north 60
east 40
'''

CONTACTS = (                                     # CONTACTS's book on the web card: made-up people, for the gallery
    b'NAME: Ada Byrne\r\nADDRESS: 4 Harbour Row\r\nCITY: Cobh\r\nSTATE/CO: Cork\r\nPOSTCODE: P24 X123\r\n'
    b'COUNTRY: Ireland\r\nTEL: 021 555 0101\r\nEMAIL: ada@example.com\r\nBDAY: 03-14\r\nNOTE: Elf club secretary\r\n\r\n'
    b'NAME: Ben Carter\r\nADDRESS: 12 Mill Lane\r\nCITY: York\r\nPOSTCODE: YO1 7AB\r\nCOUNTRY: England\r\n'
    b'TEL: 01904 555 0172\r\nEMAIL: ben@example.com\r\nNOTE: Lends the logic analyser\r\n\r\n'
    b'NAME: Clara Duffy\r\nADDRESS: 7 Station Road\r\nCITY: Galway\r\nSTATE/CO: Galway\r\nPOSTCODE: H91 Y456\r\n'
    b'COUNTRY: Ireland\r\nTEL: 091 555 0133\r\nBDAY: 11-02\r\n\r\n'
    b'NAME: Dan Evans\r\nADDRESS: 220 Elm Street\r\nCITY: Dayton\r\nSTATE/CO: OH\r\nPOSTCODE: 45402\r\n'
    b'COUNTRY: USA\r\nTEL: 937 555 0148\r\nEMAIL: dan@example.com\r\nNOTE: Has a spare 1802\r\n\r\n'
    b'NAME: Eve Flynn\r\nADDRESS: 3 Quay Street\r\nCITY: Kinsale\r\nSTATE/CO: Cork\r\nPOSTCODE: P17 Z789\r\n'
    b'COUNTRY: Ireland\r\nTEL: 021 555 0190\r\nEMAIL: eve@example.com\r\nBDAY: 07-21\r\n\r\n')

TODO = (b'[ ] 2027-01-08 ! Order more CF cards\r\n[ ] 2027-01-15   Club meeting: demo LTOS\r\n'
        b'[ ] 2027-02-01   Back up the 32 MB card\r\n[x] 2026-12-01   Solder the RTC battery holder\r\n'
        b'[ ]              Write a song for PLAY\r\n[ ]              Try CPU 25% on GALAXIA\r\n')

AGENDA = (b'weekly Mon 19:30 Elf club on the radio\r\nweekly Wed 10:00 Market day\r\nweekly Fri 20:00 Chess with Ben\r\nweekly Sun 11:00 Church\r\n'
          b'monthly 1 Back up the card\r\n2027-01-15 19:00 Club meeting: demo LTOS\r\nyearly 03-17 St Patrick\'s Day\r\n')


def add_files(m):
    os.makedirs(os.path.join(m, 'BIN'), exist_ok=True)
    os.makedirs(os.path.join(m, 'DOCS'), exist_ok=True)
    for n in os.listdir(m):                                         # every program into /BIN, as RECV SYSTEM puts them
        if n.upper().endswith('.PRG'):
            os.rename(os.path.join(m, n), os.path.join(m, 'BIN', n))
    for name, lst in APPS:
        p = lst if os.path.isabs(lst) else os.path.join(SAMPLES, lst)
        open(os.path.join(m, 'BIN', name + '.STL'), 'wb').write(build.stl_of(open(p, encoding='latin1').read()))
    open(os.path.join(m, 'TEST.SH'), 'wb').write(TEST_SH)
    open(os.path.join(m, 'DEMO.SH'), 'wb').write(open(os.path.join(LTOS, 'examples', 'DEMO.SH'), 'rb').read())
    open(os.path.join(m, 'EROFF.RF'), 'wb').write(open(os.path.join(LTOS, 'examples', 'EROFF.RF'), 'rb').read())
    open(os.path.join(m, 'PRIMES.SC'), 'wb').write(open(os.path.join(LTOS, 'examples', 'PRIMES.SC'), 'rb').read())   # SC PRIMES
    open(os.path.join(m, 'README.TXT'), 'wb').write(README)
    os.makedirs(os.path.join(m, 'BIBLE'), exist_ok=True)
    shutil.copyfile(os.path.join(WORK, 'BIBLE', 'MEMVERSE.txt'), os.path.join(m, 'BIBLE', 'MEMVERSE.TXT'))
    open(os.path.join(m, 'LICENSE.TXT'), 'wb').write(open(os.path.join(WORK, 'COPYING'), 'rb').read().replace(b'\n', b'\r\n'))
    os.makedirs(os.path.join(m, 'MUSIC'), exist_ok=True)              # PLAY's songs (RECV SYSTEM leaves them in the root:
    for n in os.listdir(m):                                         #  in /MUSIC, as SYSRX puts them)
        if n.upper().endswith('.MUS'): os.remove(os.path.join(m, n))
    for f in sorted(os.listdir(os.path.join(LTOS, 'music'))):
        if f.upper().endswith('.MUS'): shutil.copyfile(os.path.join(LTOS, 'music', f), os.path.join(m, 'MUSIC', f.upper()))
    os.makedirs(os.path.join(m, 'SRC'), exist_ok=True)                # the Tiny Stellar C examples, in /SRC as SYSRX puts them
    for name, d in build.srcfiles():
        f = name[:8].decode().strip() + '.' + name[8:].decode().strip()   # (.SC .C .MK, XRAY's lessons .ASM)
        if os.path.exists(os.path.join(m, f)): os.remove(os.path.join(m, f))
        open(os.path.join(m, 'SRC', f), 'wb').write(d)
    os.makedirs(os.path.join(m, 'BASIC'), exist_ok=True)              # RCBASIC's games (and Werewolves' text), as SYSRX puts them
    for name, d in build.basfiles():
        f = name[:8].decode().strip() + '.' + name[8:].decode()
        if os.path.exists(os.path.join(m, f)): os.remove(os.path.join(m, f))
        open(os.path.join(m, 'BASIC', f), 'wb').write(d)
    shutil.copyfile(os.path.join(WORK, 'SC', 'native', 'MEMVERSE.C'), os.path.join(m, 'SRC', 'MEMVERSE.C'))   # CC's first example
    open(os.path.join(m, 'DOCS', 'LETTER.TXT'), 'wb').write(LETTER)
    open(os.path.join(m, 'DOCS', 'SALES.TXT'), 'wb').write(SALES)
    open(os.path.join(m, 'DOCS', 'BOOK.TXT'), 'wb').write(BOOK)
    shutil.copyfile(os.path.join(LTOS, 'docs', 'CHRISTMS.TXT'), os.path.join(m, 'DOCS', 'CHRISTMS.TXT'))   # A Christmas Carol
    os.makedirs(os.path.join(m, 'MAN'), exist_ok=True)                # the user manuals, in /MAN as SYSRX puts them (the
    for name, d in build.manfiles():                                  #  installer's bundle leaves them in the root)
        f = name[:8].decode().strip() + '.MAN'
        if os.path.exists(os.path.join(m, f)): os.remove(os.path.join(m, f))
        open(os.path.join(m, 'MAN', f), 'wb').write(d)
    os.makedirs(os.path.join(m, 'GAMES'), exist_ok=True)              # ZPLAY's stories
    for p, d in build.stories(): open(os.path.join(m, p.lstrip('/')), 'wb').write(d)
    os.makedirs(os.path.join(m, 'BIN', 'RAW'), exist_ok=True)         # raw 1802 programs: 1802, XRAY's P, and where its W saves
    for f in sorted(os.listdir(os.path.join(LTOS, 'raw'))):
        if f.upper().endswith('.BIN'): shutil.copyfile(os.path.join(LTOS, 'raw', f), os.path.join(m, 'BIN', 'RAW', f.upper()))
    os.makedirs(os.path.join(m, 'PLANS'), exist_ok=True)              # LTPLAN's example projects
    for f in sorted(os.listdir(os.path.join(LTOS, 'plans'))):
        if f.upper().endswith('.PLN'): shutil.copyfile(os.path.join(LTOS, 'plans', f), os.path.join(m, 'PLANS', f.upper()))
    open(os.path.join(m, 'DOCS', 'BUDGET.CLC'), 'wb').write(BUDGET)
    open(os.path.join(m, 'CONTACTS.TXT'), 'wb').write(CONTACTS)      # CONTACTS's and TODO's own files, with made-up entries
    open(os.path.join(m, 'TODO.TXT'), 'wb').write(TODO)
    open(os.path.join(m, 'AGENDA.TXT'), 'wb').write(AGENDA)          # AGENDA's events (TODAY reads them too)
    for p, d in build.spell_files():                                  # SPELL's (and LTWRITER's Alt-S) English words: not in
        os.makedirs(os.path.join(m, os.path.dirname(p).lstrip('/')), exist_ok=True)     #  the bundle (170 KB), so here
        open(os.path.join(m, p.lstrip('/')), 'wb').write(d)
    bible = build.bible_files() + [('/BIBLE/' + n, open(os.path.join(WORK, 'BIBLE', n), 'rb').read())
                                   for n in ('IRISH.IDX', 'IRISH.WRD', 'IRISH.TXT')]
    for p, d in bible:                                                # VERSE, SEARCH, the King James and Irish Bibles
        os.makedirs(os.path.join(m, os.path.dirname(p).lstrip('/')), exist_ok=True)     #  (12 MB: big cards only)
        open(os.path.join(m, p.lstrip('/')), 'wb').write(d)
    sys.path.insert(0, os.path.join(WORK, 'tools'))                   # the card layout template (LTOS/layout.txt):
    import card_layout                                                #  /BIN/GAMES, /BIN/OFFICE, /BIN/SYSTEM ...
    card_layout.arrange_dir(m, say=lambda *a: None)
    for junk in ('.fseventsd', '.Spotlight-V100', '.Trashes'):        # what the Mac leaves on a volume
        shutil.rmtree(os.path.join(m, junk), ignore_errors=True)
    for d, ds, fs in os.walk(m):
        for f in fs:
            if f.startswith('._'): os.remove(os.path.join(d, f))


def main():
    kimg, ksyms = build.kernel()
    mem, syms, boot = build.build(kimg)
    t = __import__('datetime').datetime.now()                         # a clock, so LTOS dates the files it saves (with none:
    rtc = P3.clock(t.year - 2000, t.month, t.day, t.hour, t.minute, t.second)                         #  1999-12-31)
    cf, e2k, st = P1.installed_full(mem, SECTORS, rtc=rtc)
    img, _ = P2.mac(V.image(cf, SECTORS), add_files)
    import tempfile, card_layout                                      # the manuals and help read-only (PROTECT)
    with tempfile.NamedTemporaryFile(suffix='.img', delete=False) as f: f.write(img)
    card_layout.protect_image(f.name, say=lambda *a: None, check=False)
    img = open(f.name, 'rb').read(); os.unlink(f.name)
    rc, _ = P2.fsck_free(img)
    assert rc == 0, 'fsck_msdos: %d' % rc
    used = [(l, img[l * 512:(l + 1) * 512]) for l in range(SECTORS) if any(img[l * 512:(l + 1) * 512])]
    out = bytearray(b'LTCD' + struct.pack('<II', SECTORS, len(used)))
    for l, s in used: out += struct.pack('<I', l) + s
    os.makedirs(os.path.join(WEB, 'ltos'), exist_ok=True)
    with open(os.path.join(WEB, 'ltos', 'ltos-card.bin.gz'), 'wb') as f:      # gzipped (the Bibles: 14 MB -> ~5):
        f.write(__import__('gzip').compress(bytes(out), 9, mtime=0))          #  the page unpacks it (DecompressionStream)
    if os.path.exists(os.path.join(WEB, 'ltos', 'ltos-card.bin')): os.remove(os.path.join(WEB, 'ltos', 'ltos-card.bin'))
    m, s = build.assemble('webbios')
    bios = bytearray(b'\xFF' * 0x8000)
    for a, b in m.items(): bios[a - 0x8000] = b
    js = ('// webbios.js - written by build/gen_ltos.py from LTOS/webbios.asm: our own stand-in for the Elf2K ROM\n'
          '// ($8000-$FFFF), base64. Not the Spare Time Gizmos ROM.\n'
          'window.LTOS_WEBBIOS = "%s";\n' % __import__('base64').b64encode(bytes(bios)).decode())
    open(os.path.join(WEB, 'js', 'webbios.js'), 'w').write(js)
    print('ltos-card.bin.gz: %d sectors used of %d, %d bytes (gzipped %d); webbios.js: %d bytes of code'
          % (len(used), SECTORS, len(out), os.path.getsize(os.path.join(WEB, 'ltos', 'ltos-card.bin.gz')), len(m)))


if __name__ == '__main__':
    main()
