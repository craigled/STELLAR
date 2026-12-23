; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; login.asm - LOGIN.PRG: asks for the password PASSWD set, and goes to the prompt only once it is right. The kernel runs
; it when LTOS starts and the boot sector says so (LCCHK in kernel.asm); LOGOUT and LOGIN typed at the prompt run it
; too (LOGIN -O: LOGOUT's - the log says so, and the screen is cleared).
;
; It never goes back by a plain return once a password is set: right -> K_MAIN; the login file gone -> it stops there.
; A STELLAR app that ended starts LTOS again (RETMK): that is not a new start, so no asking - unless STRICT.
; LOGIN uses the kernel's jump table only ($0309 up), its own card driver and clock, and no stamp check: after a kernel
; update (U) the card still has the old LOGIN.PRG, and one that said "not for this kernel" would shut its owner out.
        CPU     1802
        INCL    "ltos.inc"
        INCL    "kapi.inc"

LINEB   EQU     7000H           ; KS_LINE and KS_HIST (build.py checks): the line K_EXEC runs; the last command
HISTB   EQU     7600H

        ORG     PRGORG - 6
        DW      PRGORG, PEND - PRGORG, START
        ORG     PRGORG
        DB      'VER:1.0',0
START:  SEP     R4              ; all of it on the screen, whatever the line said (LOGIN > F)
        DW      K_TTYON
        LOAD    RD, K_SHHOOK    ; no script goes on past a login
        LDI     0
        STR     RD
        LOAD    RD, OUTF        ; -O?
        LDI     0
        STR     RD
        SEP     R4
        DW      K_SKIPSP
        LDA     RF
        XRI     '-'
        LBNZ    S1
        LDN     RF
        ANI     0DFH
        XRI     'O'
        LBNZ    S1
        LOAD    RD, OUTF
        LDI     1
        STR     RD
S1:     SEP     R4
        DW      RDREC
        LBZ     SET
        XRI     1
        LBZ     NONE
        XRI     1 XOR 2
        LBZ     CARDX
        SEP     R4
        DW      K_PIN
        DB      0DH,0AH,'The login file is not on the card as PASSWD left it. INSTALL',27H,'s L takes the login off',0DH,0AH
        DB      '(or the Elf2K card tool',27H,'s L). Every file stays.',0DH,0AH,0
DEAD:   LBR     DEAD            ; (a reset)
CARDX:  SEP     R4
        DW      K_PIN
        DB      0DH,0AH,'The card could not be read. Reset the Elf2K.',0DH,0AH,0
        LBR     DEAD
NONE:   SEP     R4
        DW      K_PIN
        DB      'No password is set: PASSWD sets one.',0DH,0AH,0
        LOAD    RD, K_STAT
        LDI     1
        STR     RD
        SEP     R5

SET:    LOAD    RD, RETMK       ; here because an app ended? The mark is used up
        LDN     RD
        XRI     0F0H
        PLO     RB
        LDI     0
        STR     RD
        INC     RD
        LDN     RD
        XRI     0F0H
        STR     R2
        GLO     RB
        OR
        PLO     RB              ; 0: yes
        LDI     0
        STR     RD
        LOAD    RD, OUTF
        LDN     RD
        LBNZ    OUT1
        LOAD    RD, RETF
        GLO     RB
        STR     RD
        LBNZ    ASK0
        LOAD    RD, STRICT
        LDN     RD
        LBZ     LEAVE
        LBR     ASK0
OUT1:   LOAD    RD, RETF        ; LOGOUT: the log, a clean screen
        LDI     1
        STR     RD
        SEP     R4
        DW      NOW
        LDI     3
        SEP     R4
        DW      ADDLOG
        SEP     R4
        DW      WRREC
        SEP     R4
        DW      K_PIN
        DB      1BH,'[2J',1BH,'[HLogged out.',0DH,0AH,0

ASK0:   LOAD    RD, TRYN        ; a wait not finished (a reset does not get round it)
        SEP     R4
        DW      LOCKQ
        LBDF    LOCK
ASK:    SEP     R4
        DW      DRAIN
        SEP     R4
        DW      K_PIN
        DB      'Password: ',0
        SEP     R4
        DW      GETPW
        LBZ     ASK             ; (Enter alone: not a try)
        SEP     R4
        DW      CHECK
        LBZ     RIGHT
; ---- wrong: counted on the card first, then said - so a reset now does not take the try back
        LOAD    RD, TRYN
        LDN     RD
        ADI     1
        STR     RD
        LOAD    RD, BADN
        LDN     RD
        ADI     1
        LBZ     WR1             ; (255 at most)
        STR     RD
WR1:    SEP     R4
        DW      LOCKQ
        LBNF    WR2
        SEP     R4
        DW      NOW
        LDI     2
        SEP     R4
        DW      ADDLOG
WR2:    SEP     R4
        DW      WRREC
        SEP     R4
        DW      K_PIN
        DB      'Wrong password.',0DH,0AH,0
        SEP     R4
        DW      LOCKQ
        LBDF    LOCK
        LOAD    RD, TRYN        ; 2 s, 4, then 8
        LDN     RD
        SMI     3
        LBDF    WR4
        LDN     RD
        SHL
        LBR     WR5
WR4:    LDI     8
WR5:    SEP     R4
        DW      WAITS
        LBR     ASK
LOCK:   SEP     R4
        DW      K_PIN
        DB      'Locked for ',0
        LOAD    RF, WAITN
        LDN     RF
        PLO     RD
        LDI     0
        PHI     RD
        SEP     R4
        DW      K_PDEC
        SEP     R4
        DW      K_PIN
        DB      ' seconds.',0DH,0AH,0
        LOAD    RD, WAITN
        LDN     RD
        LBNZ    LK1
        LDI     60
LK1:    SEP     R4
        DW      WAITS
        LOAD    RD, TRYN
        LDI     0
        STR     RD
        SEP     R4
        DW      WRREC
        LBR     ASK
; LOCKQ: DF = 1: TRY has reached TRIES (0 there: 5)
LOCKQ:  LOAD    RD, TRIES
        LDN     RD
        LBNZ    LQ1
        LDI     5
LQ1:    STR     R2
        LOAD    RD, TRYN
        LDN     RD
        SM
        SEP     R5

RIGHT:  LOAD    RD, LASTIN+1
        LDN     RD
        LBZ     RT1             ; (none yet, or no clock then)
        SEP     R4
        DW      K_PIN
        DB      'Last login: ',0
        LOAD    RD, LASTIN
        SEP     R4
        DW      PWHEN
        SEP     R4
        DW      K_PIN
        DB      0DH,0AH,0
RT1:    LOAD    RF, BADN
        LDN     RF
        LBZ     RT3
        PLO     RD
        LDI     0
        PHI     RD
        SEP     R4
        DW      K_PDEC
        LOAD    RF, BADN
        LDN     RF
        XRI     1
        LBZ     RT2
        SEP     R4
        DW      K_PIN
        DB      ' wrong tries since then.',0DH,0AH,0
        LBR     RT3
RT2:    SEP     R4
        DW      K_PIN
        DB      ' wrong try since then.',0DH,0AH,0
RT3:    SEP     R4
        DW      NOW
        LOAD    RD, TNOW
        LOAD    RF, LASTIN
        LDI     5
        SEP     R4
        DW      COPYB
        LDI     1
        SEP     R4
        DW      ADDLOG
        LDI     0
        STR     R2
        LOAD    RD, BADN
        LDN     R2
        STR     RD
        LOAD    RD, TRYN
        LDN     R2
        STR     RD
        SEP     R4
        DW      WRREC
        LBNF    RT4
        SEP     R4
        DW      K_PIN
        DB      '(The login could not be written on the card.)',0DH,0AH,0
RT4:    LOAD    RD, HISTB       ; the last command is not the next person's to see
        LDI     0
        STR     RD
        LOAD    RD, RETF        ; a new start: what LC left (a reset while its app ran) does not count
        LDN     RD
        LBZ     LEAVE
        LOAD    RD, LCMARK
        LDI     0
        STR     RD
; ---- LEAVE: LC's line, if its app has just ended (as the kernel's LCCHK), else the prompt
LEAVE:  SEP     R4
        DW      WIPE
        LOAD    RD, LCMARK
        LDA     RD
        XRI     'L'
        LBNZ    K_MAIN
        LDN     RD
        XRI     'C'
        LBNZ    K_MAIN
        STR     RD
        INC     RD
        LOAD    RF, LINEB
LV1:    LDA     RD
        STR     RF
        INC     RF
        LBNZ    LV1
        LBR     K_EXEC
OUTF:   DB      0               ; 1: LOGIN -O
RETF:   DB      0               ; 0: a STELLAR app has just ended
; the clock, as the kernel's own RTCRD and RTCBIN
KS_RTCRD: STR   R2
        OUT     SELPORT
        DEC     R2
        INP     DATPORT
        SEP     R5
KS_RTCBIN: PLO  RE              ; D -> binary, unless RB.0 (register B) bit 2 says it is already
        GLO     RB
        ANI     04H
        LBNZ    RBN9
        GLO     RE
        ANI     0F0H            ; the tens x 16 -> x 10: less 6 x the tens
        SHR
        STR     R2              ; x 8
        SHR
        SHR
        ADD                     ; x 10
        STR     R2
        GLO     RE
        ANI     0FH
        ADD
        SEP     R5
RBN9:   GLO     RE
        SEP     R5
        INCL    "login.inc"
        INCL    "ide.asm"
PEND:
        END
