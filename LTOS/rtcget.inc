; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; rtcget.inc - RTCGET (rtc.inc's, for DATE and TIME; also LTWRITER.OV4's Alt-D): the clock -> SEC MIN HOUR DAY MON
;   YY (the includer's 6 bytes, in that order). DF = 1: no clock.
RTCGET: LDI     8BH             ; register B: $FF = no clock
        SEP     R4
        DW      KS_RTCRD
        PLO     RB              ; RB.0 = B (KS_RTCBIN reads it there)
        XRI     0FFH
        LBNZ    RG1
        LDI     1
        SHR
        SEP     R5
RG1:    LDI     4               ; up to 4 tries: a reading the seconds did not change under
        PLO     R9
RG2:    LDI     0               ; wait while it updates (register A's bit 7)
        PLO     RA
RG3:    LDI     8AH
        SEP     R4
        DW      KS_RTCRD
        ANI     80H
        LBZ     RG4
        DEC     RA
        GLO     RA
        LBNZ    RG3
RG4:    LOAD    RF, RTCTAB      ; the registers, in SEC MIN HOUR DAY MON YY's order
        LOAD    RD, SEC
        LDI     6
        PLO     RC
RG5:    LDA     RF
        SEP     R4
        DW      KS_RTCRD
        PLO     RE
        GLO     RC              ; (the hour: 12-hour's PM bit kept apart)
        XRI     4
        LBNZ    RG6
        GLO     RE
        ANI     80H
        PHI     R9              ; R9.1 = PM
        GLO     RE
        ANI     7FH
        PLO     RE
RG6:    GLO     RE
        SEP     R4
        DW      KS_RTCBIN
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        LBNZ    RG5
        LDI     80H             ; the seconds again: the same?
        SEP     R4
        DW      KS_RTCRD
        SEP     R4
        DW      KS_RTCBIN
        STR     R2
        LOAD    RD, SEC
        LDN     RD
        XOR
        LBZ     RG7
        DEC     R9
        GLO     R9
        LBNZ    RG2
RG7:    GLO     RB              ; 12-hour: 12 -> 0, then PM + 12
        ANI     02H
        LBNZ    RG8
        LOAD    RD, HOUR
        LDN     RD
        XRI     12
        LBNZ    RG7A
        STR     RD
RG7A:   GHI     R9
        LBZ     RG8
        LDN     RD
        ADI     12
        STR     RD
RG8:    GLO     RB              ; the year: binary - 28 (from 1972 to from 2000)
        ANI     04H
        LBZ     RG9
        LOAD    RD, YY
        LDN     RD
        SMI     28
        STR     RD
RG9:    LDI     0
        SHR
        SEP     R5
RTCTAB: DB      80H, 82H, 84H, 87H, 88H, 89H
