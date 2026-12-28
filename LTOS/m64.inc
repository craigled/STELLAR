; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; m64.inc - sums with decimals, shared by CALC and CHART (INCL'd among a program's own routines; m64v.inc has its variables).
;   A number is 8 bytes, high first, signed: the value x 1,000,000 - six decimals, up to 9,223,372,036,854 either way.
;
;   MCPY    the 8 bytes at RF -> RD                      M0      the 8 bytes at RD: 0
;   MADD    [RD] + [RF] -> [RD]                          MSUB    [RD] - [RF] -> [RD], DF = 0: it went below 0
;   MNEG    [RD] with its sign turned round              MCMP    DF = 1: [RD] >= [RF], both 0 or more
;   MULDIV  MA x MB / MC -> MA, rounded if MRND is 1; what is left over (no sign) in MR. DF = 1: D = 1 MC is 0,
;           D = 2 the answer is too big. MB, MC changed.
;   MNUM    the number at RA (12  1,500  .25  3.14159) -> MA, RA past it. DF = 1: D = 1 no number there, 2 too big
;   MTXT    MA as text, no 0s at its end: RF -> it (0 after it). MA lost.
;   All of them use RB RC RD RF; MULDIV MNUM MTXT R7 R8 too.

MCPY:   LDI     8
        PLO     RB
MCP1:   LDA     RF
        STR     RD
        INC     RD
        DEC     RB
        GLO     RB
        LBNZ    MCP1
        SEP     R5
M0:     LDI     8
        PLO     RB
M01:    LDI     0
        STR     RD
        INC     RD
        DEC     RB
        GLO     RB
        LBNZ    M01
        SEP     R5
MADD:   LDI     7
        PLO     RB
MAD1:   INC     RD
        INC     RF
        DEC     RB
        GLO     RB
        LBNZ    MAD1
        LDI     8
        PLO     RB
        ADI     0               ; DF = 0
        SEX     RD
MAD2:   LDN     RF
        ADC
        STXD
        DEC     RF
        DEC     RB
        GLO     RB
        LBNZ    MAD2
        SEX     R2
        SEP     R5
MSUB:   LDI     7
        PLO     RB
MSB1:   INC     RD
        INC     RF
        DEC     RB
        GLO     RB
        LBNZ    MSB1
        LDI     8
        PLO     RB
        SMI     0               ; DF = 1
        SEX     RF
MSB2:   LDN     RD
        SMB
        STR     RD
        DEC     RD
        DEC     RF
        DEC     RB
        GLO     RB
        LBNZ    MSB2
        SEX     R2
        SEP     R5
MNEG:   LDI     7
        PLO     RB
MNG1:   INC     RD
        DEC     RB
        GLO     RB
        LBNZ    MNG1
        LDI     8
        PLO     RB
        SMI     0
MNG2:   LDN     RD
        XRI     0FFH
        ADCI    0
        STR     RD
        DEC     RD
        DEC     RB
        GLO     RB
        LBNZ    MNG2
        SEP     R5
MCMP:   LDI     8
        PLO     RB
MCM1:   LDA     RF
        STR     R2
        LDA     RD
        SM
        LBNZ    MCM9
        DEC     RB
        GLO     RB
        LBNZ    MCM1
        SMI     0
MCM9:   SEP     R5
; MABS: [RD] made 0 or more; MSGN turned round if it was not
MABS:   LDN     RD
        SHL
        LBNF    MAB9
        LOAD    RF, MSGN
        LDN     RF
        XRI     1
        STR     RF
        LBR     MNEG
MAB9:   SEP     R5

MULDIV: LOAD    RD, MSGN
        LDI     0
        STR     RD
        LOAD    RD, MA
        SEP     R4
        DW      MABS
        LOAD    RD, MB
        SEP     R4
        DW      MABS
        LOAD    RD, MC
        SEP     R4
        DW      MABS
        LOAD    RD, MC          ; / 0?
        LDI     8
        PLO     RB
        LDI     0
        STR     R2
MD1:    LDA     RD
        OR
        STR     R2
        DEC     RB
        GLO     RB
        LBNZ    MD1
        LDN     R2
        LBZ     MDZ
