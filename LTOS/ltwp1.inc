; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; ltwp1.inc - LTWRITER's helpers for find and replace (ltwrepl.inc) and the undo log, in LTWRITER.PRG's part 1
;   (its spare room before ATTACH's note at $3300).
; ABSPOS: R7 = the cursor's place in the file (WOFF + CUROFF). RB used.
ABSPOS: SEP     R4
        DW      GWB
        DB      V_WOFF
        SEP     R4
        DW      CUROFF
        GLO     RB
        STR     R2
        GLO     R7
        ADD
        PLO     R7
        GHI     RB
        STR     R2
        GHI     R7
        ADC
        PHI     R7
        SEP     R5
; ATMAT: FINDB right after the cursor (any case)? DF = 0. (R7 R9 RB used)
ATMAT:  SEP     R4
        DW      GW
        DB      V_GH
        LOAD    R9, FINDB
AM1:    LDN     R9
        LBZ     AMY
        GHI     R7
        XRI     HIGH(TEND)
        LBZ     AMN
        LDA     R7
        PLO     RB
        SMI     'a'
        BNF     AM2
        SMI     26
        BDF     AM2
        GLO     RB
        SMI     20H
        PLO     RB
AM2:    LDA     R9
        STR     R2
        GLO     RB
        XOR
        LBNZ    AMN
        LBR     AM1
AMY:    ADI     0
        SEP     R5
AMN:    SMI     0
        SEP     R5
; FLEN0: D = FINDB's length. SLEN: D = the length of the text at R8 (0-ended). (R8 used)
FLEN0:  LOAD    R8, FINDB
SLEN:   LDI     0
        PLO     RB
SL1:    LDA     R8
        BZ      SL2
        INC     RB
        BR      SL1
SL2:    GLO     RB
        SEP     R5

; (from ltwundo.inc: its helpers)
; GVA: R7 = the word at the address after the call. PVA: it := R7. (RD used)
GVA:    LDA     R6
        PHI     RD
        LDA     R6
        PLO     RD
        LDA     RD
        PHI     R7
        LDN     RD
        PLO     R7
        SEP     R5
PVA:    LDA     R6
        PHI     RD
        LDA     R6
        PLO     RD
        GHI     R7
        STR     RD
        INC     RD
        GLO     R7
        STR     RD
        SEP     R5
; UCHK: the log for another part? DF = 1
UCHK:   SEP     R4
        DW      GW
        DB      V_WOFF
        GHI     R7
        PHI     RB
        GLO     R7
        PLO     RB
        SEP     R4
        DW      GVA
        DW      LWOFF
        GLO     R7
        STR     R2
        GLO     RB
        XOR
        LBNZ    UC1
        GHI     R7
        STR     R2
        GHI     RB
        XOR
        LBNZ    UC1
        ADI     0
        SEP     R5
UC1:    SMI     0
        SEP     R5
