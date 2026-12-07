# The Elf2K card tool

<!-- SPDX-License-Identifier: GPL-3.0-or-later -->

`elf2k_card.py` looks after the CompactFlash card in an Elf 2000 over its serial port (19200 baud, 8N1), from a Mac,
a Windows PC or Linux, as a menu: format a card and install LTOS + STELLAR, update them (only what differs), back the
card up and restore it, check it (FSCK, space, bad clusters), name it, arrange its programs into the card layout
template, list it, get and put files, delete, run raw 1802 programs, and show the card at a glance (I); on a Mac or
Linux it also connects to the Elf2K as its terminal, elf2k-term (C).

**To use it, download the ready-made kit** from the [LTOS page](https://stellar-1802.dev/ltos#cardtool):
`Elf2K-Card-Tool.zip` holds these scripts together with a built LTOS, the STELLAR firmware and the starter files
for a new card, and launchers for each computer. Its `README.txt` says how to set it up.

## The files here

| File | What it is |
|---|---|
| `elf2k_card.py` | the tool: the menu and every job |
| `cardsync.py` | the serial port (termios on a Mac or Linux, pyserial on Windows), the card image reader, and a card mirror (`CARDSYNC.md`) |
| `card_layout.py` | the card layout template (`LTOS/layout.txt`): where each program goes |
| `make_card_kit.py` | builds `Elf2K-Card-Tool.zip` |
| `elf2kterm.py` | **elf2k-term**: the Elf2K's terminal on a Mac or Linux (instead of a terminal program), menu C. At the LTOS prompt, `PRINT`, `PUT`, `GET`, `BACKUP` and `SYNC` are done on this computer; Ctrl-] leaves |
| `ltprint.py`, `ltcp.py` | what elf2k-term uses to print a card file (`ltprint`) and to make 8.3 names (`ltcp`) |
| `macsync.py` | elf2k-sync: a Mac's own LTOS card image kept in step with the Elf2K's documents (menu S, where there is one) |
| `verify_host.py` | the test of elf2k-term and LTOS's PRINT PUT GET BACKUP SYNC, on the simulated Elf2K |
| `../Elf2K Card.command`, `../Elf2K Card.bat`, `../elf2k-card.sh` | double-click launchers: Mac, Windows, Linux |

It also uses `LTOS/elfser.py` (XFER, SYSRX, the port) and `LTOS/cardfiles.py` (backups).

## Running it from this source

The tool sends a built LTOS, so before it starts it needs:

- `LTOS/out/` built: `python3 LTOS/build.py` (it needs the A18 assembler: see `LTOS/README.md`);
- the STELLAR firmware as Intel HEX, `stellar v6137.hex`, at the top of this repository (it is in the kit);
- optionally `EMMA02/card-share.img`, the starter files a new card is given (without it they are left out).

Then `python3 tools/elf2k_card.py` (add `--port COM4` or `--port /dev/ttyUSB0` if there is more than one USB serial
port). On Windows install pyserial first: `py -m pip install pyserial`.