; ---- MP (16) = MA x MB: the upper half 0, the lower MA; 64 times: + MB if the bit going out is 1, all shifted right
        LOAD    RD, MP
        SEP     R4
        DW      M0
        LOAD    RF, MA          ; (RD = MP + 8)
        SEP     R4
        DW      MCPY
        LDI     64
        PLO     R8
MD2:    LOAD    RD, MP+15
        LDN     RD
        SHR
        LBNF    MD3             ; (DF = 0)
        LOAD    RD, MP
        LOAD    RF, MB
        SEP     R4
        DW      MADD            ; (DF: the carry)
MD3:    LOAD    RD, MP
        LDI     16
        PLO     RB
MD4:    LDN     RD
        SHRC
        STR     RD
        INC     RD
        DEC     RB
        GLO     RB
        LBNZ    MD4
        DEC     R8
        GLO     R8
        LBNZ    MD2
; ---- MP / MC -> MP, the rest in MR (just before MP): 128 times all 24 bytes shifted left, MC taken off when it goes
        LOAD    RD, MR
        SEP     R4
        DW      M0
        LDI     128
        PLO     R8
MD5:    LOAD    RD, MP+15
        LDI     24
        PLO     RB
        ADI     0
MD6:    LDN     RD
        SHLC
        STR     RD
        DEC     RD
        DEC     RB
        GLO     RB
        LBNZ    MD6
        LOAD    RD, MR
        LOAD    RF, MC
        SEP     R4
        DW      MCMP
        LBNF    MD7
        LOAD    RD, MR
        LOAD    RF, MC
        SEP     R4
        DW      MSUB
        LOAD    RD, MP+15
        LDN     RD
        ORI     1
        STR     RD
MD7:    DEC     R8
        GLO     R8
        LBNZ    MD5
        LOAD    RD, MP          ; too big?
        LDI     8
        PLO     RB
MD8:    LDA     RD
        LBNZ    MDB
        DEC     RB
        GLO     RB
        LBNZ    MD8
        LDN     RD
        SHL
        LBDF    MDB
        LOAD    RD, MA
        LOAD    RF, MP+8
        SEP     R4
        DW      MCPY
        LOAD    RD, MRND        ; to the nearest: + 1 if what is left is half or more
        LDN     RD
        LBZ     MD9
        LOAD    RD, MB          ; (MB = MC - MR: not more than MR?)
        LOAD    RF, MC
        SEP     R4
        DW      MCPY
        LOAD    RD, MB
        LOAD    RF, MR
        SEP     R4
        DW      MSUB
        LOAD    RD, MR
        LOAD    RF, MB
        SEP     R4
        DW      MCMP
        LBNF    MD9
        LOAD    RD, MA+7
        LDI     8
        PLO     RB
MDR1:   LDN     RD
        ADI     1
        STR     RD
        LBNF    MD9
        DEC     RD
        DEC     RB
        GLO     RB
        LBNZ    MDR1
MD9:    LOAD    RD, MSGN
        LDN     RD
        LBZ     MDOK
        LOAD    RD, MA
        SEP     R4
        DW      MNEG
MDOK:   ADI     0
        SEP     R5
MDZ:    SMI     0
        LDI     1
        SEP     R5
MDB:    SMI     0
        LDI     2
        SEP     R5

; M10: MA x 10. DF = 1: too big
M10:    LOAD    RD, MA+1        ; (from 0CCCH in its top two bytes: x 10 would not fit)
        LDN     RD
        SMI     0CCH
        DEC     RD
        LDN     RD
        SMBI    0CH
        LBDF    M109
        SEP     R4
        DW      M2X
        LOAD    RD, MB
        LOAD    RF, MA
        SEP     R4
        DW      MCPY
        SEP     R4
        DW      M2X
        SEP     R4
        DW      M2X
        LOAD    RD, MA
        LOAD    RF, MB
        SEP     R4
        DW      MADD
        ADI     0
M109:   SEP     R5
M2X:    LOAD    RD, MA
        LOAD    RF, MA
        LBR     MADD
; MDIG: MA + D (0-15)
MDIG:   STXD
        LOAD    RD, MB
        SEP     R4
        DW      M0
        DEC     RD
        IRX
        LDX
        STR     RD
        LOAD    RD, MA
        LOAD    RF, MB
        LBR     MADD

