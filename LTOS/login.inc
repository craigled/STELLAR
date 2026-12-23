; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; login.inc - shared by LOGIN.PRG and PASSWD.PRG: the login record, the password's hash, typing a password, waiting.
;   Needs IDERD and IDEWR (ide.asm's), KS_RTCRD and KS_RTCBIN, rtcget.inc's SEC .. YY.
;
; The record is one sector, /CFG/PASSWD.CFG (hidden, protected; PASSWD makes it). The boot sector says a password is
; set and where that sector is (LGLINE, LGLBA in ltos.inc), so LOGIN needs no folder and no FAT to find it: a file
; deleted or moved does not open the machine, and a kernel update cannot lock its owner out (LOGIN asks nothing of
; the kernel but its jump table).
;   0  a line of text (what TYPE shows)     64  'PW1', 0     68  the salt (8)     76  the hash (8)
;   84 TRIES  85 WAIT (seconds)  86 STRICT (1: ask after a STELLAR app too)
;   87 BAD: wrong tries since the last login (255 at most)  88 changed (YY MM DD hh mm)  93 the last login (the same)
;   98 LOGN: the next log entry  99 TRY: wrong tries since the last wait
;   128 the log: 48 entries of 8 (YY MM DD hh mm, kind, BAD then, 0), used round and round. Kind: 0 none, 1 in, 2 locked, 3 out
; The hash: XTEA (32 rounds), the key the password with 0s after it (16 bytes), the salt encrypted, that encrypted
; again ... HROUNDS times in all. Words are little-endian. The password itself is never on the card.
SBUF    EQU     5000H           ; the boot sector
CREC    EQU     5200H           ; the record
XP      EQU     5400H           ; one page for the hash (its pointers' high bytes stay) and the rest
PWBUF   EQU     XP              ; the password as typed, 0s after it (16, and always a 0)
HV      EQU     XP + 18H        ; the hash: v0, v1
SUM     EQU     XP + 20H
XS      EQU     XP + 24H        ; 5 bytes
CLBA    EQU     XP + 2AH        ; the record's sector, high first
TNOW    EQU     XP + 2EH        ; now: YY MM DD hh mm (month 0: no clock)
PW2     EQU     XP + 40H        ; PASSWD: the new password's first typing
MAGIC   EQU     CREC + 64
SALT    EQU     CREC + 68
HASHV   EQU     CREC + 76
TRIES   EQU     CREC + 84
WAITN   EQU     CREC + 85
STRICT  EQU     CREC + 86
BADN    EQU     CREC + 87
CHANGED EQU     CREC + 88
LASTIN  EQU     CREC + 93
LOGN    EQU     CREC + 98
TRYN    EQU     CREC + 99
LOGB    EQU     CREC + 128
NLOG    EQU     48
HROUNDS EQU     12              ; about a second at 3 MHz, 1.7 s at 1.79

; ---- RDREC: the boot sector -> SBUF, the record -> CREC. D = 0: a password is set; 1: none; 2: the card failed;
;      3: set, but the record is not there (what its sector holds is something else)
RDREC:  LOAD    R7, 0
        LOAD    R8, 0
        LOAD    RF, SBUF
        SEP     R4
        DW      IDERD
        LBDF    RC2
        LOAD    RD, SBUF + LGLINE - 0100H
        LDN     RD
        XRI     'L'
        LBNZ    RC1
        LOAD    RD, SBUF + LGLBA - 0100H
        LOAD    RF, CLBA
        LDI     4
        SEP     R4
        DW      COPYB
RDREC2: SEP     R4              ; (the record alone, at CLBA)
        DW      RECLBA
        LOAD    RF, CREC
        SEP     R4
        DW      IDERD
        LBDF    RC2
        LOAD    RD, MAGIC
        LDA     RD
        XRI     'P'
        LBNZ    RC3
        LDA     RD
        XRI     'W'
        LBNZ    RC3
        LDA     RD
        XRI     '1'
        LBNZ    RC3
        LDN     RD
        LBNZ    RC3
        SEP     R5
RC1:    LDI     1
        SEP     R5
RC2:    LDI     2
        SEP     R5
RC3:    LDI     3
        SEP     R5
; WRREC: CREC -> its sector. DF = 1: the card failed
WRREC:  SEP     R4
        DW      RECLBA
        LOAD    RF, CREC
        SEP     R4
        DW      IDEWR
        SEP     R5
RECLBA: LOAD    RD, CLBA        ; R8:R7 = CLBA
        LDA     RD
        PHI     R8
        LDA     RD
        PLO     R8
        LDA     RD
        PHI     R7
        LDN     RD
        PLO     R7
        SEP     R5
; COPYB: D bytes (1-255) from RD to RF
COPYB:  PLO     RC
CB1:    LDA     RD
        STR     RF
        INC     RF
        DEC     RC
        GLO     RC
        LBNZ    CB1
        SEP     R5
; ZEROB: D bytes of 0 at RF
ZEROB:  PLO     RC
ZB1:    LDI     0
        STR     RF
        INC     RF
        DEC     RC
        GLO     RC
        LBNZ    ZB1
        SEP     R5
; SAMEB: D bytes at RD and RF the same? D = 0: yes. (All of them looked at, always: the time tells nothing)
SAMEB:  PLO     RC
        LDI     0
        PLO     RB
SM1:    LDA     RD
        STR     R2
        LDA     RF
        XOR
        STR     R2
        GLO     RB
        OR
        PLO     RB
        DEC     RC
        GLO     RC
        LBNZ    SM1
        GLO     RB
        SEP     R5

; ---- the hash. HASH: PWBUF and the record's SALT -> HV.  CHECK: that is the record's? D = 0: the right password.
CHECK:  SEP     R4
        DW      HASH
        LOAD    RD, HV
        LOAD    RF, HASHV
        LDI     8
        LBR     SAMEB
HASH:   LOAD    RD, SALT
        LOAD    RF, HV
        LDI     8
        SEP     R4
        DW      COPYB
        LDI     HIGH(XP)        ; (all of these stay in the page)
        PHI     RA
        PHI     RB
        PHI     RC
        PHI     RD
        PHI     RF
        LDI     HROUNDS
        PHI     R9
HA1:    LDI     LOW(SUM)        ; one encryption: the sum 0, 32 rounds
        PLO     RF
        LDI     4
        SEP     R4
        DW      ZEROB
        LDI     32
        PHI     R8
HA2:    LDI     LOW(SUM)        ; v0 += f(v1) xor (sum + key[sum and 3])
        PLO     RD
        LDN     RD
        ANI     03H
        SHL
        SHL
        ADI     LOW(PWBUF)
        PLO     RC
        LDI     LOW(HV) + 4
        PLO     RA
        LDI     LOW(HV)
        PLO     RB
        SEP     R4
        DW      HALF
        LDI     LOW(SUM)        ; sum += $9E3779B9
        PLO     RD
        LDN     RD
        ADI     0B9H
        STR     RD
        INC     RD
        LDN     RD
        ADCI    79H
        STR     RD
        INC     RD
        LDN     RD
        ADCI    37H
        STR     RD
        INC     RD
        LDN     RD
        ADCI    9EH
        STR     RD
        LDI     LOW(SUM) + 1    ; v1 += f(v0) xor (sum + key[(sum >> 11) and 3])
        PLO     RD
        LDN     RD
        SHR
        ANI     0CH
        ADI     LOW(PWBUF)
        PLO     RC
        LDI     LOW(HV)
        PLO     RA
        LDI     LOW(HV) + 4
        PLO     RB
        SEP     R4
        DW      HALF
        GHI     R8
        SMI     1
        PHI     R8
        LBNZ    HA2
        GHI     R9
        SMI     1
        PHI     R9
        LBNZ    HA1
        SEP     R5
; HALF: v (at RB) += (((u << 4) xor (u >> 5)) + u) xor (sum + the key's word at RC), u at RA
HALF:   LDI     LOW(XS)         ; XS = u, 5 bytes
        PLO     RF
        LDA     RA
        STR     RF
        INC     RF
        LDA     RA
        STR     RF
        INC     RF
        LDA     RA
        STR     RF
        INC     RF
        LDA     RA
        STR     RF
        INC     RF
        LDI     0
        STR     RF
        DEC     RA
        DEC     RA
        DEC     RA
        DEC     RA
        LDI     3               ; XS = u << 3: its bytes 1-4 are u >> 5, and once more it is u << 4
        PLO     R9
HF1:    LDI     LOW(XS)
        PLO     RF
        LDN     RF
        SHL
        STR     RF
        INC     RF
        LDN     RF
        SHLC
        STR     RF
        INC     RF
        LDN     RF
        SHLC
        STR     RF
        INC     RF
        LDN     RF
        SHLC
        STR     RF
        INC     RF
        LDN     RF
        SHLC
        STR     RF
        DEC     R9
        GLO     R9
        LBNZ    HF1
        LDI     LOW(XS)         ; XS = (u << 4) xor (u >> 5)
        PLO     RF
        LDI     LOW(XS) + 1
        PLO     RD
        SEX     RD
        LDN     RF
        SHL
        XOR
        STR     RF
        INC     RF
        INC     RD
        LDN     RF
        SHLC
        XOR
        STR     RF
        INC     RF
        INC     RD
        LDN     RF
        SHLC
        XOR
        STR     RF
        INC     RF
        INC     RD
        LDN     RF
        SHLC
        XOR
        STR     RF
        LDI     LOW(XS)         ; + u
        PLO     RF
        SEX     RF
        LDA     RA
        ADD
        STR     RF
        INC     RF
        LDA     RA
        ADC
        STR     RF
        INC     RF
        LDA     RA
        ADC
        STR     RF
        INC     RF
        LDA     RA
        ADC
        STR     RF
        LDI     LOW(XS)         ; xor (sum + the key's word)
        PLO     RF
        LDI     LOW(SUM)
        PLO     RD
        SEX     RC
        LDA     RD
        ADD
        SEX     RF
        XOR
        STR     RF
        INC     RF
        INC     RC
        SEX     RC
        LDA     RD
        ADC
        SEX     RF
        XOR
        STR     RF
        INC     RF
        INC     RC
        SEX     RC
        LDA     RD
        ADC
        SEX     RF
        XOR
        STR     RF
        INC     RF
        INC     RC
        SEX     RC
        LDA     RD
        ADC
        SEX     RF
        XOR
        STR     RF
        LDI     LOW(XS)         ; v += it
        PLO     RF
        SEX     RB
        LDA     RF
        ADD
        STR     RB
        INC     RB
        LDA     RF
        ADC
        STR     RB
        INC     RB
        LDA     RF
        ADC
        STR     RB
        INC     RB
        LDA     RF
        ADC
        STR     RB
        SEX     R2
        SEP     R5

; ---- typing a password. GETPW: -> PWBUF (0s after it), D = its length (0: Enter alone). Stars on the screen; Backspace;
;      Esc clears it; Ctrl-C, Break and the rest do nothing (the UART is read here, not by the kernel). What was typed
;      before the prompt does not count: DRAIN. R7 counts while it waits (the salt).
GETPW:  LOAD    RF, PWBUF
        LDI     17
        SEP     R4
        DW      ZEROB
        LDI     0
        PLO     R8              ; R8.0 = its length
        LOAD    RF, PWBUF
GP1:    SEP     R4
        DW      RXK
        LBNF    GP1
        PLO     RB
        XRI     0DH
        LBZ     GP8
        XRI     0DH XOR 08H
        LBZ     GP3
        XRI     08H XOR 7FH
        LBZ     GP3
        XRI     7FH XOR 1BH
        LBZ     GP5
        GLO     RB
        SMI     20H
        LBNF    GP1
        GLO     RB
        SMI     7FH
        LBDF    GP1
        GLO     R8              ; (16 at most: more is not taken)
        XRI     16
        LBZ     GP1
        GLO     RB
        STR     RF
        INC     RF
        INC     R8
        LDI     '*'
        SEP     R4
        DW      K_TTY
        LBR     GP1
GP3:    GLO     R8              ; Backspace
        LBZ     GP1
        SEP     R4
        DW      GPB
        LBR     GP1
GP5:    SEP     R4              ; Esc: all of it - and the rest of an arrow key's code
        DW      DRAIN
GP6:    GLO     R8
        LBZ     GP1
        SEP     R4
        DW      GPB
        LBR     GP6
GP8:    LDI     0DH
        SEP     R4
        DW      K_TTY
        LDI     0AH
        SEP     R4
        DW      K_TTY
        GLO     R8
        SEP     R5
GPB:    DEC     RF              ; the last one, out of PWBUF and off the screen
        DEC     R8
        LDI     0
        STR     RF
        LDI     08H
        SEP     R4
        DW      K_TTY
        LDI     ' '
        SEP     R4
        DW      K_TTY
        LDI     08H
        LBR     K_TTY
; RXK: a key there? DF = 1: D = it (7 bits). R7 + 1
RXK:    INC     R7
        LDI     15H
        STR     R2
        OUT     SELPORT
        DEC     R2
        INP     DATPORT
        SHR
        LBNF    RXK9
        LDI     10H
        STR     R2
        OUT     SELPORT
        DEC     R2
        INP     DATPORT
        ANI     7FH
        STR     R2
        SMI     0               ; DF = 1
        LDN     R2
RXK9:   SEP     R5
; DRAIN: the keys typed so far thrown away, until none has come for some 20 ms
DRAIN:  LDI     100
        PLO     RC
DN1:    SEP     R4
        DW      RXK
        LBDF    DRAIN
        DEC     RC
        GLO     RC
        LBNZ    DN1
        SEP     R5
; WAITS: D seconds pass (by the clock; no clock, or one that stands still: about that), keys thrown away after
WAITS:  PHI     R8
WS1:    LDI     80H
        SEP     R4
        DW      KS_RTCRD
        PLO     R8
        LOAD    RC, 9000
WS2:    LDI     80H
        SEP     R4
        DW      KS_RTCRD
        STR     R2
        GLO     R8
        XOR
        LBNZ    WS3
        DEC     RC
        GHI     RC
        LBNZ    WS2
WS3:    GHI     R8
        SMI     1
        PHI     R8
        LBNZ    WS1
        LBR     DRAIN
; WIPE: nothing of the password left in RAM
WIPE:   LOAD    RF, XP
        LDI     60H
        LBR     ZEROB

; ---- the time and the log. NOW: the clock -> TNOW (no clock: 0s).  ADDLOG: an entry, kind D, with TNOW and BADN
NOW:    LOAD    RF, TNOW
        LDI     5
        SEP     R4
        DW      ZEROB
        SEP     R4
        DW      RTCGET
        LBDF    NW9
        LOAD    RD, YY
        LOAD    RF, TNOW
        LDI     5
        PLO     RC
NW1:    LDN     RD              ; YY MON DAY HOUR MIN: SEC .. YY backwards
        DEC     RD
        STR     RF
        INC     RF
        DEC     RC
        GLO     RC
        LBNZ    NW1
NW9:    SEP     R5
ADDLOG: PLO     RB
        LOAD    RD, LOGN
        LDN     RD
        SMI     NLOG            ; (never past the end, whatever is there)
        LBNF    AL1
        LDI     0
        STR     RD
AL1:    LDN     RD
        SEP     R4
        DW      LOGP
        LDN     RD              ; the next one
        ADI     1
        STR     RD
        XRI     NLOG
        LBNZ    AL2
        STR     RD
AL2:    LOAD    RD, TNOW
        LDI     5
        SEP     R4
        DW      COPYB
        GLO     RB
        STR     RF
        INC     RF
        LOAD    RD, BADN
        LDN     RD
        STR     RF
        INC     RF
        LDI     0
        STR     RF
        SEP     R5
; LOGP: D = an entry -> RF = it (RD kept)
LOGP:   PLO     RF
        LDI     0
        PHI     RF
        LDI     3               ; x 8
        PLO     RC
LP1:    GLO     RF
        SHL
        PLO     RF
        GHI     RF
        SHLC
        PHI     RF
        DEC     RC
        GLO     RC
        LBNZ    LP1
        GLO     RF
        ADI     LOW(LOGB)
        PLO     RF
        GHI     RF
        ADCI    HIGH(LOGB)
        PHI     RF
        SEP     R5
; PWHEN: the time at RD (YY MM DD hh mm) as 2026-12-22 14:05 (month 0: "(no clock)     ", as wide). RD past it
PWHEN:  INC     RD
        LDN     RD
        DEC     RD
        LBNZ    PH1
        SEP     R4
        DW      K_PIN
        DB      '(no clock)      ',0
        INC     RD
        INC     RD
        INC     RD
        INC     RD
        INC     RD
        SEP     R5
PH1:    SEP     R4
        DW      K_PIN
        DB      '20',0
        LDI     '-'
        SEP     R4
        DW      PH2
        LDI     '-'
        SEP     R4
        DW      PH2
        LDI     ' '
        SEP     R4
        DW      PH2
        LDI     ':'
        SEP     R4
        DW      PH2
        LDA     RD
        LBR     P2D
PH2:    STXD                    ; two digits, then D
        LDA     RD
        SEP     R4
        DW      P2D
        IRX
        LDX
        LBR     K_OUT
        INCL    "rtcget.inc"
        INCL    "p2d.inc"
SEC:    DS      1               ; SEC MIN HOUR DAY MON YY: in this order
MIN:    DS      1
HOUR:   DS      1
DAY:    DS      1
MON:    DS      1
YY:     DS      1
