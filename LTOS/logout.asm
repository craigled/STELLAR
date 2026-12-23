; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; logout.asm - LOGOUT.PRG: back to the login prompt: the current folder the root again, then LOGIN -O (which writes it
; in the log, clears the screen, forgets the last command and asks for the password). No password set: LOGIN says so.
        CPU     1802
        INCL    "ltos.inc"
        INCL    "kapi.inc"
        INCL    "out/ksyms.inc"

        ORG     PRGORG - 6
        DW      PRGORG, PEND - PRGORG, START
        ORG     PRGORG
        DB      'VER:1.0',0
START:  LOAD    RD, 032DH       ; built for this kernel? (it uses the kernel's variables directly)
        LDA     RD
        XRI     HIGH(KS_STAMPV)
        LBNZ    OLD
        LDN     RD
        XRI     LOW(KS_STAMPV)
        LBNZ    OLD
        SEP     R4
        DW      KS_MNTCHK
        LOAD    R7, 0           ; a password set? (else nothing changes)
        LOAD    R8, 0
        LOAD    RF, 5000H
        SEP     R4
        DW      KS_IDERD
        LBDF    KS_CARDF
        LOAD    RD, 5000H + LGLINE - 0100H
        LDN     RD
        LBNZ    LO1
        SEP     R4
        DW      K_PIN
        DB      'No password is set, so there is no login: PASSWD sets one.',0DH,0AH,0
        LOAD    RD, K_STAT
        LDI     1
        STR     RD
        SEP     R5
LO1:    LOAD    RD, RETMK       ; (never taken for the end of a STELLAR app)
        LDI     0
        STR     RD
        LOAD    RD, KS_CWD
        LDI     0
        STR     RD
        INC     RD
        STR     RD
        LOAD    RD, KS_WDIR
        LDI     0
        STR     RD
        INC     RD
        STR     RD
        LOAD    RD, K_SHHOOK    ; a script that said LOGOUT ends here
        LDI     0
        STR     RD
        LOAD    RD, LGO
        LOAD    RF, KS_LINE
LO2:    LDA     RD
        STR     RF
        INC     RF
        LBNZ    LO2
        LBR     K_EXEC
OLD:    SEP     R4
        DW      K_PIN
        DB      'Not for this kernel - install LTOS again.',0DH,0AH,0
        SEP     R5
LGO:    DB      'LOGIN -O',0
PEND:
        END
