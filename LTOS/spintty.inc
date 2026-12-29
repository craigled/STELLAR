; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; spintty.inc - shared by COPY.PRG and SORT.PRG: a character turning while a long job works, on the screen even while the
; output goes to a file (spin.inc's would go into it). TURN is the program's own byte.
; SPIN: every 16th sector of a big copy, the next of \ | / - over the last (K_TTY: never into the file). SPINE: rubbed out.
; TURN: 0 not wanted; else 1 .. 16, the sectors counted. SPN: the character shown (0: none).
SPIN:   LOAD    RD, TURN
        LDN     RD
        LBZ     SP9
        ADI     1
        STR     RD
        XRI     17
        LBNZ    SP9
        LDI     1
        STR     RD
        LOAD    RD, SPN
        LDN     RD
        LBZ     SP0
        LDI     08H
        SEP     R4
        DW      K_TTY
        LBR     SP1
SP0:    SEP     R4              ; the first: in "Starting up..."'s place (startup.inc)
        DW      STUPE
SP1:    LOAD    RD, SPN         ; SPN = 1 .. 4
        LDN     RD
        ANI     3
        ADI     1
        STR     RD
        STR     R2
        LOAD    RD, SPCH - 1
        GLO     RD
        ADD
        PLO     RD
        GHI     RD
        ADCI    0
        PHI     RD
        LDN     RD
        LBR     K_TTY
SP9:    SEP     R5
SPINE:  LOAD    RD, SPN
        LDN     RD
        LBZ     SP9
        LDI     0
        STR     RD
        LDI     08H
        SEP     R4
        DW      K_TTY
        LDI     ' '
        SEP     R4
        DW      K_TTY
        LDI     08H
        LBR     K_TTY
SPN:    DB      0
SPCH:   DB      5CH,'|/-'
