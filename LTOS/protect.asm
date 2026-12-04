; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; protect.asm - PROTECT.PRG: PROTECT names sets each file's read-only bit (wildcards: PROTECT /MAN/*.MAN);
; PROTECT -U names clears it. A protected file can be read, typed, copied and run, but not deleted, renamed,
; moved or written over: the kernel's DELENT refuses it (and K_SAVER, and > into it), and RM DELETE REN MV COPY
; NANO and LC say so. Folders are left alone. Only the entries' attribute bytes are written.
        CPU     1802
        INCL    "ltos.inc"
        INCL    "kapi.inc"
        INCL    "out/ksyms.inc"

        ORG     PRGORG - 6
        DW      START, PEND - START, START
        ORG     PRGORG
START:  LOAD    RD, 032DH       ; built for this kernel? (it uses the kernel's routines directly)
        LDA     RD
        XRI     HIGH(KS_STAMPV)
        LBNZ    OLD
        LDN     RD
        XRI     LOW(KS_STAMPV)
        LBNZ    OLD
        SEP     R4
        DW      KS_MNTCHK
        LOAD    RD, UNP         ; UNP, PCNT: 0
        LDI     0
        STR     RD
        INC     RD
        STR     RD
        INC     RD
        STR     RD
        SEP     R4
        DW      K_SKIPSP
        LDN     RF
        LBZ     USE
        XRI     '-'
        LBNZ    NM
        INC     RF              ; -U
        LDA     RF
        ANI     0DFH
        XRI     'U'
        LBNZ    USE
        LOAD    RD, UNP
        LDI     1
        STR     RD
        SEP     R4
        DW      K_SKIPSP
        LDN     RF
        LBZ     USE
NM:     LOAD    RD, KS_PAT      ; the name, or a pattern
        SEP     R4
        DW      KS_PARSE
        LBDF    KS_PPERR
        SEP     R4
        DW      KS_DOPEN
PW1:    SEP     R4
        DW      KS_DNEXT
        LBDF    PW9
        LOAD    RD, KS_DATTR
        LDN     RD
        ANI     10H
        LBNZ    PW1             ; a folder: left alone
        GLO     RF              ; its attribute byte
        ADI     11
        PLO     RF
        GHI     RF
        ADCI    0
        PHI     RF
        LOAD    RD, UNP
        LDN     RD
        LBNZ    CLR
        LDN     RF
        ORI     01H
        STR     RF
        LBR     WR
CLR:    LDN     RF
        ANI     0FEH
        STR     RF
WR:     LOAD    RD, KS_DSEC
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        SEP     R4
        DW      KS_DIRWR
        LBDF    KS_CARDF
        LOAD    RD, PCNT        ; one more
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        INC     RC
        GLO     RC
        STR     RD
        DEC     RD
        GHI     RC
        STR     RD
        LBR     PW1
PW9:    LOAD    RD, PCNT        ; "n files protected." / "n files not protected now."
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RD
        GHI     RC
        PHI     RD
        GLO     RD
        LBNZ    PW9A
        GHI     RD
        LBNZ    PW9A
        SEP     R4
        DW      K_PIN
        DB      'No file matches.',0DH,0AH,0
        LBR     K_MAIN
PW9A:   SEP     R4
        DW      K_PDEC
        LOAD    RD, PCNT
        LDA     RD
        LBNZ    PL
        LDN     RD
        XRI     1
        LBZ     PS
PL:     SEP     R4
        DW      K_PIN
        DB      ' files',0
        LBR     PU
PS:     SEP     R4
        DW      K_PIN
        DB      ' file',0
PU:     LOAD    RD, UNP
        LDN     RD
        LBNZ    SAYU
        SEP     R4
        DW      K_PIN
        DB      ' protected: PROTECT -U to change.',0DH,0AH,0
        SEP     R5
SAYU:   SEP     R4
        DW      K_PIN
        DB      ' not protected now.',0DH,0AH,0
        SEP     R5
USE:    SEP     R4
        DW      K_PIN
        DB      'PROTECT names  (no deleting, renaming or writing over);  PROTECT -U names  (as before)',0DH,0AH,0
        SEP     R5
OLD:    SEP     R4
        DW      K_PIN
        DB      'Not for this kernel - install LTOS again.',0DH,0AH,0
        SEP     R5
UNP:    DB      0               ; UNP, PCNT: in this order
PCNT:   DW      0
PEND:
        END
