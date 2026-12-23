; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; passwd.asm - PASSWD.PRG: the password LOGIN asks for when LTOS starts.
;   PASSWD         set one, or change it          PASSWD -r      take it off
;   PASSWD -s      is one set? when, wrong tries  PASSWD -l      the login log
;   PASSWD -t n    n wrong tries, then a wait     PASSWD -w n    the wait, n seconds
;   PASSWD -x y|n  ask after a STELLAR app too
; Any change to a password that is set asks for it first, logged in or not.
; Setting one: the record (login.inc) into /CFG/PASSWD.CFG, read back, and only then the boot sector's login line, read
; back too - so there is never a login with no record behind it.
        CPU     1802
        INCL    "ltos.inc"
        INCL    "kapi.inc"
        INCL    "out/ksyms.inc"
IDERD   EQU     KS_IDERD
IDEWR   EQU     KS_IDEWR

        ORG     PRGORG - 6
        DW      PRGORG, PEND - PRGORG, START
        ORG     PRGORG
        DB      'VER:1.0',0
START:  LOAD    RD, 032DH       ; built for this kernel? (it uses the kernel's routines directly)
        LDA     RD
        XRI     HIGH(KS_STAMPV)
        LBNZ    OLD
        LDN     RD
        XRI     LOW(KS_STAMPV)
        LBNZ    OLD
        SEP     R4
        DW      KS_MNTCHK
        SEP     R4
        DW      ARGS            ; OPT, ARGN
        LBDF    USE
        SEP     R4
        DW      RDREC
        PLO     RB
        LOAD    RD, STATE
        GLO     RB
        STR     RD
        XRI     2
        LBZ     KS_CARDF
        XRI     2 XOR 3
        LBZ     GONE
        LOAD    RD, OPT
        LDN     RD
        LBZ     SETPW
        LOAD    RD, STATE       ; the rest need one set
        LDN     RD
        LBZ     ST1
        SEP     R4
        DW      K_PIN
        DB      'No password is set: PASSWD sets one.',0DH,0AH,0
        LBR     FAIL
ST1:    LOAD    RD, OPT
        LDN     RD
        XRI     's'
        LBZ     STATUS
        XRI     's' XOR 'l'
        LBZ     SHLOG
; ---- -r -t -w -x: the password first
        SEP     R4
        DW      OLDPW
        LBNZ    FAIL
        LOAD    RD, OPT
        LDN     RD
        XRI     'r'
        LBZ     REMOVE
        XRI     'r' XOR 't'
        LBZ     DOT
        XRI     't' XOR 'w'
        LBZ     DOW
        LOAD    RF, STRICT      ; -x
        LBR     PUTN
DOT:    LOAD    RF, TRIES
        LBR     PUTN
DOW:    LOAD    RF, WAITN
PUTN:   LOAD    RD, ARGN
        LDN     RD
        STR     RF
        SEP     R4
        DW      WRREC
        LBDF    KS_CARDF
        LBR     RULES

; ---- -r: the boot sector's login line off; the hash and salt in the record 0 (the log and the settings stay)
REMOVE: LOAD    RF, SBUF + LGLINE - 0100H
        LDI     11
        SEP     R4
        DW      ZEROB
        SEP     R4
        DW      WRBOOT
        LBDF    BADBT
        LOAD    RF, SALT
        LDI     16
        SEP     R4
        DW      ZEROB
        SEP     R4
        DW      WRREC
        SEP     R4
        DW      WIPE
        SEP     R4
        DW      K_PIN
        DB      'The password is off: LTOS starts at its prompt again.',0DH,0AH,0
        SEP     R5

; ---- PASSWD alone
SETPW:  LOAD    RD, STATE
        LDN     RD
        LBZ     SP1
        SEP     R4              ; the first: LOGIN.PRG must be where the kernel finds it
        DW      LGTHERE
        LBNF    SP2
        SEP     R4
        DW      K_PIN
        DB      'LOGIN.PRG is not in /BIN: update LTOS first. Nothing changed.',0DH,0AH,0
        LBR     FAIL
SP1:    SEP     R4
        DW      OLDPW
        LBNZ    FAIL
SP2:    SEP     R4
        DW      K_TTYON
        SEP     R4
        DW      K_PIN
        DB      'New password (4 to 16 characters): ',0
        SEP     R4
        DW      GETPW
        LBZ     NOCH
        SMI     4
        LBDF    SP3
        SEP     R4
        DW      K_PIN
        DB      'Too short: 4 characters at least.',0DH,0AH,0
        LBR     SP2
SP3:    LOAD    RD, PWBUF
        LOAD    RF, PW2
        LDI     17
        SEP     R4
        DW      COPYB
        SEP     R4
        DW      K_PIN
        DB      'The same again: ',0
        SEP     R4
        DW      GETPW
        LOAD    RD, PWBUF
        LOAD    RF, PW2
        LDI     17
        SEP     R4
        DW      SAMEB
        LBZ     SP4
        SEP     R4
        DW      K_PIN
        DB      'Those two are not the same.',0DH,0AH,0
NOCH:   SEP     R4
        DW      WIPE
        SEP     R4
        DW      K_PIN
        DB      'Nothing changed.',0DH,0AH,0
        LBR     FAIL
SP4:    LOAD    RD, ENT         ; (how long the keys took to come: for the salt)
        GHI     R7
        STR     RD
        INC     RD
        GLO     R7
        STR     RD
        LOAD    RD, STATE
        LDN     RD
        LBZ     SP5             ; a change: the record is in CREC
        SEP     R4
        DW      GETREC          ; the first: PASSWD.CFG's sector -> CLBA, CREC (an old one, or a new one)
        LBDF    FAIL
SP5:    SEP     R4
        DW      NOW
        LOAD    RD, TNOW
        LOAD    RF, CHANGED
        LDI     5
        SEP     R4
        DW      COPYB
        LOAD    RD, ENT         ; the salt: the keys' timing and the clock (the seconds too)
        LOAD    RF, SALT
        LDI     2
        SEP     R4
        DW      COPYB
        LOAD    RD, SEC
        LDI     6
        SEP     R4
        DW      COPYB
        SEP     R4
        DW      HASH
        LOAD    RD, HV
        LOAD    RF, HASHV
        LDI     8
        SEP     R4
        DW      COPYB
        SEP     R4
        DW      WRREC
        LBDF    KS_CARDF
        SEP     R4              ; read back: there, and the password opens it
        DW      RDREC2
        LBNZ    KS_CARDF
        SEP     R4
        DW      CHECK
        LBNZ    KS_CARDF
        SEP     R4
        DW      WIPE1
        LOAD    RD, RETMK       ; (not "a STELLAR app has just ended": that was before there was a password)
        LDI     0
        STR     RD
        LOAD    RD, STATE
        LDN     RD
        LBZ     SP7
        LOAD    RD, LGO         ; the first: the boot sector's login line
        LOAD    RF, SBUF + LGLINE - 0100H
        LDI     6
        SEP     R4
        DW      COPYB
        LOAD    RD, CLBA
        LDI     4
        SEP     R4
        DW      COPYB
        LDI     0
        STR     RF
        SEP     R4
        DW      WRBOOT
        LBDF    BADBT
        SEP     R4
        DW      K_PIN
        DB      'The password is set. LTOS asks for it when it starts, or now with LOGOUT.',0DH,0AH
        DB      'Do not forget it: only INSTALL',27H,'s L (or the card tool',27H,'s L) takes it off.',0DH,0AH,0
        SEP     R5
SP7:    SEP     R4
        DW      K_PIN
        DB      'The password is changed.',0DH,0AH,0
        SEP     R5

GONE:   SEP     R4
        DW      K_PIN
        DB      'A password is set, but /CFG/PASSWD.CFG is not as PASSWD left it: LOGIN will not let',0DH,0AH
        DB      'anyone in. INSTALL',27H,'s L (or the card tool',27H,'s L) takes it off; then PASSWD again.',0DH,0AH,0
        LBR     FAIL
BADBT:  SEP     R4
        DW      K_PIN
        DB      'The boot sector did not read back right! Run INSTALL',27H,'s U before the next start.',0DH,0AH,0
FAIL:   LOAD    RD, K_STAT
        LDI     1
        STR     RD
        SEP     R5
USE:    SEP     R4
        DW      K_PIN
        DB      'PASSWD         set or change the password LTOS asks for when it starts',0DH,0AH
        DB      'PASSWD -r      take it off             PASSWD -s      is one set?',0DH,0AH
        DB      'PASSWD -l      the login log           PASSWD -x y|n  ask after STELLAR apps too',0DH,0AH
        DB      'PASSWD -t n    wrong tries (1-99), then a wait of  -w n  seconds (1-255)',0DH,0AH,0
        LBR     FAIL
OLD:    SEP     R4
        DW      K_PIN
        DB      'Not for this kernel - install LTOS again.',0DH,0AH,0
        SEP     R5

; ---- OLDPW: the password there is now, asked for. D = 0: right (PWBUF emptied)
OLDPW:  SEP     R4
        DW      K_TTYON
        SEP     R4
        DW      DRAIN
        SEP     R4
        DW      K_PIN
        DB      'The password now: ',0
        SEP     R4
        DW      GETPW
        SEP     R4
        DW      CHECK
        LBNZ    OP1
        SEP     R4
        DW      WIPE1
        LDI     0
        SEP     R5
OP1:    LDI     2
        SEP     R4
        DW      WAITS
        SEP     R4
        DW      WIPE
        SEP     R4
        DW      K_PIN
        DB      'Wrong password. Nothing changed.',0DH,0AH,0
        LDI     1
        SEP     R5
WIPE1:  LOAD    RF, XP          ; the passwords out of RAM; CLBA and TNOW stay
        LDI     2AH
        SEP     R4
        DW      ZEROB
        LOAD    RF, PW2
        LDI     17
        LBR     ZEROB

; ---- WRBOOT: SBUF, its check byte made right (s = 2 (s + byte) over $00-$40 must come out $60), -> LBA 0, and read
;      back. DF = 1: it is not what was written (three writes)
WRBOOT: LOAD    RF, SBUF
        LDI     40H
        PLO     RC
        LDI     0
        STR     R2
WB1:    LDA     RF
        ADD
        SHL
        STR     R2
        DEC     RC
        GLO     RC
        LBNZ    WB1
        LDI     30H
        SM
        STR     RF
        LDI     3
        PLO     R9
WB2:    LOAD    R7, 0
        LOAD    R8, 0
        LOAD    RF, SBUF
        SEP     R4
        DW      IDEWR
        LBDF    WB4
        LOAD    RF, VBUF
        SEP     R4
        DW      IDERD
        LBDF    WB4
        LOAD    RD, SBUF
        LOAD    RF, VBUF
        LOAD    RC, 512
WB3:    LDA     RD
        STR     R2
        LDA     RF
        XOR
        LBNZ    WB4
        DEC     RC
        GHI     RC
        LBNZ    WB3
        GLO     RC
        LBNZ    WB3
        ADI     0               ; DF = 0
        SEP     R5
WB4:    DEC     R9
        GLO     R9
        LBNZ    WB2
        SMI     0               ; DF = 1
        SEP     R5
VBUF    EQU     5600H

; ---- LGTHERE: is there a LOGIN.PRG in /BIN or a folder in it? DF = 1: no
LGTHERE: LOAD   RD, LGNM
        LOAD    RF, KS_FNAME
        LDI     11
        SEP     R4
        DW      COPYB
        LOAD    RD, KS_UKM
        LDI     1
        STR     RD
        LBR     KS_BINWALK

; ---- GETREC: /CFG/PASSWD.CFG's sector -> CLBA, and the record -> CREC: the one there (after -r or INSTALL's L: its
;      settings and log go on), or a new file. DF = 1: it could not be made (said)
GETREC: SEP     R4
        DW      FNDREC
        LBDF    GR2
        SEP     R4
        DW      RDREC2
        LBZ     GR9
        XRI     3
        LBNZ    GRC             ; (the card failed)
