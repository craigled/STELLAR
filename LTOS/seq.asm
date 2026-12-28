; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; seq.asm - SEQ.PRG: SEQ [-w] [first [step]] last - the numbers from first (1) to last, step (1) apart, one a line: for
;   N in $(SEQ 1 10). Whole numbers -32768 to 32767, as in $((...)); a step below 0 counts down.
;     -w  all as wide as the widest, with 0s in front (CH01 .. CH12)
;   A first past the last: nothing printed, as Unix seq. The kernel's fixed calls only (kapi.inc).
        CPU     1802
        INCL    "ltos.inc"
        INCL    "kapi.inc"

        ORG     PRGORG - 6
        DW      START, PEND - START, START
        ORG     PRGORG
START:  SEP     R4              ; the output held back until there is some (hold.inc)
        DW      HOLDO
        LOAD    RD, WID
        LDI     0
        STR     RD
        SEP     R4
        DW      K_SKIPSP
        LDN     RF
        XRI     '-'             ; -w (and not -5)
        LBNZ    ST2
        INC     RF
        LDN     RF
        ANI     0DFH
        XRI     'W'
        LBNZ    ST1
        INC     RF
        LDN     RF
        XRI     ' '
        LBNZ    USE
        LOAD    RD, WID
        LDI     1
        STR     RD
        LBR     ST2
ST1:    DEC     RF
; ---- up to three numbers -> NS (2 bytes each), how many in RB.1
ST2:    LOAD    RA, NS
        LDI     0
        PHI     RB
AR1:    SEP     R4
        DW      K_SKIPSP
        LDN     RF
        LBZ     AR9
        GHI     RB
        XRI     3
        LBZ     USE
        SEP     R4
        DW      SNUM
        LBDF    USE
        GHI     RD
        STR     RA
        INC     RA
        GLO     RD
        STR     RA
        INC     RA
        GHI     RB
        ADI     1
        PHI     RB
        LBR     AR1
AR9:    GHI     RB
        LBZ     USE
        DEC     RA              ; the last number -> LAST
        LDN     RA
        PLO     RC
        DEC     RA
        LDN     RA
        PHI     RC
        LOAD    RD, LAST
        GHI     RC
        STR     RD
        INC     RD
        GLO     RC
        STR     RD
        LOAD    R8, 1           ; R8 = the step
        LOAD    RD, NS          ; R7 = the first
        GHI     RB
        SMI     2
        LBDF    AR10
        LOAD    R7, 1
        LBR     GO
AR10:   PLO     RC              ; (0: two numbers, 1: three)
        LDA     RD
        PHI     R7
        LDA     RD
        PLO     R7
        GLO     RC
        LBZ     GO
        LDA     RD
        PHI     R8
        LDN     RD
        PLO     R8
        LBNZ    GO
        GHI     R8
        LBNZ    GO
        SEP     R4
        DW      K_PIN
        DB      'The step cannot be 0.',0DH,0AH,0
        LBR     FAIL
GO:     SEP     R4              ; the output from here on: where the line said (hold.inc)
        DW      GOUTO
        LOAD    RD, WID         ; -w: the widest, first or last
        LDN     RD
        LBZ     LOOP
        GHI     R7
        PHI     RD
        GLO     R7
        PLO     RD
        SEP     R4
        DW      TXT
        GLO     RB
        PHI     RA              ; RA.1 = first's width
        LOAD    RF, LAST
        LDA     RF
        PHI     RD
        LDN     RF
        PLO     RD
        SEP     R4
        DW      TXT
        GHI     RA
        STR     R2
        GLO     RB
        SM
        LBDF    GO1
        GHI     RA
        PLO     RB
GO1:    LOAD    RD, WID
        GLO     RB
        STR     RD
; ---- R7 the number: past the last? (signed: the top bits turned round)
LOOP:   LOAD    RD, LAST+1
        GHI     R8
        ANI     80H
        LBNZ    LP2
        GLO     R7              ; up: LAST - R7 below 0 ends it
        STR     R2
        LDN     RD
        SM
        DEC     RD
        GHI     R7
        XRI     80H
        STR     R2
        LDN     RD
        XRI     80H
        SMB
        LBNF    DONE
        LBR     LP3
LP2:    SEX     RD              ; down: R7 - LAST below 0 ends it
        GLO     R7
        SM
        SEX     R2
        DEC     RD
        LDN     RD
        XRI     80H
        STR     R2
        GHI     R7
        XRI     80H
        SMB
        LBNF    DONE
LP3:    GHI     R7
        PHI     RD
        GLO     R7
        PLO     RD
        SEP     R4
        DW      TXT
        LOAD    RD, WID         ; -w: 0s after the minus
        LDN     RD
        LBZ     LP6
        STR     R2
        GLO     RB
        SD                      ; the width - the length
        PLO     RC
        LDN     RF
        XRI     '-'
        LBNZ    LP5
        LDA     RF
        SEP     R4
        DW      K_OUT
