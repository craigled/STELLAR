; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; tr.asm - TR.PRG: TR [-c] [-d] [-s] set1 [set2] name - the file's characters changed or taken out, as Unix tr
;   (LTOS has no pipes, so the file is named; "TR ... > OUT.TXT" keeps the answer).
;     TR abc xyz name       a -> x, b -> y, c -> z (set2 shorter: its last character for the rest)
;     TR -d set1 name       the characters in set1 taken out
;     TR -s set1 name       a run of the same character from set1 made one
;     TR -s set1 set2 name  changed, then a run of one from set2 made one
;     TR -d -s set1 set2    taken out (set1), then runs of set2 made one
;     -c                    set1 is every character NOT in it (in order, $00 to $FF)
;   A set: characters; a-z (a range); \n \r \t \\ \- and \nnn (octal); [:upper:] [:lower:] [:alpha:] [:digit:]
;   [:alnum:] [:space:] [:blank:] [:punct:] [:xdigit:]; in quotes ('...' or "...") it may hold spaces.
;   As CAT: CR is dropped as it is read and a LF goes out as a new line, so \n is the line's end. 255 characters
;   a set at most. verify_tr.py holds it to a Python model (and the Mac's tr).
        CPU     1802
        INCL    "ltos.inc"
        INCL    "kapi.inc"
        INCL    "out/ksyms.inc"

MAP     EQU     5000H           ; a page: MAP[c] = what c becomes
FLG     EQU     5100H           ; a page: FLG[c] = F_IN1 + F_DEL + F_SQZ
SET1    EQU     5200H           ; set1, each character in order (N1 of them)
SET2    EQU     5300H           ; set2 (N2)
TMP     EQU     5400H           ; -c: set1's complement made here
F_IN1   EQU     1
F_DEL   EQU     2
F_SQZ   EQU     4

        ORG     PRGORG - 6
        DW      START, PEND - START, START
        ORG     PRGORG
START:  SEP     R4              ; the output held back until there is some (hold.inc)
        DW      HOLDO
        LOAD    RD, 032DH       ; built for this kernel? (it uses the kernel's routines directly)
        LDA     RD
        XRI     HIGH(KS_STAMPV)
        LBNZ    OLD
        LDN     RD
        XRI     LOW(KS_STAMPV)
        LBNZ    OLD
        SEP     R4
        DW      KS_MNTCHK
        LOAD    RD, VARS        ; the variables: 0
        LDI     VEND - VARS
        PLO     RC
ZV:     LDI     0
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        LBNZ    ZV
        LOAD    RD, MAP         ; MAP[c] = c, FLG[c] = 0
        LOAD    RA, FLG
ID1:    GLO     RD
        STR     RD
        LDI     0
        STR     RA
        INC     RA
        INC     RD
        GLO     RD
        LBNZ    ID1
; ---- the options: -c -d -s (together or apart)
OPT1:   SEP     R4
        DW      K_SKIPSP
        LDN     RF
        XRI     '-'
        LBNZ    OPT9
        INC     RF
OPT2:   LDN     RF
        LBZ     USE
        XRI     ' '
        LBZ     OPT1
        LDA     RF
        ORI     20H
        XRI     'c'
        LBNZ    OP3
        LOAD    RD, OPTC
        LBR     OP5
OP3:    XRI     'c' XOR 'd'
        LBNZ    OP4
        LOAD    RD, OPTD
        LBR     OP5
OP4:    XRI     'd' XOR 's'
        LBNZ    USE
        LOAD    RD, OPTS
OP5:    LDI     1
        STR     RD
        LBR     OPT2
; ---- set1, then set2 and the name, or the name alone
OPT9:   LDN     RF
        LBZ     USE
        LOAD    RB, SET1
        SEP     R4
        DW      GETSET
        LOAD    RD, N1
        GLO     RB
        STR     RD
        SEP     R4
        DW      K_SKIPSP
        LDN     RF
        LBZ     USE             ; no name
        LOAD    RD, AWORD       ; (the next word: set2, or the name)
        GHI     RF
        STR     RD
        INC     RD
        GLO     RF
        STR     RD
        LOAD    RB, SET2
        SEP     R4
        DW      GETSET
        LOAD    RD, N2
        GLO     RB
        STR     RD
        SEP     R4
        DW      K_SKIPSP
        LDN     RF
        LBNZ    TWO
        LOAD    RD, AWORD       ; nothing after it: it was the name
        LDA     RD
        PHI     RF
        LDN     RD
        PLO     RF
        LOAD    RD, N2
        LDI     0
        STR     RD
        LBR     NAMEOK
TWO:    LOAD    RD, HAS2
        LDI     1
        STR     RD
NAMEOK: LOAD    RD, NAMEP
        GHI     RF
        STR     RD
        INC     RD
        GLO     RF
        STR     RD
; ---- -c: set1 becomes every character not in it
        LOAD    RD, OPTC
        LDN     RD
        LBZ     NC
        LOAD    RA, SET1
        LOAD    RD, N1
        LDN     RD
        PLO     RC
        LDI     F_IN1
        SEP     R4
        DW      SETF
        LOAD    RD, FLG
        LOAD    RB, TMP
CP1:    LDN     RD
        ANI     F_IN1
        LBNZ    CP2
        GLO     RD
        SEP     R4
        DW      ADDC
CP2:    INC     RD
        GLO     RD
        LBNZ    CP1
        GLO     RB
        PLO     RC
        LOAD    RD, N1
        GLO     RC
        STR     RD
        LOAD    RA, TMP
        LOAD    RD, SET1
CP3:    GLO     RC
        LBZ     NC
        LDA     RA
        STR     RD
        INC     RD
        DEC     RC
        LBR     CP3
; ---- what the sets say: delete, or change; then squeeze
NC:     LOAD    RD, OPTD
        LDN     RD
        LBZ     VT1
        LOAD    RD, OPTS        ; -d: a set2 only with -s
        LDN     RD
        LBNZ    VD1
        LOAD    RD, HAS2
        LDN     RD
        LBNZ    USE
        LBR     VD2
VD1:    LOAD    RD, HAS2
        LDN     RD
        LBZ     USE
VD2:    LOAD    RA, SET1
        LOAD    RD, N1
        LDN     RD
        PLO     RC
        LDI     F_DEL
        SEP     R4
        DW      SETF
        LBR     SQ
VT1:    LOAD    RD, HAS2        ; no -d: two sets, or one with -s
        LDN     RD
        LBNZ    VT2
        LOAD    RD, OPTS
        LDN     RD
        LBZ     USE
        LBR     SQ
VT2:    LOAD    RD, N2          ; set2 empty: nothing to change to
        LDN     RD
        LBZ     USE
        SMI     1
        PHI     R7              ; R7.1 = set2's last place
        LDI     0
        PLO     R7              ; R7.0 = i
TM1:    LOAD    RD, N1          ; MAP[set1[i]] = set2[min(i, N2 - 1)]
        LDN     RD
        STR     R2
        GLO     R7
        XOR
        LBZ     SQ
        GHI     R7
        STR     R2
        GLO     R7
        SD                      ; (N2 - 1) - i: DF = 1 if i is within set2
        GLO     R7
        LBDF    TM2
        GHI     R7
TM2:    PLO     RA
        LDI     HIGH(SET2)
        PHI     RA
        LDN     RA
        PLO     R8
        GLO     R7
        PLO     RA
        LDI     HIGH(SET1)
        PHI     RA
        LDN     RA
        PLO     RA
        LDI     HIGH(MAP)
        PHI     RA
        GLO     R8
        STR     RA
        GLO     R7
        ADI     1
        PLO     R7
        LBR     TM1
SQ:     LOAD    RD, OPTS        ; -s: the last set named
        LDN     RD
        LBZ     RUN
        LOAD    RD, HAS2
        LDN     RD
        LBZ     SQ1
        LOAD    RA, SET2
        LOAD    RD, N2
        LBR     SQ2
SQ1:    LOAD    RA, SET1
        LOAD    RD, N1
SQ2:    LDN     RD
        PLO     RC
        LDI     F_SQZ
        SEP     R4
        DW      SETF
; ---- the file a sector at a time, each character through the tables
RUN:    LOAD    RD, NAMEP
        LDA     RD
        PHI     RF
        LDN     RD
        PLO     RF
        SEP     R4
        DW      KS_NAMEARG      ; (not there, a folder ...: the kernel says so, back to the prompt)
        SEP     R4
        DW      KS_FOPEN
        SEP     R4              ; the output from here on: where the line said (hold.inc)
        DW      GOUTO
RD1:    SEP     R4
        DW      KS_FREAD        ; RC = its bytes in DATBUF
        LBDF    REOF
        LOAD    RF, KS_DATBUF
RD2:    GHI     RC
        LBNZ    RD3
        GLO     RC
        LBZ     RD1
RD3:    DEC     RC
        LDA     RF
        XRI     0DH
        LBZ     RD2             ; CR: dropped
        XRI     0DH
        PLO     RD
        LDI     HIGH(FLG)
        PHI     RD
        LDN     RD
        ANI     F_DEL
        LBNZ    RD2             ; taken out
        LDI     HIGH(MAP)
        PHI     RD
        LDN     RD              ; what it becomes
        PLO     RD
        LDI     HIGH(FLG)
        PHI     RD
        LDN     RD
        ANI     F_SQZ
        LBZ     RD5
        LOAD    RA, LASTV       ; to be squeezed: the same as the last one out?
        LDA     RA
        LBZ     RD5
        GLO     RD
        STR     R2
        LDN     RA
        XOR
        LBZ     RD2
RD5:    LOAD    RA, LASTV
        LDI     1
        STR     RA
        INC     RA
        GLO     RD
        STR     RA
        XRI     0AH
        LBZ     RDLF
        GLO     RD
        SEP     R4
        DW      F_TYPE
        LBR     RD2
RDLF:   SEP     R4
        DW      K_PCRLF
        LBR     RD2
REOF:   XRI     2               ; D = 2: the chain or the card failed
        LBNZ    DONE
        SEP     R4
        DW      K_TTYON
        SEP     R4
        DW      K_PIN
        DB      0DH,0AH,'** the file could not be read to its end **',0DH,0AH,0
        LBR     ST1
DONE:   SEP     R5
USE:    SEP     R4
        DW      K_PIN
        DB      'TR [-c] [-d] [-s] set1 [set2] name - characters changed or taken out',0DH,0AH,0
ST1:    LOAD    RD, K_STAT
        LDI     1
        STR     RD
        SEP     R5
OLD:    SEP     R4
        DW      K_PIN
        DB      'Not for this kernel - install LTOS again.',0DH,0AH,0
        SEP     R5

; SETF: FLG[c] |= D for each c of the RC.0 characters at RA. (RA RC RD R9 used)
SETF:   PHI     R9
SF1:    GLO     RC
        LBZ     SF9
        LDA     RA
        PLO     RD
        LDI     HIGH(FLG)
        PHI     RD
        GHI     R9
        STR     R2
        LDN     RD
        OR
        STR     RD
        DEC     RC
        LBR     SF1
SF9:    SEP     R5

; ADDC: D onto the set at RB (RB.0 its count: 255 at most)
ADDC:   PLO     RE
        GLO     RB
        XRI     0FFH
        LBZ     AC9
        GLO     RE
        STR     RB
        INC     RB
AC9:    SEP     R5

; GETSET: the word at RF (in quotes or not) -> its characters onto the set at RB; RF past it. (R7 R8 R9 RA used)
GETSET: LDI     0
        PLO     R9              ; R9.0: the quote (0: a space ends the word)
        LDN     RF
        XRI     27H
        LBZ     GS0
        LDN     RF
        XRI     22H
        LBNZ    GS1
GS0:    LDA     RF
        PLO     R9
GS1:    LDN     RF              ; [:class:]?
        XRI     '['
        LBNZ    GS2
        INC     RF
        LDN     RF
        DEC     RF
        XRI     ':'
        LBNZ    GS2
        SEP     R4
        DW      GCLASS
        LBNF    GS1
GS2:    SEP     R4
        DW      GETC
        LBDF    GSEND
        PLO     R7              ; c
        LDN     RF              ; c-d?
        XRI     '-'
        LBNZ    GS4
        INC     RF
        SEP     R4
        DW      GETC
        LBDF    GSDASH
        PHI     R7              ; d
        STR     R2
        GLO     R7
        SD                      ; d - c: DF = 0, a range backwards: nothing
        LBNF    GS1
GS3:    GLO     R7
        SEP     R4
        DW      ADDC
        GLO     R7
        STR     R2
        GHI     R7
        XOR
        LBZ     GS1
        GLO     R7
        ADI     1
        PLO     R7
        LBR     GS3
GSDASH: GLO     R7              ; c- at the word's end: c, then -
        SEP     R4
        DW      ADDC
        LDI     '-'
        SEP     R4
        DW      ADDC
        LBR     GSEND
GS4:    GLO     R7
        SEP     R4
        DW      ADDC
        LBR     GS1
GSEND:  GLO     RB
        SEP     R5

; GETC: the word's next character at RF (R9.0 its quote) -> D, DF = 0; the word's end: DF = 1 (RF past a quote).
;   \n \r \t, \nnn (octal), \x: x itself. (R8 used)
GETC:   LDN     RF
        LBZ     GCEND
        PLO     RE
        GLO     R9
        LBNZ    GCQ
        GLO     RE
        XRI     ' '
        LBZ     GCEND
        LBR     GC1
GCQ:    STR     R2
        GLO     RE
        XOR
        LBNZ    GC1
        INC     RF              ; the closing quote
        LBR     GCEND
GC1:    INC     RF
        GLO     RE
        XRI     5CH
        LBNZ    GCRET
        LDN     RF
        LBZ     GCRET           ; \ last: itself
        LDA     RF
        PLO     RE
        XRI     'n'
        LBNZ    GC2
        LDI     0AH
        LBR     GCSET
GC2:    GLO     RE
        XRI     'r'
        LBNZ    GC3
        LDI     0DH
        LBR     GCSET
GC3:    GLO     RE
        XRI     't'
        LBNZ    GC4
        LDI     09H
        LBR     GCSET
GC4:    GLO     RE              ; 0-7: octal (up to 3 digits); anything else: itself
        SMI     '0'
        LBNF    GCRET
        SMI     8
        LBDF    GCRET
        GLO     RE
        SMI     '0'
        PLO     RE
        LDI     2
        PLO     R8
GC5:    LDN     RF
        SMI     '0'
        LBNF    GCRET
        SMI     8
        LBDF    GCRET
        LDA     RF
        SMI     '0'
        STR     R2
        GLO     RE
        SHL
        SHL
        SHL
        OR
        PLO     RE
        DEC     R8
        GLO     R8
        LBNZ    GC5
        LBR     GCRET
GCSET:  PLO     RE
GCRET:  GLO     RE
        ADI     0               ; DF = 0
        SEP     R5
GCEND:  SMI     0               ; DF = 1
        SEP     R5

; GCLASS: RF at [: - a class's characters onto the set at RB, RF past :], DF = 0; not one: DF = 1. (R7 R8 RA used)
GCLASS: LOAD    R8, CLT
GL1:    LDN     R8
        LBZ     GLNO
        GLO     RF              ; RA = the name's start
        ADI     2
        PLO     RA
        GHI     RF
        ADCI    0
        PHI     RA
GL2:    LDA     R8
        LBZ     GL3
        STR     R2
        LDA     RA
        XOR
        LBZ     GL2
GL2S:   LDA     R8              ; not this one: past its name
        LBNZ    GL2S
        LBR     GLSKIP
GL3:    LDA     RA
        XRI     ':'
        LBNZ    GLSKIP
        LDA     RA
        XRI     ']'
        LBNZ    GLSKIP
        GHI     RA
        PHI     RF
        GLO     RA
        PLO     RF
GL4:    LDA     R8              ; its ranges (lo, hi; 0 ends)
        LBZ     GLOK
        PLO     R7
        LDA     R8
        PHI     R7
GL5:    GLO     R7
        SEP     R4
        DW      ADDC
        GLO     R7
        STR     R2
        GHI     R7
        XOR
        LBZ     GL4
        GLO     R7
        ADI     1
        PLO     R7
        LBR     GL5
GLOK:   ADI     0               ; DF = 0
        SEP     R5
GLSKIP: LDA     R8              ; past its ranges
        LBZ     GL1
        INC     R8
        LBR     GLSKIP
GLNO:   SMI     0               ; DF = 1
        SEP     R5
CLT:    DB      'upper',0,'A','Z',0
        DB      'lower',0,'a','z',0
        DB      'alpha',0,'A','Z','a','z',0
        DB      'digit',0,'0','9',0
        DB      'alnum',0,'0','9','A','Z','a','z',0
        DB      'space',0,09H,0DH,' ',' ',0
        DB      'blank',0,09H,09H,' ',' ',0
        DB      'punct',0,'!','/',':','@','[',60H,'{','~',0
        DB      'xdigit',0,'0','9','A','F','a','f',0
        DB      0
        INCL    "hold.inc"
PEND:
VARS:
OPTC:   DS      1
OPTD:   DS      1
OPTS:   DS      1
HAS2:   DS      1
N1:     DS      1
N2:     DS      1
LASTV:  DS      1               ; (LASTV, LAST: in this order)
LAST:   DS      1
AWORD:  DS      2
NAMEP:  DS      2
VEND:
        END