GR2:    LOAD    RF, CREC        ; a new one: 512 bytes
        LDI     0
        SEP     R4
        DW      ZEROB           ; (0: 256)
        LDI     0
        SEP     R4
        DW      ZEROB
        LOAD    RD, TEXT
        LOAD    RF, CREC
        LDI     TEXTN
        SEP     R4
        DW      COPYB
        LOAD    RD, NEWR
        LOAD    RF, MAGIC
        LDI     NEWRN
        SEP     R4
        DW      COPYB
        LOAD    RD, CFNM        ; (WDIR: /CFG - FNDREC left it so, or said there is none)
        LOAD    RF, CFOK
        LDN     RF
        LBZ     GR7
        LOAD    RA, CREC
        LOAD    RC, 512
        SEP     R4
        DW      PSAVE
        LBDF    GR8
        SEP     R4
        DW      FNDREC
        LBDF    GRC
        SEP     R4              ; hidden and read-only
        DW      PSBIT
        DB      0FFH, 03H
        LBDF    GRC
        SEP     R4
        DW      FNDREC          ; (PSBIT used the registers: its sector again)
GR9:    ADI     0
        SEP     R5
GR7:    SEP     R4
        DW      K_PIN
        DB      'There is no /CFG folder: MKDIR /CFG, then PASSWD again.',0DH,0AH,0
        SMI     0
        SEP     R5