MNUM:   LOAD    RD, MA
        SEP     R4
        DW      M0
        LDI     0
        PLO     R7              ; R7.0 = 1: a digit seen; R7.1 = 1 + the decimals so far, 0: no point yet
        PHI     R7
        PHI     R8              ; R8.1 = 1: round up
MN1:    LDN     RA
        XRI     ','
        LBZ     MN7
        XRI     ',' XOR '.'
        LBNZ    MN2
        GHI     R7
        LBNZ    MN8             ; a second point: the end
        LDI     1
        PHI     R7
        LBR     MN7
MN2:    LDN     RA
        SMI     '0'
        LBNF    MN8
        SMI     10
        LBDF    MN8
        LDI     1
        PLO     R7
        GHI     R7
        XRI     7
        LBZ     MN5             ; six decimals: the next only rounds
        XRI     7 XOR 8
        LBZ     MN7
        SEP     R4
        DW      M10
        LBDF    MNB
        LDN     RA
        SMI     '0'
        SEP     R4
        DW      MDIG
        GHI     R7
        LBZ     MN7
        ADI     1
        PHI     R7
        LBR     MN7
MN5:    LDI     8
        PHI     R7
        LDN     RA
        SMI     '5'
        LBNF    MN7
        LDI     1
        PHI     R8
MN7:    INC     RA
        LBR     MN1
MN8:    GLO     R7
        LBZ     MNN
        GHI     R7              ; to six decimals
        LBNZ    MN9
        LDI     1
MN9:    PHI     R7
        SMI     7
        LBDF    MNA
        SEP     R4
        DW      M10
        LBDF    MNB
        GHI     R7
        ADI     1
        LBR     MN9
MNA:    GHI     R8
        SEP     R4
        DW      MDIG
        LOAD    RD, MA
        LDN     RD
        SHL
        LBDF    MNB
        SEP     R5
MNN:    SMI     0
        LDI     1
        SEP     R5
MNB:    SMI     0
        LDI     2
        SEP     R5

MTXT:   LOAD    RD, MSGN
        LDI     0
        STR     RD
        LOAD    RD, MA
        SEP     R4
        DW      MABS
        LOAD    RF, MBUF+23
        LDI     0
        STR     RF
        PLO     R7              ; R7.0 = the digits done, R7.1 = 1: one of the decimals was not 0
        PHI     R7
MT1:    LOAD    RD, MA          ; MA / 10: the digit -> RC.0
        LDI     8
        PLO     RB
        LDI     0
        PLO     RC
        PHI     RC              ; RC.1: any of it not 0
MT2:    LDN     RD
        PLO     R8
        LDI     8
        PHI     RB
MT3:    GLO     R8
        SHL
        PLO     R8
        GLO     RC
        SHLC
        PLO     RC
        SMI     10
        LBNF    MT4
        PLO     RC
        INC     R8
MT4:    GHI     RB
        SMI     1
        PHI     RB
        LBNZ    MT3
        GLO     R8
        STR     RD
        INC     RD
        LBZ     MT5
        LDI     1
        PHI     RC
MT5:    DEC     RB
        GLO     RB
        LBNZ    MT2
        GLO     R7
        SMI     6
        LBDF    MT7             ; a whole digit
        GLO     RC              ; a decimal: its 0s at the end are not kept
        LBNZ    MT6
        GHI     R7
        LBZ     MT8
MT6:    LDI     1
        PHI     R7
        LBR     MT7A
MT7:    LBNZ    MT7A
        GHI     R7              ; the first whole digit: the point before it
        LBZ     MT7A
        DEC     RF
        LDI     '.'
        STR     RF
MT7A:   DEC     RF
        GLO     RC
        ADI     '0'
        STR     RF
MT8:    INC     R7
        GLO     R7
        SMI     7
        LBNF    MT1
        GHI     RC
        LBNZ    MT1
        LOAD    RD, MSGN
        LDN     RD
        LBZ     MT9
        DEC     RF
        LDI     '-'
        STR     RF
MT9:    SEP     R5
MMIL:   DB      0,0,0,0,0,0FH,42H,40H   ; 1,000,000: a 1
