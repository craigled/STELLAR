# STELLAR, Stellar C and LTOS

Software for the RCA COSMAC 1802, a microprocessor from 1976, running on a COSMAC Elf 2000 (the "Elf2K") from Spare Time Gizmos. By Craig Ledbetter.

- **STELLAR** is a multitasking virtual machine: four programs at once on one 1802.
- **Stellar C** is a small C-like language that compiles to STELLAR.
- **LTOS** (LiteOS) is a disk operating system with a Unix-like shell, on a CompactFlash card.

You don't need any hardware to try them:

- In a browser: https://stellar-1802.dev
- In the Emma 02 emulator: see "Running on Emma 02" below.

Current versions: STELLAR firmware V0061.39, LTOS 0.6.

## STELLAR

"System for Time-shared Execution on Low-Level Architecture Resources"

STELLAR sits between the bare chip and your program. A STELLAR program is a list of commands, one byte each plus any operands, and STELLAR's firmware carries them out. The firmware is about 12 KB of 1802 machine code at the bottom of RAM, and it was written directly in hex, with no assembler.

The 1802 has sixteen 16-bit registers, but no stack instructions, no call or return, no multiply and no divide. STELLAR gives its programs all of those, as 198 commands.

What it can do:

- **Run four programs at once.** Each runs in its own virtual machine (VM), with its own registers, stacks, labels and 4 KB program block. A scheduler gives each VM a few commands in turn, and a VM waiting for a key gives up its turn.
- **Let VMs work together.** A shared page, the CIDP, lets VMs watch and signal each other. One VM can start, pause, stop or reach into another.
- **Do real arithmetic.** 16- and 32-bit add, subtract, multiply and divide, and 8-digit decimal conversion in both directions.
- **Handle text and screens.** Strings, a VT100 terminal, keys, and number printing.
- **Use the hardware.** The front panel switches and display, the Q output, EF inputs, I/O ports and the real-time clock.
- **Go fast when needed.** One command, RUNMC, runs raw 1802 code and comes back, about a hundred times faster than the same work in commands.
- **Help you debug.** Error codes for each VM and a trace mode.
- **Run bigger programs.** A program can take a second or third 4 KB block.

Dozens of programs have been written for it and run on the real machine: games (Freefall, Galaxia, Snake, Bounce, Breakout, Mazes), STELLAR Orbit (an Apollo 7 flight on three VMs), Lite-Writer (a word processor), calculators, Mandelbrot sets, Morse code sending and receiving, a Life race, and a job scheduler.

## Stellar C

Stellar C is a small C-like language that compiles straight to STELLAR commands. The compiler is written in Python, and it also runs in the browser on the Stellar C page.

    u16 n;
    void main() {
        for (n = 1; n <= 5; n++) {
            printu(n * n);
            putc(13); putc(10);
        }
    }

What it can do:

- **The usual language:** functions, parameters and local variables, `if`, `while`, `for`, `switch`, and expressions with C's operators.
- **Types:** `u8`, `u16` and signed `i16`, with arrays and strings.
- **Terminal and keyboard:** cursor positioning, formatted numbers, reading a key or a whole line.
- **The Elf2K itself:** the front panel, Q, EF lines, the clock, and random numbers.
- **Several tasks at once:** a program can run as tasks on STELLAR's VMs, each with a share of the chip.
- **Speed when you want it:** `asm { }` for inline STELLAR commands, and `native { }` for inline 1802 code.
- **Output for real hardware:** a `.lst` file of hex lines to load into an Elf2K. LTOS can take the same file with `RECV NAME.STL` and run it as an app.

The Stellar C guide on the website teaches the language from the first program upward, with a Try It link for each example.

## LTOS

LTOS is a disk operating system for the Elf2K. It boots from a CompactFlash card with a FAT16 file system, so a PC, Mac or Linux machine can read the same card. The kernel is about 10 KB of 1802 code.

What it can do:

