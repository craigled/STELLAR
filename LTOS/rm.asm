; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; rm.asm - RM.PRG (and DEL.PRG, the same): RM names - delete files; wildcards; more than one: asked
; first. Folders are left alone. (In the kernel until 2026-10-20: moved out for the line editor.)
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
; ---- RM / DEL names: wildcards; more than one file: asked first
        SEP     R4
        DW      KS_MNTCHK
        LOAD    RD, KS_PAT
        SEP     R4
        DW      KS_PARSE
        LBDF    KS_PPERR
        LDI     0               ; count them (files, not folders)
        SEP     R4
        DW      RMWALK
        LOAD    RD, RMCNT
        LDA     RD
        PHI     RC
        LBNZ    RM2
        LDN     RD
        LBNZ    RM1
        SEP     R4
        DW      K_PIN
        DB      'No file matches.',0DH,0AH,0
        LBR     K_MAIN
RM1:    XRI     1
        LBZ     RM3             ; just one: no question
RM2:
        SEP     R4              ; (the question on the screen, even with the output in a file)
        DW      K_TTYON
        LOAD    RD, RMCNT
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RD
        GHI     RC
        PHI     RD
        SEP     R4
        DW      K_PDEC
        SEP     R4
        DW      K_PIN
        DB      ' files match - delete them all? (Y/N) ',0
        SEP     R4
        DW      K_YESNO
        LBNF    K_MAIN
RM3:    LOAD    RD, RMANY
        LDI     0
        STR     RD
        LDI     1               ; delete them
        SEP     R4
        DW      RMWALK
        LOAD    RD, RMANY       ; (all of them protected: not "Deleted.")
        LDN     RD
        LBZ     K_MAIN
        SEP     R4
        DW      K_PIN
        DB      'Deleted.',0DH,0AH,0
        LBR     K_MAIN
; RMWALK: every file matching PAT: D = 0 count them in RMCNT, 1 delete them (DELENT uses every register)
RMWALK: PLO     RB
        LOAD    RD, RMMODE      ; RMMODE, RMCNT: in this order
        GLO     RB
        STR     RD
        INC     RD
        LDI     0
        STR     RD
        INC     RD
        STR     RD
        SEP     R4
        DW      KS_DOPEN
RW1:    SEP     R4
        DW      KS_DNEXT
        LBDF    RW9
        LOAD    RD, KS_DATTR
        LDN     RD
        ANI     10H
        LBNZ    RW1             ; a folder
        LOAD    RD, RMMODE
        LDN     RD
        LBNZ    RW2
        INC     RD              ; count it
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
        LBR     RW1
RW2:    SEP     R4              ; read-only (PROTECT): said, left
        DW      PROTQ
        LBDF    RW1
        SEP     R4
        DW      KS_DELENT
        LBDF    KS_CARDF
        LOAD    RD, RMANY
        LDI     1
        STR     RD
        LBR     RW1
RW9:    SEP     R5

        INCL    "protq.inc"
OLD:    SEP     R4
        DW      K_PIN
        DB      'Not for this kernel - install LTOS again.',0DH,0AH,0
        SEP     R5
PEND:
RMMODE: DS      1               ; RMMODE, RMCNT: in this order
RMCNT:  DS      2
RMANY:  DS      1               ; 1: one was deleted
        END