GR8:    SEP     R4
        DW      K_PIN
        DB      'PASSWD.CFG could not be saved (the card full?). Nothing changed.',0DH,0AH,0
        SMI     0
        SEP     R5
GRC:    SEP     R4
        DW      K_PIN
        DB      'The card failed. Nothing changed.',0DH,0AH,0
        SMI     0
        SEP     R5
; FNDREC: WDIR = /CFG (CFOK 1; none: 0), /CFG/PASSWD.CFG found (RF -> its entry), its first sector -> CLBA. DF = 1: no
FNDREC: LOAD    RD, CFOK
        LDI     0
        STR     RD
        LOAD    RF, CFPATH
        LOAD    RD, KS_FNAME
        SEP     R4
        DW      K_PARSE
        LBDF    FN9
        LOAD    RD, CFOK
        LDI     1
        STR     RD
        LOAD    RD, CFNM
        SEP     R4
        DW      KS_FINDN
        LBDF    FN9
        GHI     RF              ; (its entry kept)
        STXD
        GLO     RF
        STXD
        LOAD    RD, KS_DCLUS
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        SEP     R4
        DW      KS_CLVALID      ; (an empty file has none)
        LBNF    FN8
        SEP     R4
        DW      KS_CL2LBA
        LOAD    RD, CLBA
        GHI     R8
        STR     RD
        INC     RD
        GLO     R8
        STR     RD
        INC     RD
        GHI     R7
        STR     RD
        INC     RD
        GLO     R7
        STR     RD
        IRX
        LDXA
        PLO     RF
        LDX
        PHI     RF
        ADI     0
        SEP     R5
