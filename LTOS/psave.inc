; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; psave.inc - PSAVE: K_SAVER (RD -> an 11-byte name, RA = the data, RC = its bytes, KS_WDIR = its folder), for the
; updates (SYSRX, RECV SYSTEM): a file there already that is read-only (PROTECT) is replaced all the same, and the new
; one is read-only too - an update keeps a protected HELP or manual protected. Returns as K_SAVER: DF = 1 + D: failed.
PSAVE:  GHI     RA              ; RA, RC kept for K_SAVER; the name's address in PSNM
        STXD
        GLO     RA
        STXD
        GHI     RC
        STXD
        GLO     RC
        STXD
        LOAD    RF, PSNM
        GHI     RD
        STR     RF
        INC     RF
        GLO     RD
        STR     RF
        LOAD    RF, PSRO        ; read-only there now? (cleared, to be set again)
        LDI     0
        STR     RF
        SEP     R4
        DW      KS_FINDN
        LBDF    PS2
        LOAD    RD, KS_DATTR
        LDN     RD
        ANI     11H
        XRI     01H
        LBNZ    PS2             ; (not read-only, or a folder: K_SAVER says)
        SEP     R4
        DW      PSBIT           ; its bit 0 cleared
        DB      0FEH, 00H
        LOAD    RF, PSRO
        LDI     1
        STR     RF
PS2:    IRX                     ; K_SAVER
        LDXA
        PLO     RC
        LDXA
        PHI     RC
        LDXA
        PLO     RA
        LDX
        PHI     RA
        SEP     R4
        DW      PSNMRD
        SEP     R4
        DW      K_SAVER
        LBDF    PS9
        LOAD    RF, PSRO
        LDN     RF
        LBZ     PS8
        SEP     R4
        DW      PSNMRD
        SEP     R4
        DW      KS_FINDN
        LBDF    PS8
        SEP     R4
        DW      PSBIT           ; set again
        DB      0FFH, 01H
PS8:    LDI     0
        SHR                     ; DF = 0
PS9:    SEP     R5
PSNMRD: LOAD    RF, PSNM        ; RD = the name's address
        LDA     RF
        PHI     RD
        LDN     RF
        PLO     RD
        SEP     R5
; PSBIT: the entry FINDN just gave (RF -> it): its attribute AND the byte after the call, then OR the next; written
PSBIT:  GLO     RF
        ADI     11
        PLO     RF
        GHI     RF
        ADCI    0
        PHI     RF
        LDA     R6
        STR     R2
        LDN     RF
        AND
        STR     RF
        LDA     R6
        STR     R2
        LDN     RF
        OR
        STR     RF
        LOAD    RD, KS_DSEC
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        SEP     R4
        DW      KS_DIRWR
        SEP     R5
PSNM:   DS      2
PSRO:   DS      1
