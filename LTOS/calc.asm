; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; calc.asm - CALC.PRG: CALC [-x] sum - a sum worked out at the prompt: + - * / % (what is left over) ^ (to the power)
;   and ( ), with decimals. * / % before + -, ^ before them; -2^2 is -4. $30FF or 0x30FF: hexadecimal.
;     -x  the answer in hexadecimal (a whole number: four digits, or eight when it needs them)
;   Numbers: m64.inc's, six decimals, up to nine million million. verify_calc.py checks it against Python.
;
;   EXPR TERM FACT POW PRIM call each other as the sum is read (RA); the numbers wait on a stack of their own (R9 -> the
;   next free place, 8 bytes each). A mistake: said, $? = 1, and back to the prompt from wherever it is.
        CPU     1802
        INCL    "ltos.inc"
        INCL    "kapi.inc"
NVAL    EQU     24              ; the numbers that can wait
NPAR    EQU     20              ; ( and - inside each other

        ORG     PRGORG - 6
        DW      START, PEND - START, START
        ORG     PRGORG
START:  SEP     R4              ; the output held back until there is some (hold.inc)
        DW      HOLDO
        LOAD    RD, HEXF
        LDI     0
        STR     RD
        INC     RD              ; DEEP
        STR     RD
        SEP     R4
        DW      K_SKIPSP
        LDN     RF
        LBZ     USE
        XRI     '-'             ; -x (and then a space: -x is no sum)
        LBNZ    ST2
        INC     RF
        LDA     RF
        ANI     0DFH
        XRI     'X'
        LBNZ    ST1
        LDN     RF
        XRI     ' '
        LBNZ    ST1
        LOAD    RD, HEXF
        LDI     1
        STR     RD
        LBR     ST2
ST1:    DEC     RF
        DEC     RF
ST2:    GHI     RF
        PHI     RA
        GLO     RF
        PLO     RA
        LOAD    R9, VALS
        SEP     R4
        DW      PEEK
        LBZ     USE
        SEP     R4
        DW      EXPR
        SEP     R4
        DW      PEEK
        LBZ     DONE
        XRI     '='             ; (3+4= : as people write it)
        LBNZ    BADX
        INC     RA
        SEP     R4
        DW      PEEK
        LBNZ    BADX
DONE:   SEP     R4              ; the output from here on: where the line said (hold.inc)
        DW      GOUTO
        LOAD    RD, HEXF
        LDN     RD
        LBNZ    HEXO
        LOAD    RD, MA
        LOAD    RF, VALS
        SEP     R4
        DW      MCPY
        SEP     R4
        DW      MTXT
        SEP     R4
        DW      F_MSG
END1:   SEP     R4
        DW      K_PCRLF
        SEP     R5
; ---- -x: the whole number, minus as two's complement
HEXO:   LOAD    RD, MRND
        LDI     0
        STR     RD
        LOAD    RD, MA
        LOAD    RF, VALS
        SEP     R4
        DW      MCPY
        SEP     R4
        DW      ONEB            ; MB = 1
        SEP     R4
        DW      MILC            ; MC = 1,000,000
        SEP     R4
        DW      MULDIV
        LOAD    RD, MA          ; the bytes above the low two: all 0, or all FF (and the next bit 1): four digits
        LDN     RD
        SHL
        LDI     0
        LSNF
        LDI     0FFH
        PLO     RC              ; RC.0 = what they should be
        LDI     6
        PLO     RB
HX1:    LDA     RD
        STR     R2
        GLO     RC
        XOR
        LBNZ    HX2
        DEC     RB
        GLO     RB
        LBNZ    HX1
        GLO     RC
        LBZ     HX3
        LDN     RD
        SHL
        LBDF    HX3
HX2:    LOAD    RD, MA+4
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RD
        GHI     RC
        PHI     RD
        SEP     R4
        DW      K_PHEX4
HX3:    LOAD    RD, MA+6
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RD
        GHI     RC
        PHI     RD
        SEP     R4
        DW      K_PHEX4
        LBR     END1

; PEEK: past spaces and quotes: D = the character there (RA at it)
PEEK:   LDN     RA
        XRI     ' '
        LBZ     PEE1
        XRI     ' ' XOR '"'
        LBZ     PEE1
        XRI     '"' XOR 27H
        LBZ     PEE1
        LDN     RA
        SEP     R5
PEE1:   INC     RA
        LBR     PEEK

EXPR:   SEP     R4
        DW      TERM
EX1:    SEP     R4
        DW      PEEK
        XRI     '+'
        LBZ     EX2
        XRI     '+' XOR '-'
        LBNZ    EX9
        INC     RA
        SEP     R4
        DW      TERM
        SEP     R4              ; a - b: b turned round, then added
        DW      TOPN
        LBR     EX3
EX2:    INC     RA
        SEP     R4
        DW      TERM
EX3:    SEP     R4
        DW      TOPA            ; RF -> the last, RD -> the one before
        SEP     R4
        DW      MADDV
        SEP     R4
        DW      DROP
        LBR     EX1
EX9:    SEP     R5

TERM:   SEP     R4
        DW      FACT
TE1:    SEP     R4
        DW      PEEK
        XRI     '*'
        LBZ     TEM
        XRI     '*' XOR '/'
        LBZ     TED
        XRI     '/' XOR '%'
        LBNZ    EX9
        INC     RA
        SEP     R4
        DW      FACT
        SEP     R4              ; a % b: what a / b leaves over, with a's sign
        DW      TWOC            ; MA = a, MC = b
        SEP     R4
        DW      ONEB
        SEP     R4
        DW      DOMD
        SEP     R4
        DW      TOPA
        GHI     RD
        PHI     RF
        GLO     RD
        PLO     RF
        LDN     RF              ; (a's sign, kept)
        STXD
        GHI     RF
        PHI     RD
        GLO     RF
        PLO     RD
        LOAD    RF, MR
        SEP     R4
        DW      MCPY
        IRX
        LDX
        SHL
        SEP     R4
        DW      DROP            ; (keeps DF)
        LBNF    TE1
        SEP     R4
        DW      TOPN
        LBR     TE1
TEM:    INC     RA
        SEP     R4
        DW      FACT
        SEP     R4
        DW      MULT
        LBR     TE1
TED:    INC     RA
        SEP     R4
        DW      FACT
        SEP     R4              ; a / b: a x 1,000,000 / b
        DW      TWOC
        LOAD    RD, MB
        LOAD    RF, MMIL
        SEP     R4
        DW      MCPY
TE5:    SEP     R4
        DW      DOMD
        SEP     R4
        DW      DROP
        SEP     R4
        DW      PUTT
        LBR     TE1

FACT:   SEP     R4
        DW      PEEK
        XRI     '+'
        LBZ     FA1
        XRI     '+' XOR '-'
        LBNZ    POW
        INC     RA
        SEP     R4
        DW      DEEPER
        SEP     R4
        DW      FACT
        SEP     R4
        DW      UNDEEP
        LBR     TOPN
FA1:    INC     RA
        LBR     FACT

; POW: a number, or it to the power of another: squared again and again, x where the power has a 1
POW:    SEP     R4
        DW      PRIM
        SEP     R4
        DW      PEEK
        XRI     '^'
        LBNZ    EX9
        INC     RA
        SEP     R4
        DW      DEEPER
        SEP     R4
        DW      FACT
        SEP     R4
        DW      UNDEEP
        SEP     R4              ; the power: a whole number, -9999 to 9999 -> PW (2), its sign in PWS
        DW      TOP
        LOAD    RD, MA
        SEP     R4
        DW      MCPY
        SEP     R4
        DW      DROP
        SEP     R4
        DW      ONEB
        SEP     R4
        DW      MILC
        SEP     R4
        DW      DOMD
        LOAD    RD, MSGN
        LDN     RD
        PLO     RC
        LOAD    RD, PWS
        GLO     RC
        STR     RD
        LBZ     PO1
        LOAD    RD, MA
        SEP     R4
        DW      MNEG
PO1:    LOAD    RD, MR          ; a fraction left: not a whole number
        LDI     8
        PLO     RB
PO2:    LDA     RD
        LBNZ    BADP
        DEC     RB
        GLO     RB
        LBNZ    PO2
        LOAD    RD, MA
        LDI     6
        PLO     RB
PO3:    LDA     RD
        LBNZ    BADP
        DEC     RB
        GLO     RB
        LBNZ    PO3
        LOAD    RF, PW
        LDA     RD
        STR     RF
        SMI     HIGH(10000)
        LBDF    BADP
        INC     RF
        LDN     RD
        STR     RF
        SEP     R4              ; the answer so far: 1, on the stack above the number
        DW      ROOM
        GHI     R9
        PHI     RD
        GLO     R9
        PLO     RD
        LOAD    RF, MMIL
        SEP     R4
        DW      MCPY
        SEP     R4
        DW      GROW
PO4:    LOAD    RD, PW          ; PW / 2: the bit that goes out
        LDN     RD
        SHR
        STR     RD
        INC     RD
        LDN     RD
        SHRC
        STR     RD
        LBNF    PO5
        SEP     R4              ; the answer x the number
        DW      TOPA
        SEP     R4
        DW      TWOB
        SEP     R4
        DW      MILC
        SEP     R4
        DW      DOMD
        SEP     R4
        DW      PUTT
PO5:    LOAD    RD, PW
        LDA     RD
        LBNZ    PO6
        LDN     RD
        LBZ     PO7
PO6:    SEP     R4              ; the number squared
        DW      TOPA
        GHI     RD
        PHI     RF
        GLO     RD
        PLO     RF
        SEP     R4
        DW      TWOB
        SEP     R4
        DW      MILC
        SEP     R4
        DW      DOMD
        SEP     R4
        DW      DROP
        SEP     R4
        DW      PUTT
        SEP     R4
        DW      GROW
        LBR     PO4
PO7:    LOAD    RD, PWS         ; a minus power: 1 / it
        LDN     RD
        LBZ     PO8
        SEP     R4
        DW      TOP
        LOAD    RD, MC
        SEP     R4
        DW      MCPY
        LOAD    RD, MA
        LOAD    RF, MMIL
        SEP     R4
        DW      MCPY
        LOAD    RD, MB
        LOAD    RF, MMIL
        SEP     R4
        DW      MCPY
        SEP     R4
        DW      DOMD
        SEP     R4
        DW      PUTT
PO8:    SEP     R4              ; the answer into the number's place
        DW      TOPA
        SEP     R4
        DW      MCPY
        LBR     DROP

PRIM:   SEP     R4
        DW      PEEK
        LBZ     BADX
        XRI     '('
        LBZ     PR5
        XRI     '(' XOR '$'
        LBZ     PRH
        LDN     RA              ; 0x..
        XRI     '0'
        LBNZ    PR1
        INC     RA
        LDN     RA
        ANI     0DFH
        XRI     'X'
        LBZ     PRH
        DEC     RA
PR1:    SEP     R4
        DW      MNUM
        LBNF    PR3
        SMI     2
        LBZ     BIG
        LBR     BADX
PR3:    SEP     R4
        DW      ROOM
        SEP     R4
        DW      GROW
        LBR     PUTT
PR5:    INC     RA
        SEP     R4
        DW      DEEPER
        SEP     R4
        DW      EXPR
        SEP     R4
        DW      UNDEEP
        SEP     R4
        DW      PEEK
        XRI     ')'
        LBNZ    NOBR
        INC     RA
        SEP     R5
PRH:    INC     RA              ; hexadecimal
        LOAD    RD, MA
        SEP     R4
        DW      M0
        LDI     0
        PHI     R7
PH1:    LDN     RA
        SMI     '0'
        LBNF    PH8
        SMI     10
        LBNF    PH2
        LDN     RA
        ANI     0DFH
        SMI     'A'
        LBNF    PH8
        SMI     6
        LBDF    PH8
PH2:    ADI     10              ; (0-9: -10..-1, + 10; A-F: -6..-1, + 16)
        PLO     R7
        LDN     RA
        SMI     'A'
        LBNF    PH3
        GLO     R7
        ADI     6
        PLO     R7
PH3:    LOAD    RD, MA+4        ; nine digits: too big
        LDN     RD
        ANI     0F0H
        LBNZ    BIG
        LDI     4
        PHI     R7
PH4:    SEP     R4
        DW      M2X
        GHI     R7
        SMI     1
        PHI     R7
        LBNZ    PH4
        GLO     R7
        SEP     R4
        DW      MDIG
        LDI     1
        PHI     R7
        INC     RA
        LBR     PH1
PH8:    GHI     R7
        LBZ     BADX
        LOAD    RD, MB
        LOAD    RF, MMIL
        SEP     R4
        DW      MCPY
        LOAD    RD, MC
        SEP     R4
        DW      M0
        DEC     RD
        LDI     1
        STR     RD
        SEP     R4
        DW      DOMD
        LBR     PR3

; MULT: the last two on the stack x -> one
MULT:   SEP     R4
        DW      TOPA
        SEP     R4
        DW      TWOB
        SEP     R4
        DW      MILC
        SEP     R4
        DW      DOMD
        SEP     R4
        DW      DROP
        LBR     PUTT
; TWOB: [RD] -> MA, [RF] -> MB.  TWOC: the stack's last but one -> MA, its last -> MC
TWOB:   GHI     RD
        PHI     R7
        GLO     RD
        PLO     R7
        LOAD    RD, MB
        SEP     R4
        DW      MCPY
        GHI     R7
        PHI     RF
        GLO     R7
        PLO     RF
        LOAD    RD, MA
        LBR     MCPY
TWOC:   SEP     R4
        DW      TOP
        LOAD    RD, MC
        SEP     R4
        DW      MCPY
        SEP     R4
        DW      TOPA
        GHI     RD
        PHI     RF
        GLO     RD
        PLO     RF
        LOAD    RD, MA
        LBR     MCPY
ONEB:   LOAD    RD, MB          ; MB = 1 (the bare 1, not 1,000,000)
        SEP     R4
        DW      M0
        DEC     RD
        LDI     1
        STR     RD
        SEP     R5
MILC:   LOAD    RD, MC
        LOAD    RF, MMIL
        LBR     MCPY
; DOMD: MULDIV, to the nearest; its mistakes said
DOMD:   LOAD    RD, MRND
        LDI     1
        STR     RD
        SEP     R4
        DW      MULDIV
        LBNF    EX9
        SMI     1
        LBNZ    BIG
        SEP     R4
        DW      K_PIN
        DB      'That divides by 0.',0
        LBR     FAIL
; MADDV: MADD, and too big if two of one sign give the other
MADDV:  LDN     RD
        STR     R2
        LDN     RF
        XOR
        PLO     R7              ; (bit 7: 1 when their signs differ)
        LDN     RF
        PHI     R7
        SEP     R4
        DW      MADD
        INC     RD              ; the answer's first byte
        LDN     RD
        STR     R2
        GHI     R7
        XOR
        ANI     80H
        LBZ     EX9
        GLO     R7
        ANI     80H
        LBZ     BIG
        SEP     R5
; ---- the numbers' stack (R9). TOP: RF -> the last.  TOPA: and RD -> the one before.  TOPN: the last turned round.
;      DROP: the last off (DF kept).  GROW: one more place.  ROOM: is there one?  PUTT: MA -> the last
TOPA:   GLO     R9
        SMI     16
        PLO     RD
        GHI     R9
        SMBI    0
        PHI     RD
TOP:    GLO     R9
        SMI     8
        PLO     RF
        GHI     R9
        SMBI    0
        PHI     RF
        SEP     R5
TOPN:   SEP     R4
        DW      TOP
        GHI     RF
        PHI     RD
        GLO     RF
        PLO     RD
        LBR     MNEG
DROP:   DEC     R9
        DEC     R9
        DEC     R9
        DEC     R9
        DEC     R9
        DEC     R9
        DEC     R9
        DEC     R9
        SEP     R5
GROW:   INC     R9
        INC     R9
        INC     R9
        INC     R9
        INC     R9
        INC     R9
        INC     R9
        INC     R9
        SEP     R5
ROOM:   GLO     R9
        SMI     LOW(VALSE)
        GHI     R9
        SMBI    HIGH(VALSE)
        LBDF    LONGX
        SEP     R5
PUTT:   SEP     R4
        DW      TOP
        GHI     RF
        PHI     RD
        GLO     RF
        PLO     RD
        LOAD    RF, MA
        LBR     MCPY
DEEPER: LOAD    RD, DEEP
        LDN     RD
        ADI     1
        STR     RD
        SMI     NPAR+1
        LBDF    LONGX
        SEP     R5
UNDEEP: LOAD    RD, DEEP
        LDN     RD
        SMI     1
        STR     RD
        SEP     R5

USE:    SEP     R4
        DW      K_PIN
        DB      'Usage: CALC [-x] sum   as in CALC 3*(4+5)   (+ - * / % ^ and brackets; -x: in hex)',0
        LBR     FAIL
BADP:   SEP     R4
        DW      K_PIN
        DB      'A power must be a whole number, 9999 at most.',0
        LBR     FAIL
BIG:    SEP     R4
        DW      K_PIN
        DB      'That is too big a number.',0
        LBR     FAIL
LONGX:  SEP     R4
        DW      K_PIN
        DB      'That sum is too long: too much inside brackets.',0
        LBR     FAIL
NOBR:   SEP     R4
        DW      K_PIN
        DB      'A ) is missing.',0
        LBR     FAIL
BADX:   SEP     R4              ; what is there instead
        DW      PEEK
        LBZ     BAD2
        SEP     R4
        DW      K_PIN
        DB      'That is not a sum, from here on: ',0
        GHI     RA
        PHI     RF
        GLO     RA
        PLO     RF
        SEP     R4
        DW      F_MSG
        LBR     FAIL
BAD2:   SEP     R4
        DW      K_PIN
        DB      'A number is missing at the end.',0
FAIL:   SEP     R4
        DW      K_PCRLF
        LOAD    RD, K_STAT
        LDI     1
        STR     RD
        LBR     K_MAIN
        INCL    "m64.inc"
        INCL    "hold.inc"
PEND:
        INCL    "m64v.inc"
HEXF:   DS      1
DEEP:   DS      1
PWS:    DS      1
PW:     DS      2
VALS:   DS      NVAL*8
VALSE:
        END
