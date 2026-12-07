; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; cpu.asm - CPU.PRG: CPU [n%] - an emulator's speed, as a percentage of its clock setting: CPU 25% runs at a
; quarter, CPU 100% at the full setting again; CPU alone says what it is now. For the web Elf2K (the LTOS page)
; and elf2k on the Mac: hostq.inc asks the emulator (an APC the screen never shows), which sets its pace and
; answers with an ECHO line saying so. A real Elf2K's 1802 runs at its crystal's 3 MHz: there CPU says no
; emulator answered (or elf2k-term says why) and changes nothing.
        CPU     1802
        INCL    "ltos.inc"
        INCL    "kapi.inc"
        INCL    "out/ksyms.inc"

        ORG     PRGORG - 6
        DW      START, PEND - START, START
        ORG     PRGORG
START:  LOAD    RD, CMDN
        LBR     HOST
CMDN:   DB      'CPU',0
HEMU    EQU     1
        INCL    "hostq.inc"
PEND:
        END
