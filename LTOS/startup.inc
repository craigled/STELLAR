; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; startup.inc - "Starting up...", for a command that takes over 5 seconds on a 1.75 MHz 1802 (2.9 at 3 MHz) to show
; anything. Straight to the screen: never into a > file or a pipe. INCL'd before PEND. (A whole-screen program says it
; with K_PIN: its first screen clears it.) A command starts at a line's start: a CR takes the cursor back there.
;   STUP   shows it (once: not again while it is there). Changes D, RD, DF.
;   STUPE  just before the first real output: rubs it out, if it is there. Changes nothing but DF.
STUP:   LOAD    RD, STUPF
        LDN     RD
        LBNZ    STUP9
        LDI     1
        STR     RD
        GHI     RF
        STXD
        GLO     RF
        STXD
        LOAD    RF, STUPT
        SEP     R4
        DW      STUP3
        LBR     STUP5
STUPE:  STXD
        GLO     RD
        STXD
        GHI     RD
        STXD
        LOAD    RD, STUPF
        LDN     RD
        LBZ     STUP4
        LDI     0
        STR     RD
        GHI     RF
        STXD
        GLO     RF
        STXD
        LOAD    RF, STUPR
        SEP     R4
        DW      STUP3
        IRX                     ; RF back
        LDXA
        PLO     RF
        LDX
        PHI     RF
STUP4:  IRX
        LDXA
        PHI     RD
        LDXA
        PLO     RD
        LDX
        SEP     R5
STUP5:  IRX                     ; RF back
        LDXA
        PLO     RF
        LDX
        PHI     RF
STUP9:  SEP     R5
STUP3:  LDA     RF              ; the text at RF, to the screen
        LBZ     STUP9
        SEP     R4
        DW      K_TTY
        LBR     STUP3
STUPF:  DB      0               ; 1: it is on the screen
STUPT:  DB      'Starting up...',0DH,0
STUPR:  DB      '              ',0DH,0
