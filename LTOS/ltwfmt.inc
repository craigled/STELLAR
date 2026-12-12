; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; ltwfmt.inc - in each LTWRITER overlay (ltwov1.asm, ltwov2.asm): a label made from PVAL (its own variable) in the
;   style PKIND / PUP, with PTERM after it (ltwout.inc's).
; FMT: PVAL in the style PKIND / PUP, then PTERM -> at RF (RF on)
YFMT:    LOAD    RD, PVAL
        LDN     RD
YFMTD:   PLO     RB              ; (YFMTD: D the number, not PVAL)
        LOAD    RD, PKIND
        LDN     RD
        XRI     K_DEC
        LBZ      YFD
        XRI     K_DEC XOR K_LET
        LBZ      YFL
        LOAD    R9, YROML + 4    ; Roman: hundreds (c d m), tens (x l c), ones (i v x)
        LDI     100
        SEP     R4
        DW      YFROM
        LDI     10
        SEP     R4
        DW      YFROM
        LDI     1
        SEP     R4
        DW      YFROM
        LBR     YFT
YFL:     GLO     RB              ; a letter
        ADI     'a' - 1
        STR     RF
        SEP     R4
        DW      YFCASE
        LBR     YFT
YFD:     LDI     0               ; digits: no 0s before
        PHI     RB
        LDI     100
        SEP     R4
        DW      YFDIG
        LDI     10
        SEP     R4
        DW      YFDIG
        LDI     1
        PHI     RB
        SEP     R4
        DW      YFDIG
YFT:     LOAD    RD, PTERM
        LDN     RD
        STR     RF
        INC     RF
        SEP     R5
; FDIG: RB.0 / D: the digit (RB.1 = 1 or it is not 0: written), RB.0 the rest
YFDIG:   STR     R2
        LDI     0
        PLO     RC
YFG1:    GLO     RB
        SM
        LBNF     YFG2
        PLO     RB
        INC     RC
        LBR      YFG1
YFG2:    GLO     RC
        LBNZ     YFG3
        GHI     RB
        LBZ      YFG9
YFG3:    GLO     RC
        ADI     '0'
        STR     RF
        INC     RF
        LDI     1
        PHI     RB
YFG9:    SEP     R5
; FROM: RB.0 / D: that digit in Roman, with the letters at R9 (one, five, ten; R9 on to the next three)
YFROM:   STR     R2
        LDI     0
        PLO     RC
YFR1:    GLO     RB
        SM
        LBNF     YFR2
        PLO     RB
        INC     RC
        LBR      YFR1
YFR2:    GLO     RC              ; its pattern (5 bytes each)
        SHL
        SHL
        STR     R2
        GLO     RC
        ADD
        ADI     LOW(YROMPAT)
        PLO     RA
        LDI     HIGH(YROMPAT)
        ADCI    0
        PHI     RA
YFR3:    LDA     RA              ; '0' one, '1' five, '2' ten
        LBZ      YFR4
        SMI     '0'
        STR     R2
        GLO     R9
        ADD
        PLO     R7
        GHI     R9
        ADCI    0
        PHI     R7
        LDN     R7
        STR     RF
        SEP     R4
        DW      YFCASE
        LBR      YFR3
YFR4:    DEC     R9              ; the next digit's letters: two before (c x i: ten x l c, one i v x)
        DEC     R9
        SEP     R5
; FCASE: the letter at RF upper case if PUP says so; RF on
YFCASE:  LOAD    RD, PUP
        LDN     RD
        LBZ     YFC1
        LDN     RF
        ANI     0DFH
        STR     RF
YFC1:    INC     RF
        SEP     R5
YROML:   DB      'ivxlcdm'       ; ones from ROML, tens from ROML + 2, hundreds from ROML + 4: one, five, ten
YROMPAT: DB      0,0,0,0,0, '0',0,0,0,0, '00',0,0,0, '000',0,0, '01',0,0,0
        DB      '1',0,0,0,0, '10',0,0,0, '100',0,0, '1000',0, '02',0,0,0

