; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; libfn.inc - LIBFN, shared by ENANO, LC, LTPLAN (INCL'd after binfn.inc): where their parts (.OVL) are.
;
;   LIBFN   RD -> an 11-byte name: looked for in /LIB, if the card has that folder; else BINFN (/BIN, then each
;           folder in /BIN). DF = 0: found, as KS_FINDN finds it (KS_WDIR = its folder); DF = 1: nowhere.
;           Uses RB RC RD RF (and all the kernel's card routines use). A card without /LIB still works.
LIBFN:  GHI     RD              ; (the name kept on the stack)
        STXD
        GLO     RD
        STXD
        LOAD    RF, LIBP        ; K_PARSE of "/LIB/": D = 3, WDIR = /LIB, if the card has it
        LOAD    RD, KS_FNAME
        SEP     R4
        DW      K_PARSE
        XRI     3
        LBNZ    LBF8
        IRX                     ; the name, left on the stack
        LDXA
        PLO     RD
        LDX
        PHI     RD
        DEC     R2
        DEC     R2
        SEP     R4
        DW      KS_FINDN
        LBDF    LBF8
        IRX                     ; found in /LIB (DF = 0)
        IRX
        SEP     R5
LBF8:   IRX                     ; not there: BINFN
        LDXA
        PLO     RD
        LDX
        PHI     RD
        LBR     BINFN
LIBP:   DB      '/LIB/',0