FN8:    IRX
        IRX
        SMI     0
FN9:    SEP     R5

; ---- ARGS: RF -> the arguments -> OPT (0: none; a small letter), ARGN. DF = 1: not understood
ARGS:   LOAD    RD, OPT
        LDI     0
        STR     RD
        SEP     R4
        DW      K_SKIPSP
        LDN     RF
        LBZ     AR8
        XRI     '-'
        LBNZ    AR9
        INC     RF
        LDA     RF
        ORI     20H
        STR     RD
        LDN     RF
        LBZ     AR1
        XRI     ' '
        LBNZ    AR9
AR1:    SEP     R4
        DW      K_SKIPSP
        LDN     RD
        XRI     'x'
        LBZ     ARX
        XRI     'x' XOR 't'
        LBZ     ARN
        XRI     't' XOR 'w'
        LBZ     ARN
        XRI     'w' XOR 'r'
        LBZ     AR7
        XRI     'r' XOR 's'
        LBZ     AR7
        XRI     's' XOR 'l'
        LBNZ    AR9
AR7:    SEP     R4
        DW      K_SKIPSP
        LDN     RF
        LBNZ    AR9
AR8:    ADI     0
        SEP     R5
AR9:    SMI     0
        SEP     R5
ARX:    LDA     RF
        ORI     20H
        XRI     'y'
        LBZ     ARX1
        XRI     'y' XOR 'n'
        LBNZ    AR9
        LBR     ARX2
ARX1:   LDI     1
ARX2:   PLO     RB
        LBR     ARN8
ARN:    LDI     0               ; RB = the number, 1-255 (-t: 1-99)
        PLO     RB
ARN1:   LDN     RF
        SMI     '0'
        LBNF    ARN5
        SMI     10
        LBDF    ARN5
        GLO     RB              ; x 10, never past 255
        SMI     26
        LBDF    AR9
        GLO     RB
        STR     R2
        SHL
        SHL
        ADD
        SHL
        STR     R2
        LDA     RF
        SMI     '0'
        ADD
        LBDF    AR9
        PLO     RB
        LBR     ARN1
ARN5:   GLO     RB
        LBZ     AR9
        LDN     RD
        XRI     't'
        LBNZ    ARN8
        GLO     RB
        SMI     100
        LBDF    AR9
ARN8:   LOAD    RD, ARGN
        GLO     RB
        STR     RD
        LBR     AR7

