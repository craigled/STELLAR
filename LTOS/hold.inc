; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; hold.inc - HOLDO / GOUTO: a command that fails before its output starts leaves "> NAME" alone. INCL'd before PEND.
; HOLDO: (the first thing a program does) the output held back: K_RDIR kept in HOLDV, then 0 - so what is printed
;        now (the usage, "There is no file ...", the kernel's own messages too) goes to the screen, and at the prompt
;        RCLOSE finds nothing to do: the old file is as it was, a new one is empty. Keeps RF; uses RD.
; GOUTO: the options read and the files found: the output goes where the line said again. Once only (a second call
;        does nothing: K_RDIR may be 2 by then, the card full). Every register kept, D and DF too.
; Nothing may be printed for the file between the two; a program that prints to it must call GOUTO first.
HOLDO:  LOAD    RD, K_RDIR
        LDN     RD
        STXD
        LDI     0
        STR     RD
        LOAD    RD, HOLDV
        IRX
        LDX
        STR     RD
        SEP     R5
GOUTO:  STXD
        GLO     RD
        STXD
        GHI     RD
        STXD
        LOAD    RD, HOLDV
        LDN     RD
        LBZ     GOU9            ; (the screen, or let go already)
        STXD
        LDI     0
        STR     RD
        LOAD    RD, K_RDIR
        IRX
        LDX
        STR     RD
GOU9:   IRX
        LDXA
        PHI     RD
        LDXA
        PLO     RD
        LDX
        SEP     R5
HOLDV:  DB      0
