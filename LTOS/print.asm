; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; print.asm - PRINT.PRG: PRINT file - printed on the Mac's printer (with ltprint's margins and paper).
; Done by the Mac's terminal, elf2k-term: hostq.inc asks it, and runs the line it answers with.
        CPU     1802
        INCL    "ltos.inc"
        INCL    "kapi.inc"
        INCL    "out/ksyms.inc"

        ORG     PRGORG - 6
        DW      START, PEND - START, START
        ORG     PRGORG
START:  LOAD    RD, CMDN
        LBR     HOST
CMDN:   DB      'PRINT',0
HEMU    EQU     0
        INCL    "hostq.inc"
PEND:
        END