; ---- -s
STATUS: SEP     R4
        DW      K_PIN
        DB      'A password is set. Changed:  ',0
        LOAD    RD, CHANGED
        SEP     R4
        DW      PWHEN
        SEP     R4
        DW      K_PIN
        DB      0DH,0AH,'Last login:                  ',0
        LOAD    RD, LASTIN+1    ; its month: 0 = never, or there was no clock then: a login in the log says which
        LDN     RD
        LBNZ    SU2
        LOAD    RD, LOGB+5
        LDI     NLOG
        PLO     RC
SU1:    LDN     RD              ; an entry's kind: 1 = login
        XRI     1
        LBZ     SU2
        GLO     RD
        ADI     8
        PLO     RD
        GHI     RD
        ADCI    0
        PHI     RD
        DEC     RC
        GLO     RC
        LBNZ    SU1
        SEP     R4
        DW      K_PIN
        DB      'never',0
        LBR     SU3
SU2:    LOAD    RD, LASTIN
        SEP     R4
        DW      PWHEN
SU3:    SEP     R4
        DW      K_PIN
        DB      0DH,0AH,'Wrong tries since then:      ',0
        LOAD    RD, BADN
        SEP     R4
        DW      PBYTE
        SEP     R4
        DW      K_PCRLF
RULES:  LOAD    RD, TRIES
        SEP     R4
        DW      PBYTE
        SEP     R4
        DW      K_PIN
        DB      ' wrong tries, then a wait of ',0
        LOAD    RD, WAITN
        SEP     R4
        DW      PBYTE
        SEP     R4
        DW      K_PIN
        DB      ' seconds. After a STELLAR app: ',0
        LOAD    RD, STRICT
        LDN     RD
        LBNZ    RU1
        SEP     R4
        DW      K_PIN
        DB      'not asked.',0DH,0AH,0
        SEP     R5
RU1:    SEP     R4
        DW      K_PIN
        DB      'asked too.',0DH,0AH,0
        SEP     R5
; PBYTE: the byte at RD in decimal
PBYTE:  LDN     RD
        PLO     RD
        LDI     0
        PHI     RD
        LBR     K_PDEC

; ---- -l: the log, the oldest first
SHLOG:  LOAD    RD, LOGN
        LDN     RD
        PLO     R8
        LDI     NLOG
        PHI     R8
SL1:    GLO     R8
        SMI     NLOG
        LBNF    SL2
        PLO     R8
SL2:    GLO     R8
        SEP     R4
        DW      LOGP
        GHI     RF
        PHI     RA
        GLO     RF
        PLO     RA
        ADI     5
        PLO     RF
        LDN     RF
        LBZ     SL8             ; none
        PLO     R9
        INC     RF
        LDN     RF
        PHI     R9              ; R9 = BAD, the kind
        GHI     RA
        PHI     RD
        GLO     RA
        PLO     RD
        SEP     R4
        DW      PWHEN
        GLO     R9
        XRI     1
        LBZ     SLI
        XRI     1 XOR 2
        LBZ     SLL
        SEP     R4
        DW      K_PIN
        DB      '  logout',0
        LBR     SL7
SLL:    SEP     R4
        DW      K_PIN
        DB      '  locked, wrong tries: ',0
        LBR     SL6
SLI:    SEP     R4
        DW      K_PIN
        DB      '  login',0
        GHI     R9
        LBZ     SL7
        SEP     R4
        DW      K_PIN
        DB      ', wrong tries before it: ',0
SL6:    GHI     R9
        PLO     RD
        LDI     0
        PHI     RD
        SEP     R4
        DW      K_PDEC
SL7:    SEP     R4
        DW      K_PCRLF
SL8:    INC     R8              ; the next
        GHI     R8
        SMI     1
        PHI     R8
        LBNZ    SL1
        SEP     R5

LGO:    DB      'LOGIN',0
LGNM:   DB      'LOGIN   PRG'
CFNM:   DB      'PASSWD  CFG'
CFPATH: DB      '/CFG/PASSWD.CFG',0
TEXT:   DB      'LTOS login. PASSWD keeps this file: do not change it.',0DH,0AH,1AH
TEXTN   EQU     $ - TEXT
NEWR:   DB      'PW1',0, 0,0,0,0,0,0,0,0, 0,0,0,0,0,0,0,0, 5, 60
NEWRN   EQU     $ - NEWR
OPT:    DS      1
ARGN:   DS      1
STATE:  DS      1
CFOK:   DS      1
ENT:    DS      2
        INCL    "login.inc"
        INCL    "psave.inc"
PEND:
        END