- **Files and folders:** DIR, TYPE, COPY, MV, REN, RM, MKDIR, RMDIR, CD, PWD, TREE and FIND, with paths and wildcards.
- **A trash folder:** DELETE moves files to /TRASH, and EMPTY deletes them for good.
- **Hidden files:** HIDE keeps a file out of DIR, and DIR -h shows it again.
- **Text tools:** GREP, SORT, UNIQ, WC, HEAD, TAIL, CAT, NL, EROFF (a small nroff) and DEROFF, which takes the formatting back out.
- **Finding a command:** HELP -f and a word lists the commands that do it (`HELP -f rename`).
- **Knowing your files:** FILE tells what a file is from what is in it, DU shows how much each folder holds, and APPS lists the STELLAR apps (or, with -P, the programs) with their sizes and versions.
- **Time:** CAL shows a calendar as Unix cal does, today marked; SLEEP waits a number of seconds, timed by the clock card.
- **Versions and notes:** SNAP keeps versions of the documents in /DOCS and puts one back; NOTE keeps quick dated notes and shows those of a day or a range of days.
- **A login password, if you want one:** PASSWD sets it, LTOS asks for it when it starts, and LOGOUT goes back to the question. It keeps out a passer-by; nothing on the card is encrypted.
- **Welcome screen:** SPLASH shows the Stellar LTOS welcome and each group of programs in turn, timed by the clock card; `SPLASH -l` loops until Esc or Ctrl-X. What it shows is the text file /BIN/SPLASH.DEF. It is written in Tiny C: /SRC/SPLASH.C.
- **awk:** AWK is awk written in 1802 code.
- **Editors:** NANO, a small editor in the style of GNU nano, written from scratch in 1802 code and not part of the GNU project; LTWRITER, a word processor in 1802 code (word wrap, outlines, spelling, up to 60,000 bytes); Lite-Writer 3 (STWRITER) on STELLAR, for files up to 60 KB.
- **Word processing:** LTWRITER, built on NANO's code: numbered outlines, undo and redo, find and replace, word wrap, bookmarks and a spelling check (Alt-S). SPELL checks a file at the prompt against /LIB/ENGLISH.DIC, about 45,000 English words from SCOWL (its notice is in the file and in LTOS/spell/SCOWL-COPYRIGHT.txt).
- **Spreadsheet:** LTCALC, in 1802 code: 256 columns (A-IV) by 254 rows, any 256 cells of them filled, the screen scrolling, two decimals, formulas with SUM, AVG, MIN, MAX and COUNT, saved as plain text; it reads CSV files and writes its values as CSV; ^D draws a column as bars; ^C copies a cell, a row or a column and ^V pastes it, formulas following.
- **Numbers:** CALC works out a sum, SEQ counts, and CHART draws bars or a line from the numbers in a file or a pipe (`DU / | CHART -c 1 -n 5`).
- **Music:** PLAY plays tunes on the Q output, from text files of notes (C D E, sharps, lengths, rests, octaves, tempo); `-s 1.79` sets it for a slower Elf2K's clock. Songs are in /MUSIC, and `LTOS/tomus.py` makes more from ABC, MIDI, RTTTL or BASIC music found on the internet.
- **Morse code:** MORSE sends a file or typed lines as Morse on the Q output, and receives Morse from a key or a sound detector on an EF line, learning the sender's speed. EARTEST checks a sound detector: how soon it hears a tone, how much of it, and at which pitch it hears best.
- **A shell:** line editing with the last command recalled, `>` and `>>` on any command, scripts with variables, `if`, loops, functions, `case` and `$(command)`.
- **make:** MAKE remakes the files that are older than what they are made from, by the rules in a MAKEFILE (variables, `$@ $< $^`, `.PHONY`), as Unix make does.
- **Learning the 1802:** XRAY runs a small program in a simulated 1802 in slow motion and shows the inside of the chip: the registers, D, DF, P, X, the ALU and the byte on its way, each instruction explained in words. Nine lessons to watch (sources in /SRC), guided lessons where you type the program yourself (text files in /LESSONS/XRAY, so you can write your own), an empty 1802 for your own code, saved in /BIN/RAW with W, or your own program; the Elf2K's IN button and switches work in it, and with O its LEDs and Q light too; `XRAY -m STELLAR` shows the STELLAR virtual machine the same way, with nine lessons of its own; MAN XRAY is its manual.
- **An assembler:** ASM turns 1802 assembly into a program on the Elf2K itself, taking the same source as the a18 assembler LTOS is built with (it makes most of LTOS's own programs byte for byte).
- **A C compiler:** SC compiles Tiny Stellar C (16-bit numbers, functions, if/while/for, arrays) into a STELLAR app on the Elf2K itself; `SC PRIMES` makes PRIMES.STL from PRIMES.SC, then `PRIMES` runs it.
- **A native C compiler:** CC compiles a small C (Tiny Stellar C, with byte arrays and reading files a byte or a line at a time) into 1802 code on the Elf2K itself: `CC MEMVERSE` makes MEMVERSE.ASM from MEMVERSE.C, `ASM MEMVERSE` makes the program. Its programs run 5 to 20 times as fast as STELLAR apps. FORM.LIB gives them menus and forms, CLOCK.LIB the clock, and nine LTOS commands written in C (CAT, DATE, TIMER ...) are in /SRC to learn from. `SC/tsn.py` is the same compiler on a PC, line for line.
- **BASIC:** RCBASIC is Mike Riley's Rc/Basic Level II, made to run under LTOS, with SAVE and LOAD on the card.
- **An address book:** CONTACTS keeps names, addresses, phone numbers, birthdays and notes in a plain text file, finds them by any word (or a word in one field, such as CITY), and changes or deletes them.
- **Moving files:** XFER sends files of any size to and from a PC/Mac/Linux with error checking. RECV and SEND use plain Intel HEX.
- **Looking after the card:** FSCK checks it, FREE shows the space, and DISKINFO reports everything about the card.
- **Running STELLAR:** type an app's name, such as GALAXIA, and LTOS loads the STELLAR firmware and the app. Esc comes back to LTOS.

Type HELP at the prompt for every command, or HELP NAME for one. RUNNING shows a man in white blocks, in 1802 code, and WALK is the same man as a STELLAR app. Esc stops either. MEMVERSE shows a random verse from /BIBLE/MEMVERSE.TXT.

## The website: stellar-1802.dev

Everything on the site runs the real firmware on an emulated 1802 in your browser. Nothing to install.

- **Home:** four STELLAR programs running at once, with the chip's memory lit up beside them.
- **The machine:** what STELLAR is, how it works and what it runs on.
- **Architecture:** the memory map, registers, calls and how multitasking is built.
- **VM Core:** one VM's 256 bytes of state, live, as a program runs.
- **Simulator:** load a program and run it, or step one command at a time and watch every bit change on an LED console. Also has the firmware and programs to download for a real Elf2K.
- **Multitasking:** watch the scheduler hand the chip from VM to VM.
- **Opcodes:** every command, with worked examples that were all run on the firmware. Click a description to see them.
- **Apps:** the programs, with pictures. Click one to run it in the Simulator, then click the terminal to use the keyboard.
- **Stellar C:** write, compile and run a program. The guide is linked from there.
- **LTOS:** the real LTOS booting from a simulated card, with a list of things to try. Changes you make are kept in your browser, Restore puts the card back, and you can download the whole card as an image.

Tip: the LTOS page runs at 10 times the Elf2K's speed. Choose Elf2K to feel the real machine.

## Running on Emma 02

[Emma 02](https://www.emma02.hobby-site.com) is Marcel van Tongeren's emulator for 1802 computers, and it includes the Elf 2000. LTOS runs on Emma 02 V2.00, including STELLAR and its apps.

**Get the kit:** download `LTOS-for-Emma02.zip` from the LTOS page of the website. It holds:

| File | What it is |
|---|---|
| `ltos-card.ide` | The card image |
| `ltos.xml` | The Elf 2000 setup: ROM, card, terminal, clock and sound |
| `rtcdump.bin` | A starting clock file |
| `README.txt` | Short install notes |

**Install:** find your Emma 02 data folder, the one holding the `Elf2K` and `Xml` folders. On a Mac it is usually `Emma 02` in your home folder. Then copy:

- `ltos-card.ide` into `Elf2K/`
- `ltos.xml` into `Xml/Elf2K/`
- `rtcdump.bin` into `Elf2K/`, unless your Elf 2000 already starts and shows its banner. See "If it doesn't work".

**Run:**

1. Start Emma 02 and choose COSMAC Elf 2000.
2. Set XML to `ltos.xml`.
3. Check that IDE 0 says `ltos-card.ide` and that the ROM is `Elf2Kv112.bin`.
4. Press Start.
5. Click in the VT 100 window and press Enter. The ROM's banner and `>>>` appear.
6. Type `BOOT` and press Enter. You are at the `LTOS>` prompt.

Try `HELP`, `DIR /BIN`, `RUNNING`, `WALK`, `GALAXIA` or `DISKINFO`.

**Sound:** `ltos.xml` turns on Q as a 700 Hz tone, using Emma's Q sound setting. Emma's own Elf 2000 UART setup has no sound, so Q is silent there. To add it to another setup, put this in the XML file:

    <sound type="q">
        <hw>700</hw>
    </sound>

**Moving files on and off the card:** close Emma 02 first, because LTOS keeps part of the disk in memory. `ltos-card.ide` is a raw card image with a FAT16 partition 32,768 bytes (64 sectors) in. Names must be 8.3.

- Mac: `hdiutil attach -imagekey diskimage-class=CRawDiskImage ltos-card.ide`
- Linux: `sudo mount -o loop,offset=32768 ltos-card.ide /mnt`
- Windows: use a tool that mounts raw images, such as OSFMount.

Delete any hidden files your computer adds before you unmount it. Keep a copy of the image, because Emma 02 writes to it.

**If it doesn't work:**

| What you see | What to do |
|---|---|
| Blank terminal, panel stuck showing 74 | The clock file is missing or empty. Copy `rtcdump.bin` into `Elf2K/`, or tick Clear non-volatile RTC, then start again. |
| Keys do nothing | Click in the VT 100 window. It must be the front window. |
| `?DRIVE ERROR` at BOOT | Press Reset and type `BOOT` first. `SHOW IDE` before `BOOT` caused this here. |
| No `IDE Master` line in the banner | IDE 0 isn't finding the file. Check that `ltos-card.ide` is in `Elf2K/`. |
| No sound | Check that the Volume slider isn't at zero, and that you are using `ltos.xml`. |

DISKINFO shows the file name as the card's model and 26 MB as its size. That comes from Emma's disk settings, and the card image itself is about 8 MB.

## How it got here

STELLAR is a project started back in 2020 (Covid days) to make the 1802 microprocessor into a gradually more powerful computer system that included advanced math capabilities and multitasking. The firmware was written by hand, in hex. The dates below come from the project's git history, which starts in February 2026.

- **February 2026:** Audits of the firmware, command group by command group, fixed the math, tests, jumps and conversions.
- **July:** Work moved into one project. Indexed arrays (READIDX and WRITEIDX) were designed, and Morse code, the Mandelbrot set and Banner appeared.
- **August:** Lite-Writer grew into a real word processor. SETSIZE let a program take more than one block. The website began.
- **September:** The firmware was put in strict order and every command was swept for faults. V0061.27 to V0061.33 were verified on the real Elf2K. Freefall ran, and on 29 September Stellar C compiled its first programs.
- **Early October:** V0061.35 added the real-time clock command. Cron, a job scheduler, and the Lunar Mission (later STELLAR Orbit) arrived.
- **12 October:** LTOS began as a CompactFlash driver, boot sector and serial installer.
- **Later in October:** LTOS gained folders, the line editor, its tools, FSCK and XFER, then AWK, the shell with scripts, EROFF, Lite-Writer 3 and NANO. V0061.36 added one-shot absolute addressing and register-based array access, and LTOS 0.5 became the main line. Stellar C gained multitasking, and LTOS joined the website.
- **November:** Every command got worked examples on the Opcodes page. A review of the test programs led to V0061.37, which uses all 32 bits of the Math Accumulator everywhere, converts 8 digits both ways, and fixes indirect jumps. LTOS gained DELETE, EMPTY, RUNNING and progress dots, and now runs on Emma 02.
- **Later in November:** LTOS gained a spreadsheet, PLAY, MORSE, MAKE, an assembler (ASM), CRON, the LC file manager and three games in 1802 code; the Elf2K card tool came for Mac, Windows and Linux. On 28 November RCBASIC arrived, and CC, a C compiler that runs on the Elf2K itself.
- **December:** LTOS gained manuals (MAN), logins, an IDE, a new word processor in 1802 code, SAY and XRAY. On 26 December LTOS 0.6 brought pipes between commands, such as `DIR /BIN | GREP PRG | WC`; on the 28th came DU, SEQ, CALC, CHART, `HELP -f`, XRAY for STELLAR, and bar charts inside LTCALC.

The website keeps the full list, by date, on its [What's new](https://stellar-1802.dev/news.html) page.

## Ideas for the future

**STELLAR**

- Convert the DA remainder in CVT2HEX, the one known gap in the 8-digit work.
- Write up the rules for decimal mode and the Overflow flag.
- Add floating point as firmware commands, building on the work in Calc and SAWK.
- A debugger that runs from the terminal: breakpoints, single step and watching a VM's registers.
- Use more of the 1802's successors, such as the 1805's extra instructions, for speed.

**Stellar C**

- A standard library for strings and file access.
- Structs, and long (32-bit) numbers using the Math Accumulator.
- Writing files from C programs (CC's programs can read them now).
- Better error messages that point at the line and show what was expected.

**LTOS**

- Long file names, read at least, for files from other computers.
- A full-screen file browser, and an UNDELETE that restores from /TRASH.
- More awk: decimals in AWK, as SAWK has on STELLAR.
- Networking or remote access to the Elf2K over its serial port, perhaps through a Wi-Fi bridge.
- Run LTOS programs and STELLAR apps side by side.

**The website and Emma 02**

- Pace the web terminal at the real baud rate, so that programs like RUNNING look as they do on hardware.
- Finish the History section on the site.
- Offer the kit to the Emma 02 project, and report the clock start-up problem.
- A short video of each program on the real Elf2K.

## License

Copyright (C) 2026 Craig Ledbetter.

LTOS, the STELLAR firmware, the Stellar C compiler and the programs here are free software: you can use, change and share them under the GNU General Public License, version 3 or any later version (GPL-3.0-or-later). They come with no warranty. The full text is in `COPYING`, and on the card as `LICENSE.TXT`.

**Programs you compile are yours.** The Stellar C compiler and CC, the C compiler of LTOS, copy some of their library routines into your program, so an exception (`COPYING.EXCEPTION`) lets you use what they produce on any terms you like.

The source of LTOS is in the `LTOS` folder; the Stellar C compiler in `SC` (`scc.py`, with its tests and examples, and `tsc.py`, the Tiny Stellar C that LTOS's SC.PRG matches byte for byte; it uses `Firmware-Math/mini.py`, `Firmware-Math/stellar_ops.py` and `tools/stellar_disasm.py`), and the same compiler for the browser in `web/sc`; CC, the C compiler that runs on the Elf2K, in `LTOS/cc.asm` with its runtime `LTOS/cc.lib`, and the same compiler for a PC in `SC/tsn.py`; the Elf2K card tool in `tools` (see `tools/README.md`); and the programs in `APPLICATIONS` and `web/samples`.

The documentation, including this README and the Stellar C guide, is under the Creative Commons Attribution-ShareAlike 4.0 licence (CC BY-SA 4.0).

Some things here belong to others and have their own terms: the Elf2K ROM (Spare Time Gizmos, not included), Emma 02 (Marcel van Tongeren) and Pyodide, which the website loads to run the compiler in the browser. Rc/Basic (`LTOS/rcbasic.asm`, RCBASIC.PRG on the card) is Mike Riley's, under the terms in that file, not the GPL: free to use, change, copy and share with his notice kept, but not in anything sold without his permission.

## Thanks

To Spare Time Gizmos for the Elf 2000, Mike Riley for the ElfOS BIOS, Marcel van Tongeren for Emma 02, and everyone keeping the 1802 alive. The Elf2K ROM belongs to Spare Time Gizmos and is not included here.