LP5:    GLO     RC
        LBZ     LP6
        LDI     '0'
        SEP     R4
        DW      K_OUT
        DEC     RC
        LBR     LP5
LP6:    SEP     R4
        DW      F_MSG
        SEP     R4
        DW      K_PCRLF
        GLO     R8              ; on: past 32767 or -32768 ends it too
        STR     R2
        GLO     R7
        ADD
        PLO     R7
        GHI     R7
        PHI     RC              ; (its sign before)
        GHI     R8
        STR     R2
        GHI     R7
        ADC
        PHI     R7
        GHI     R8              ; the step's sign not as the number's was: no overflow
        STR     R2
        GHI     RC
        XOR
        ANI     80H
        LBNZ    LOOP
        GHI     R7
        STR     R2
        GHI     RC
        XOR
        ANI     80H
        LBZ     LOOP
DONE:   SEP     R5

; TXT: RD, signed, as text at RF (in BUF), RB.0 its length. Uses R9 RC RE.0.
TXT:    LOAD    RF, BUF+7
        LDI     0
        STR     RF
        PLO     RB
        GHI     RD
        PHI     RC              ; RC.1 bit 7: below 0
        ANI     80H
        LBZ     TX1
        GLO     RD
        XRI     0FFH
        ADI     1
        PLO     RD
        GHI     RD
        XRI     0FFH
        ADCI    0
        PHI     RD
TX1:    LDI     16              ; RD / 10: the digit -> R9.0
        PHI     R9
        LDI     0
        PLO     R9
TX2:    GLO     RD
        SHL
        PLO     RD
        GHI     RD
        SHLC
        PHI     RD
        GLO     R9
        SHLC
        PLO     R9
        SMI     10
        LBNF    TX3
        PLO     R9
        INC     RD
TX3:    GHI     R9
        SMI     1
        PHI     R9
        LBNZ    TX2
        GLO     R9
        ADI     '0'
        DEC     RF
        STR     RF
        INC     RB
        GLO     RD
        LBNZ    TX1
        GHI     RD
        LBNZ    TX1
        GHI     RC
        ANI     80H
        LBZ     TX9
        LDI     '-'
        DEC     RF
        STR     RF
        INC     RB
TX9:    SEP     R5

; SNUM: RF -> [-]digits, then a space or the end -> RD. DF = 1: not one, or not in -32768 .. 32767. Uses RC R9.0.
SNUM:   LDN     RF
        XRI     '-'
        PLO     R9              ; R9.0 = 0: below 0
        LBNZ    SN1
        INC     RF
SN1:    LDN     RF
        SMI     '0'
        LBNF    SN9
        SMI     10
        LBDF    SN9
        LOAD    RD, 0
SN2:    LDN     RF
        LBZ     SN5
        XRI     ' '
        LBZ     SN5
        LDN     RF
        SMI     '0'
        LBNF    SN9
        SMI     10
        LBDF    SN9
        GHI     RD              ; (over 3327 x 10: too big in any case; 32768 is 3276 x 10 + 8)
        SMI     0DH
        LBDF    SN9
        GLO     RD              ; RD x 10 + the digit
        SHL
        PLO     RC
        GHI     RD
        SHLC
        PHI     RC              ; RC = 2 RD
        GLO     RC
        SHL
        PLO     RD
        GHI     RC
        SHLC
        PHI     RD
        GLO     RD
        SHL
        PLO     RD
        GHI     RD
        SHLC
        PHI     RD              ; RD = 8 RD
        GLO     RC
        STR     R2
        GLO     RD
        ADD
        PLO     RD
        GHI     RC
        STR     R2
        GHI     RD
        ADC
        PHI     RD
        LDA     RF
        SMI     '0'
        STR     R2
        GLO     RD
        ADD
        PLO     RD
        GHI     RD
        ADCI    0
        PHI     RD
        ANI     80H             ; 32768: only with a minus, and nothing after it (the test above stops 327680)
        LBZ     SN2
        GLO     RD
        LBNZ    SN9
        GHI     RD
        XRI     80H
        LBNZ    SN9
        GLO     R9
        LBNZ    SN9
        LBR     SN2
SN5:    GLO     R9
        LBNZ    SN8
        GLO     RD
        XRI     0FFH
        ADI     1
        PLO     RD
        GHI     RD
        XRI     0FFH
        ADCI    0
        PHI     RD
SN8:    ADI     0
        SEP     R5
SN9:    SMI     0
        SEP     R5

USE:    SEP     R4
        DW      K_PIN
        DB      'Usage: SEQ [-w] [first [step]] last   (whole numbers, -32768 to 32767)',0DH,0AH,0
FAIL:   LOAD    RD, K_STAT
        LDI     1
        STR     RD
        SEP     R5
        INCL    "hold.inc"
PEND:
WID:    DS      1
NS:     DS      6
LAST:   DS      2
BUF:    DS      8
        END
