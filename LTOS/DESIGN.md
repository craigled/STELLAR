# How LTOS is designed

LTOS (LiteOS) is a small disk operating system for Craig Ledbetter's Elf2K, an RCA 1802 computer. It runs at about
3 MHz, with 32 KB of RAM, a Disk/UART/RTC card and a CompactFlash card. It is written in plain 1802 assembly (the
a18 assembler) and needs no other operating system. Its card is an ordinary FAT16 disk, so a Mac or PC can read
and write the same card.

This guide explains how the pieces fit together and why they are built the way they are. The source files carry
the details. Each one starts with a header that says what it does, and each routine has a comment above it giving
its inputs, its outputs and the registers it uses.

Contents:
1. [The aims](#1-the-aims)
2. [The files](#2-the-files)
3. [The card](#3-the-card)
4. [Starting up: the boot chain](#4-starting-up-the-boot-chain)
5. [Memory](#5-memory)
6. [Calls and registers](#6-calls-and-registers)
7. [The kernel](#7-the-kernel)
8. [The CompactFlash driver and the Elf2K's quirks](#8-the-compactflash-driver-and-the-elf2ks-quirks)
9. [FAT16](#9-fat16)
10. [Output to a file](#10-output-to-a-file)
11. [Programs](#11-programs)
12. [Living with STELLAR](#12-living-with-stellar)
13. [The installer](#13-the-installer)
14. [Putting the system on a card](#14-putting-the-system-on-a-card)
15. [Building and testing](#15-building-and-testing)
16. [A short history](#16-a-short-history)

---

## 1. The aims

* **A card that any computer can read.** A file saved on the Elf2K opens on the Mac, and the other way round. LTOS
  therefore uses FAT16 as it is, not a format of its own. `fsck_msdos` on the Mac must find nothing wrong after
  anything LTOS does; the tests check that every time.
* **A small kernel and many programs.** The kernel does only what every command needs: the prompt, finding and
  running programs, reading and writing files, the card driver and the redirection. Everything else, from DIR to
  the C compiler, is a program on the card. Each one is loaded when it is typed and thrown away when it ends.
* **Nothing lost when the power goes.** Writes are made in an order that can lose at most the file being written.
  The installer leaves a card unbootable, never half-booting, if it is stopped partway.
* **STELLAR comes first.** The Elf2K's STELLAR firmware (the virtual machine) lives in RAM. LTOS must be able to
  give it back exactly as it was. See [section 12](#12-living-with-stellar).
* **Work on the real machine, not just in the simulator.** Every hardware oddity found on Craig's Elf2K is handled
  in the driver and explained where it is handled. See [section 8](#8-the-compactflash-driver-and-the-elf2ks-quirks).

## 2. The files

The core, in the order a card meets it:

| File | Lines | What it is |
|---|---|---|
| `ltos.inc` | 65 | Register names, the BIOS's vectors, the card's ports, the fixed addresses every program shares |
| `kapi.inc` | 27 | The kernel's calls for programs (the jump table at `$0309`) |
| `boot.asm` | 129 | The boot sector (LBA 0): loads the kernel and checks it |
| `bread.asm` | 75 | A small sector read for the boot sector and MON's stub |
| `kernel.asm` | 2,064 | The kernel: its SCRT, the prompt, the line editor, finding and running programs, STELLAR's sectors |
| `ide.asm` | 378 | The CompactFlash driver |
| `fat.asm` | 1,068 | FAT16, reading: mount, clusters, folders, paths, reading a file |
| `fatw.asm` | 1,175 | FAT16, writing: the FAT, free clusters, new entries, deleting, writing a file, the clock |
| `redir.asm` | 1,132 | `>`, `>>` and `> NUL` for every command |
| `cons.asm`, `nums.asm` | 246 | Text and numbers on the console |
| `monstub.asm` | 87 | MON's last step at `$3000`: reads sectors over the kernel, then the monitor or STELLAR |
| `install.asm` | 1,859 | The installer: F formats a card and installs LTOS; U updates the kernel and keeps the files |
| `build.py` | | Assembles everything and makes INSTALL.HEX, the system bundle and the help |

The kernel includes `fat.asm`, `fatw.asm`, `ide.asm`, `cons.asm`, `nums.asm` and `redir.asm`. The installer
includes `ide.asm`, `cons.asm` and `nums.asm`, so both use the same driver.

Every other `.asm` file is a program (DIR.PRG, NANO.PRG, SH.PRG, CC.PRG ...). Programs that need more than the
fixed calls use the kernel's own routines through `out/ksyms.inc`, which `build.py` writes; see
[section 11](#11-programs).

## 3. The card

```
LBA 0          the MBR: LTOS's boot code ($0100-$02BD in RAM) + the partition table at $1BE + 55 AA
LBA 1-63       empty (the usual gap before the first partition)
LBA 64         the partition's boot record (the BPB): a normal FAT16 one, OEM name "LTOS0.5"
LBA 65-95      the reserved sectors: the kernel (21 sectors at most) - FAT16 skips them as "reserved"
then           FAT 1, FAT 2, the root folder (512 entries, 32 sectors), then the data clusters
```

* **The kernel is hidden in the reserved sectors.** The boot sector can then load it by sector number, with no
  FAT code; it doesn't fit in 446 bytes. To a Mac the reserved sectors are just part of the file system's overhead,
  so the kernel can't be deleted or moved by mistake.
* **Clusters** are 1 sector on cards up to about 32 MB, then 2, 4 and so on, so a card never has more than 65,000
  of them (FAT16's limit is 65,524). The installer works this out from the card's size.
* **The boot sector's spare bytes** hold three things the installer writes: `$0130` is where STELLAR.BIN starts,
  `$0132` is the kernel's length in sectors, and `$0133` is the 16-bit sum of the kernel's bytes.
* **Where the files go.** STELLAR.BIN is in the root. Programs are in `/BIN` and its folders (`/BIN/GAMES`,
  `/BIN/OFFICE` ...). Help, music and documents have folders of their own. `LTOS/layout.txt` is the standard layout.

## 4. Starting up: the boot chain

1. **The BIOS** reads LBA 0 to `$0100-$02FF` and checks a sum-and-shift of `$0100-$0140`, which must come out as
   `$60`. `build.py` sets the byte at `$0140` so that it does. The two BIOS versions then start it differently:
   BIOS 1.0.6 (Craig's, Monitor V87) does `SEP R0` at `$0100`, and newer ones `LBR $0106` with R3 as the PC.
   `boot.asm` has an entry for each. Both end at `GO` with R3 as the PC, and the kernel is told which way it came.
2. **The boot sector** turns interrupts off, sets up the BIOS's SCRT, and reads the kernel's sectors from LBA 65
   to `$0300`, printing a dot for each one. It uses **its own sector read** (`bread.asm`), not the BIOS's: BIOS
   1.0.6's read waits for data without first waiting for BUSY to clear, and with no timeout, and LTOS hung there on
   the real machine. The bytes must add up to the sum the installer stored, or the boot tries again, three times
   in all.
3. **The kernel** (`COLD`, then `WARM`) puts its own SCRT in R4/R5, resets the card into 8-bit mode, mounts the
   FAT16 partition, finds STELLAR.BIN's sectors, checks whether STELLAR is still in RAM (`STLCHK`), and shows the
   prompt. There's no start-up script, by Craig's choice (2026-11-08), so LTOS boots straight to `LTOS>`.

## 5. Memory

```
$0000-$00FF   STELLAR's (the kernel never writes it)
$0100-$02FF   the boot sector while booting; then STELLAR's again
$0300-$2CFF   the kernel (21 sectors at most; today $0300-$2CF9)
$2D00-$2DFF   the kernel's variables, part 1 (the FAT layer, the commands, the writer)
$2E00-$2EFF   at boot: left alone, so STLCHK can compare it with STELLAR.BIN
              later: SH's way back ($2E00-$2E97, shstub.asm) and its saved state ($2E98-$2EFF)
$2F00-$2FFF   the kernel's variables, part 2 (redirection, BINWALK); a program's 6-byte header lands at $2FFA
$3000-$6BFF   programs (15 KB)
$6C00-$6DFF   SECBUF / DIRBUF: a folder's sector, or any sector being worked on
$6E00-$6FFF   FATBUF: one FAT sector (FATCUR says which)
$7000-$70FF   LINE: the command line (79 characters typed; up to 255 from a script)
$7100-$71FF   NUMBUF (decimal digits), PWDB (the prompt's folder path)
$7200-$73FF   DATBUF: a file's sector (FREAD, WFILE)
$7400-$75FF   OBUF: the redirection's output sector
$7600-$76FF   HIST: the last command line (the up arrow)
$7700-$7BFF   free RAM a program may also use (SH's buffers, STLRX, CC's output buffer ...)
$7C00-$7DFF   STLRX's variables, then the stack (from $7DFF down)
$7E00-$7EFF   STELLAR's (ATTACH's note to an app at $7EA0, LC's mark at $7EF8)
$7F00-$7FFF   the monitor's and BIOS's: never written
```

`build.py` checks the boundaries on every build. The kernel must end by `$2D00`, its first variables by `$2E00`,
and the rest by `$3000`. Each program must fit where it says it goes.

## 6. Calls and registers

LTOS uses the Elf2K BIOS's **SCRT** (Standard Call and Return Technique):

| Register | Use |
|---|---|
| R2 | the stack, X = R2 |
| R3 | the program counter |
| R4 | CALL: `SEP R4` followed by `DW routine` |
| R5 | RETURN: `SEP R5` |
| R6 | the caller's return address (and the text after a `PIN` call) |
| RE.1 | **the BIOS's baud byte**: never touched, never `INC RE` / `DEC RE` |

**LTOS's own SCRT.** At start-up the kernel replaces the BIOS's CALL with its own (`KINIT`, `KCALL`, `KRET`). It
works the same way with one addition: a call to the BIOS's `F_TYPE`, `F_READ`, `F_MSG` or `F_INPUTL` goes to the
kernel's `KOUT`, `KIN`, `KMSG` or `KINL` instead. Every program's output therefore passes through LTOS, so `>`
can send it to a file. That includes programs written for the bare BIOS, which know nothing about LTOS. The test
for a BIOS address (`$FFxx`) costs a single instruction on every other call. That matters because XFER and RECV
read the UART with about 58 instructions a character and little to spare.

D and DF survive a call and a return, as with the BIOS. KCALL keeps D in RE.0 on the way through, so **RE.0 does
not survive a call**. That has caught out more than one routine.

**The kernel's calls for programs** are a jump table at `$0309` (`kapi.inc`). These addresses stay the same from
one LTOS version to the next, so a program that uses only them keeps working after U puts a new kernel on the
card. The most used are `K_MAIN` (back to the prompt), `K_LOADF` / `K_SAVEF` / `K_SAVER` (whole files),
`K_PARSE` (a path), the printing calls, `K_EXEC` (run a command line) and `K_SHHOOK` (SH's hook back in after each
command). `K_STAMP` at `$032D` is the kernel's build stamp; see [section 11](#11-programs).

## 7. The kernel

**The command loop** (`MAIN`) starts each command with a fresh stack. It closes any output file from the last
command (`RCLOSE`), and then does one of two things. If a script is running, SH's hook is set, so it goes to SH's
next step. Otherwise it prints the prompt with the current folder (`LTOS /GAMES>`) and reads a line.

**The line editor** (`GETLN`) reads the UART itself, not through the BIOS. The BIOS's line input echoed an arrow
key's `ESC [ D` and kept it in the line. GETLN supports the arrows, Home and End, Backspace and Delete, typing in
the middle of a line, the up arrow for the last line, and Ctrl-C. There's a fast path for the usual case, a
printable character at the end of the line, with no calls and the echo sent straight to the UART. With it, a
pasted line keeps up at 19,200 baud.

**Finding a command.** Only `?` and `RUN` are built in. Anything else is a name on the card:

1. `REDIR` takes any `> NAME`, `>> NAME` or `> NUL` out of the line and opens the file.
2. The kernel looks for `NAME.SH` or `NAME.PRG` in the current folder, then the root, then `/BIN`, then each folder
   in `/BIN` in the order `DIR /BIN` lists them (`BINWALK`). It makes one pass per folder, and `.SH` wins over
   `.PRG`. BINWALK remembers /BIN's folders from one pass (24 at most), instead of walking each one separately.
3. A `.PRG` is loaded and run with RF pointing at the rest of the line. A `.SH` runs SH.PRG with the whole line.
4. If neither is found, the name may be a STELLAR app (`LW2 DOC.TXT`), so STELLAR.PRG gets the whole line.
5. If none of these applies, the kernel prints `Unknown command` and sets `$?` to 127, as sh does.

A program found in the root or in /BIN still starts in the **current** folder, so it finds the files it's given
where the user is.

**`$?`.** `KSTAT` (`$033F`) holds the last command's exit status. A kernel error sets it to 1 (`MAINE`), and
scripts and MAKE test it.

## 8. The CompactFlash driver and the Elf2K's quirks

The Disk/UART/RTC card reaches the CF card through two ports. `OUT 2` selects a register and `INP 3` / `OUT 3`
reads or writes it. The console UART shares the select register, so **every access selects its register first**.
The card runs in 8-bit mode with LBA addressing.

`ide.asm` has four calls: `IDERST` (reset), `IDEID` (identify), `IDERD` (read a sector) and `IDEWR` (write one).
Each waits with a timeout of about 4 seconds, so a missing or dead card gives an error instead of a hang.

These are the things the real hardware taught, and each is handled where the comments say:

| What happened | What the driver does |
|---|---|
| BIOS 1.0.6's sector read hung at boot: it waits for data without first waiting for BUSY, and has no timeout | The boot sector and MON's stub use `bread.asm`, LTOS's own read |
| After a reset some cards (the 32 MB SDCFB-32s) still showed "ready" from before it, and ignored the 8-bit command sent then | `IDERST` waits about 16 ms after the reset, as ATA says, then for ready |
| A card left in 16-bit mode returns garbage that looks like data | `IDE8CHK` asks for IDENTIFY and counts: in 8-bit mode the card still wants more after 256 bytes. Three tries |
| After a reset the card has interrupts on, and an interrupt mid-read sent the 1802 off to R1 | Every reset and every boot read turns the card's interrupts off; LTOS has no interrupt handler |
| Two reads one instruction apart lost a byte on a 32 MB card | Reads go one byte per loop, straight into the buffer (`SEX RF` / `INP`), at the same pace everywhere |
| An `OUT` straight from some memory addresses sent the byte before it again, even after a faulty 74HC245 was replaced | Writes copy each byte to the stack slot and `OUT` from there |
| The error bit stays set from the last command until the next one is written | `IDEWAIT` (before a command) ignores it; `IDEDRQ` / `IDEDONE` (after one) count it |
| The Elf2K can't follow the card's IORDY line | Some cards read unreliably whatever the software does; CFCHECK and CFPROBE test a card without writing to it |

LTOS 0.2 also paused after every byte (`CFDLY`) because of a failing 74HC245 on Craig's card. Once the chip was
replaced the pause wasn't needed, and only the CF diagnostic programs still have it.

## 9. FAT16

`fat.asm` reads and `fatw.asm` writes. 32-bit numbers (sector numbers, file sizes) live in memory big-endian, and
in R8:R7 when they're being worked on (R8 = the high 16 bits). That is the same shape the driver takes a sector
number in. On the card itself everything is little-endian, as FAT requires, and `GETLE32` / `GETLE16` convert it.

**Reading.**
* `MOUNT` reads the MBR and the partition's boot record and works out where the FATs, the root and the data are.
* `DOPEN` / `DNEXT` walk a folder, matching an 11-byte pattern in which `?` matches anything. They skip deleted,
  long-name, volume-label, hidden and `.` entries, unless `DNALL` asks for hidden ones too.
* `FOPEN` / `FREAD` read a file a sector at a time through its cluster chain.
* `FATBUF` caches one FAT sector, so walking a chain rarely rereads the FAT.

**Paths.** `PARSE` turns `[/]folder/folder/name.ext` into the folder's first cluster (`WDIR`, 0 for the root) and
the name's 11-byte form (8 + 3, upper case, `*` filled with `?`). `.` and `..` work as on Unix. Folders are found
through their `..` entries. The prompt's path is rebuilt from them too (`WHERE`): LTOS keeps no path text.

**Writing.** The order of writes is the main design point:
* **A new file:** its data first, then the FAT (both copies), and its folder entry last.
* **Deleting:** its folder entry first (the file is gone at that point), then its clusters are freed.

If the power goes in between, the worst result is "lost clusters", space marked in use that no file owns. That's
wasted space, not damage, and FSCK -F gives it back. No other file can be hurt.

* Both FATs are always kept the same.
* `FREECL` looks for a free cluster from a hint (`FHINT`) onwards, so filling a card doesn't rescan from the start
  each time.
* A folder grows by a cluster when it's full. The new cluster is zeroed first, then chained on. The root stays at
  512 entries, as FAT16 fixes it.
* Long names (the Mac's) are only read past. When LTOS deletes or renames a file that has one, it also marks the
  long-name pieces deleted, so the Mac and fsck never see orphans.
* File times come from the card's DS12887 clock. With no clock they come from `DATEV`, the time LTOS was built.

## 10. Output to a file

`redir.asm` gives every command `>`, `>>` and `> NUL`, outside quotes and anywhere in the line, with no help from
the program:
* `REDIR` (after the line is typed) takes the redirection out of the line and opens the file.
* Every character the program prints reaches `KOUT` through LTOS's SCRT ([section 6](#6-calls-and-registers)).
  `KOUT` puts it in `OBUF`, a sector buffer, and each full sector is written to the file.
* `RCLOSE` (back at MAIN) writes the rest and the folder entry.

* **Line ends.** The CR of each CR LF is dropped, so files have LF line ends, as on Linux.
* **`>` and an existing file.** The old file is kept until the end. If the card fills or fails partway, the
  clusters taken are given back, the file is left as it was, and RCLOSE says so.
* **Questions.** A question must still be seen: a program calls `K_TTYON` before asking, and the screen gets the
  output again until `K_YESNO` has its answer.

## 11. Programs

A `.PRG` file has a 6-byte header followed by the code. The header is the load address, the length and the start
address, each big-endian. Most load at `$3000`, so the header is assembled at `$2FFA` (`ORG PRGORG - 6`). Some load
elsewhere: STELLAR.PRG loads at `$4000`, and STLRX loads at `$7700`. The kernel's `FITS` check allows a program in
`$3000-$6BFF` or entirely in `$7700-$7BFF`.

`RUN` (or just typing the name) loads the file, sets RF to the rest of the command line, and calls it. The program
ends with `SEP R5`, or `LBR K_MAIN` from any depth. The kernel then puts its own SCRT back, in case the program
changed R4/R5.

**Two kinds of program:**
* **Fixed calls only** (the `K_` table): these work with any LTOS kernel.
* **The kernel's own routines** (through `out/ksyms.inc`, the `KS_` names): FREECL, FINDN, DIRWR and so on. These
  are much more capable, but are tied to one kernel build. Each checks `K_STAMP` first, a CRC of the kernel's bytes
  that `build.py` writes. If the stamp is different it says so, instead of jumping into the wrong code. U and then
  `RECV SYSTEM` (or SYSRX) bring the programs and the kernel back into step.

RECV, SYSRX and XFER use only fixed calls for anything that must work just after U has put a new kernel on. They
check the stamp before using BINWALK.

**SH and scripts.** SH.PRG is too big to stay resident while it runs other commands. It copies a small stub to
`$2E00` and its state to `$2E98-$2EFF`, and sets `K_SHHOOK`. After each outside command, MAIN goes to the stub. The
stub reloads SH.PRG if the command used its RAM (it checks a checksum) and carries on with the script.

## 12. Living with STELLAR

STELLAR, the Elf2K's virtual machine, is firmware that runs **from RAM** at `$0000-$2EFF`. Booting LTOS writes the
kernel over `$0300-$2CFF`. So LTOS:

* **finds STELLAR.BIN at boot** (`STLFIND`): it keeps the card sector numbers of its 24 sectors (12 KB) in `STLLST`,
  wherever the FAT put them;
* **knows whether STELLAR was in RAM** (`STLCHK`): the boot never writes `$2E00-$2EFF`, so the kernel compares that
  page with the same bytes of STELLAR.BIN;
* **gives it back exactly as it was.** MON.PRG and STELLAR.PRG can't load STELLAR over the kernel while the kernel
  is still running. Instead the kernel copies MON's stub (`monstub.asm`) to `$3000`, with a list of jobs after it.
  Each job is a number of sectors, where they go, and each sector's number. The stub reads them over the kernel
  with `bread.asm`, then either goes to the monitor (MON) or starts STELLAR the way the monitor's RUN does
  (STELLAR.PRG): R0 = 0, R1 = the monitor's breakpoint entry, `SEX R0`, `SEP R0`. A STELLAR program's end then
  breaks to the monitor as it always has. STELLAR.PRG finds the breakpoint entry in the ROM itself, so any monitor
  version works;
* **comes back.** STELLAR apps return to LTOS through `BACK` at `$0180`, in the firmware's free bytes. When LC
  started the app, LC's mark at `$7EF8` makes LTOS run `LC -r` once it has started again, so the user is back where
  they were.

## 13. The installer

The installer is pasted into the monitor as Intel HEX (INSTALL.HEX) and started with `CALL 3000`. It carries the
boot sector (at `$4800`), the kernel (at `$4A00`) and a few files. It checks every byte that was pasted against
sums `build.py` wrote (`CHKIMG`), so a garbled line stops the install before it touches the card.

**F (format and install)** reads the card's size from IDENTIFY and works out the partition, the cluster size, the
FAT size and the cluster count. It asks before going further, then writes in this order:
1. both FATs and the root folder, as zeros;
2. the files: STELLAR.BIN from RAM (`$0000-$2EFF`, which must hold STELLAR; it checks the version bytes), then the
   sample files;
3. the kernel, into the reserved sectors;
4. the partition's boot record;
5. **the MBR last**.

Until step 5 the card has no boot sector and no partition table, so a card left half-done never half-boots: it
simply isn't an LTOS card yet. Every sector is read back after it's written.

`CALL 3003` (ADD2), after F, puts the files a second paste brought (INSTALL2.HEX) on the card. RECV and TYPE are
among them, so the rest of the system can then come over the serial line.

**U (update)** checks that the card is an LTOS card (`LTS` at `$0103`). It then writes only the kernel and the boot
sector, keeping the partition, the files and STELLAR.BIN's place.

## 14. Putting the system on a card

`build.py` packs every program, help page, song and example into **LPAK bundles** (`LTOS-SYSTEM*.PAK`, 25 parts
today). There are two ways to send them:
* `RECV SYSTEM` takes them as Intel HEX from any terminal program;
* **SYSRX** (`elfser.py system` on the Mac or PC) takes the whole system in one go, using XFER's checked frames
  with ACKs. A blank card takes about 3 minutes.

Each `.PRG` and `.STL` goes to `/BIN`, or replaces the copy already in a folder in /BIN, so a sorted /BIN stays
sorted. The programs' parts (`.OVL`, and `CC.LIB`) go to `/LIB` if the card has it, else as a `.PRG`. Music goes to
`/MUSIC`, the user manuals (`.MAN`) to `/MAN`, and everything else to the root. NANO, LC and LTPLAN find their parts with `LIBFN` (libfn.inc): `/LIB`
first, then `/BIN` and its folders; CC looks for `/LIB/CC.LIB`, then `/BIN/CC.LIB`, then `/CC.LIB`.

## 15. Building and testing

```
sh tools/a18/build.sh          (once: the a18 assembler)
python3 LTOS/build.py          everything into LTOS/out/
python3 LTOS/run_tests.py      every verifier, side by side; or run_tests.py sh redir for just those
```

`build.py` is more than a script that runs the assembler:
* it finishes the boot sector's check byte;
* it stamps the kernel;
* it writes `ksyms.inc`;
* it checks every memory boundary;
* it builds the help, the bundles and INSTALL.HEX.

The tests (`verify_*.py`, about 68 of them) run the **real Elf2K ROM** in a simulated 1802 with a model of the CF
card, so the code they test is the code that runs on the Elf2K. A test that writes to the card then hands the
image to the Mac's own `fsck_msdos` and FAT code, which must read back what LTOS wrote. `verify_cards.py` models
the badly behaved cards from [section 8](#8-the-compactflash-driver-and-the-elf2ks-quirks): the old driver fails
on them as the SDCFB-32s did, and the current one must not.

After the simulator, everything is checked on Craig's Elf2K and its four cards before it's called done.

## 16. A short history

| Date (2026) | |
|---|---|
| 13 Oct | Phase 1: the boot sector, the kernel and the prompt; the installer's F and U. Phase 1b: LTOS's own boot read. Phase 2: reading files |
| 16 Oct | 0.3: writing files. 0.4: STELLAR.BIN found by name, `STELLAR file` |
| 17 Oct | Phase 5: folders and `/` paths |
| 19-21 Oct | Programs found in the root and /BIN; the line editor; programs moved to `$3000` |
| 26-27 Oct | The CF fixes: the ATA reset wait, IDE8CHK, interrupts off, byte-at-a-time reads |
| 28 Oct | **0.5**: `>` `>>` `> NUL`, SH scripts, `$?` |
| 8 Nov | Straight to the prompt (no start-up script); the installer checks all 512 bytes |
| 16 Nov | Programs in folders under /BIN (BINWALK); MAKE; kernel errors set `$?` |
| 23 Nov | LC's way back from a STELLAR app (LCCHK) |

The full list, with every program, is on the website's [What's new](https://stellar-1802.dev/news.html) page.
