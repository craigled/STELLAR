; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; ltwov4.asm - LTWRITER.OV4 (ltwovl.inc runs it at OVBASE): D = 40H Alt-J (the paragraph filled again: it was
;   in ltwc.inc), 41H Alt-D (today's date typed at the cursor: 11 December 2026).
        CPU     1802
        INCL    "ltos.inc"
        INCL    "kapi.inc"
        INCL    "out/ksyms.inc"
        INCL    "out/ltwsyms.inc"

        ORG     OVBASE
        DW      PEND
OVGO:   ANI     0FH
        LBZ     JREFL
        SMI     1
        LBNZ    VERS
; Alt-D: the date (DD Month YYYY) at the cursor
        SEP     R4
        DW      RTCGET
        LBNF    DT1
        SEP     R4
        DW      MSGI
        DB      'There is no clock',0
        LDI     0
        SEP     R5
DT1:    LOAD    RF, INB
        LOAD    RD, DAY
        LDN     RD
        SEP     R4
        DW      DT2D            ; the day (no 0 before)
        LDI     ' '
        STR     RF
        INC     RF
        LOAD    RD, MON         ; the month's name
        LDN     RD
        PLO     RC
        LOAD    RD, DTMON
DT2:    DEC     RC
        GLO     RC
        BZ      DT4
DT3:    LDA     RD
        BNZ     DT3
        BR      DT2
DT4:    LDA     RD
        BZ      DT5
        STR     RF
        INC     RF
        BR      DT4
DT5:    LDI     ' '
        STR     RF
        INC     RF
        LDI     '2'
        STR     RF
        INC     RF
        LDI     '0'
        STR     RF
        INC     RF
        LOAD    RD, YY
        LDN     RD
        SEP     R4
        DW      DT2D0
        LDI     0
        STR     RF
        SEP     R4              ; EDP: the cursor; nothing out; EDC after it
        DW      GVA
        DW      OVCUR
        SEP     R4
        DW      PVA
        DW      EDP
        LOAD    RD, EDK
        LDI     0
        STR     RD
        GLO     RF
        SMI     LOW(INB)
        STR     R2
        GLO     R7
        ADD
        PLO     R7
        GHI     R7
        ADCI    0
        PHI     R7
        SEP     R4
        DW      PVA
        DW      EDC
        LDI     1
        SEP     R5
; DT2D: D (0-99) in decimal at RF, no 0 before; DT2D0: always two digits
DT2D:   PLO     RB
        SMI     10
        BDF     DT2E
        GLO     RB
        BR      DT2F
DT2D0:  PLO     RB
DT2E:   LDI     '0' - 1
        PHI     RB
DT2G:   GHI     RB
        ADI     1
        PHI     RB
        GLO     RB
        SMI     10
        PLO     RB
        BDF     DT2G
        ADI     10
        PLO     RB
        GHI     RB
        STR     RF
        INC     RF
        GLO     RB
DT2F:   ADI     '0'
        STR     RF
        INC     RF
        SEP     R5
DTMON:  DB      'January',0,'February',0,'March',0,'April',0,'May',0,'June',0,'July',0,'August',0
        DB      'September',0,'October',0,'November',0,'December',0

; ---- HREFL: Alt-J - the paragraph the cursor is in filled again: its lines joined (a line end becomes a space) and
;   broken at the last space before WIDTH. A paragraph ends at a blank line, the part's end, or a line that starts
;   an item (ITEMQ: a space, - * . or a number / letter / Roman number with . or ) - outlines and lists stay as they
;   are). The cursor ends at the start of the line after it (Alt-J again: the next paragraph).
; VERS (D 42H): Alt-V - the verse asked for; KS_LINE = LTWRITER -v n path ref (n: the cursor's line); VGO = 1
VERS:   LOAD    R8, VQ
        SEP     R4
        DW      PROMPT
        LBDF    VX
        LOAD    RD, INB
        LDN     RD
        LBZ     VX
        SEP     R4              ; the cursor where it was: its line + 1 = the part's lines before + CLN + 1
        DW      GVA
        DW      OVCUR
        SEP     R4
        DW      MOVETO
        SEP     R4
        DW      GWB
        DB      V_LOFF
        SEP     R4
        DW      GW
        DB      V_CLN
        INC     R7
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
        LOAD    RF, INB             ; the reference kept at KS_LINE + 80H (WHOLE's WHERE writes over INB)
        LOAD    RD, KS_LINE + 80H
VS0:    LDA     RF
        STR     RD
        INC     RD
        LBNZ    VS0
        LOAD    RF, VCMD
        LOAD    RD, KS_LINE
VS1:    LDA     RF
        STR     RD
        INC     RD
        LBNZ    VS1
        DEC     RD
        SEP     R4
        DW      VDEC
        LDI     ' '
        STR     RD
        INC     RD
        SEP     R4
        DW      WHOLE
        LOAD    RF, KS_LINE + 80H
        SEP     R4
        DW      VCP
        LOAD    RD, VGO
        LDI     1
        STR     RD
        LDI     2               ; 2: on to OVKEY (HVGO: written, then left)
        SEP     R5
VX:     SEP     R4
        DW      CLRMSG
        LDI     0
        SEP     R5
; VCP: ' ' then the 0-ended text at RF -> RD (RD at its 0)
VCP:    LDI     ' '
        STR     RD
        INC     RD
VC1:    LDA     RF
        STR     RD
        LBZ     VC9
        INC     RD
        LBR     VC1
VC9:    SEP     R5
; VDEC: R7 in digits (no 0s before) -> RD (RD on). RB RC RF R9 used.
VDEC:   LDI     0
        PHI     RB
        LOAD    R9, VPOW
VD1:    LDA     R9
        PHI     RC
        LDA     R9
        PLO     RC
        LBNZ    VD2
        SEP     R5
VD2:    LDI     '0'
        PLO     RB
VD3:    GLO     RC
        STR     R2
        GLO     R7
        SM
        PLO     RF
        GHI     RC
        STR     R2
        GHI     R7
        SMB
        LBNF    VD4
        PHI     R7
        GLO     RF
        PLO     R7
        INC     RB
        LBR     VD3
VD4:    GHI     RB
        LBNZ    VD5
        GLO     RB
        XRI     '0'
        LBNZ    VD5
        GLO     RC
        XRI     1
        LBNZ    VD1
VD5:    GLO     RB
        STR     RD
        INC     RD
        LDI     1
        PHI     RB
        LBR     VD1
VPOW:   DW      10000, 1000, 100, 10, 1, 0
VQ:     DB      'Verse (JOHN 3:16): ',0
VCMD:   DB      'LTWRITER -v ',0
JREFL:  SEP     R4              ; the cursor where it was
        DW      GVA
        DW      OVCUR
        SEP     R4
        DW      MOVETO
        LOAD    RD, LGRP        ; (the undo log: its first change starts a step)
        LDI     0
        STR     RD
        SEP     R4
        DW      GW8
        DB      V_GL
JP1:    GLO     R8              ; back to the line's start
        XRI     LOW(TS)
        BNZ     JP2
        GHI     R8
        XRI     HIGH(TS)
        BZ      JP5
JP2:    DEC     R8
        LDN     R8
        XRI     0AH
        LBNZ    JP1
        INC     R8
        LDN     R8              ; on a blank line: from here (only past it)
        XRI     0AH
        BZ      JP5
JP3:    GLO     R8              ; R8 a line's start: the paragraph's, or go back a line?
        XRI     LOW(TS)
        BNZ     JP3A
        GHI     R8
        XRI     HIGH(TS)
        BZ      JP5
JP3A:   SEP     R4
        DW      ITEMQ
        BDF     JP5
        DEC     R8              ; the line end before it
        GLO     R8
        XRI     LOW(TS)
        BNZ     JP3D
        GHI     R8
        XRI     HIGH(TS)
        BNZ     JP3D
        INC     R8              ; the first line is blank: here
        BR      JP5
JP3D:   DEC     R8
        LDN     R8
        XRI     0AH
        BZ      JP4             ; a blank line before it: here
JP3B:   GLO     R8              ; the line before: its start
        XRI     LOW(TS)
        BNZ     JP3C
        GHI     R8
        XRI     HIGH(TS)
        BZ      JP3
JP3C:   DEC     R8
        LDN     R8
        XRI     0AH
        BNZ     JP3B
        INC     R8
        BR      JP3
JP4:    INC     R8
        INC     R8
JP5:    GLO     R8              ; the cursor to the paragraph's start
        SMI     LOW(TS)
        PLO     R7
        GHI     R8
        SMBI    HIGH(TS)
        PHI     R7
        SEP     R4
        DW      MOVETO
        SEP     R4
        DW      GW8             ; the paragraph: from GH on
        DB      V_GH
        SEP     R4
        DW      GB
        DB      V_WID
        PLO     RB
        LDI     0
        PLO     RC              ; RC the column
        PHI     RC
        PHI     R9              ; R9 the last space (0: none)
        GHI     R8
        XRI     HIGH(TEND)
        LBZ     JF9
        LDN     R8              ; on a blank line: only past it
        XRI     0AH
        BNZ     JF1
        INC     R8
        LBR     JF9
JF1:    GHI     R8              ; (TEND's low byte is 0)
        XRI     HIGH(TEND)
        LBZ     JF9
        LDN     R8
        XRI     0AH
        LBNZ    JF3
        INC     R8              ; a line end: the paragraph goes on?
        GHI     R8
        XRI     HIGH(TEND)
        LBZ     JF9
        LDN     R8
        XRI     0AH
        LBZ     JF9
        SEP     R4
        DW      ITEMQ
        LBDF    JF9
        DEC     R8              ; it does: the line end a space
        LDI     ' '
        STR     R8
        GHI     R8
        PHI     R7
        GLO     R8
        PLO     R7
        LDI     ' '
        SEP     R4
        DW      LOGRF
JF3:    LDN     R8
        XRI     ' '
        BNZ     JF4
        GHI     R8
        PHI     R9
        GLO     R8
        PLO     R9
JF4:    INC     RC
        GHI     RC
        BNZ     JF5
        GLO     RB
        STR     R2
        GLO     RC
        SD                      ; WIDTH - the column: no borrow, within the margin
        BDF     JF6
JF5:    GHI     R9
        BZ      JF6
        LDI     0AH             ; the last space: the line's end
        STR     R9
        GHI     R9
        PHI     R7
        GLO     R9
        PLO     R7
        LDI     0AH
        SEP     R4
        DW      LOGRF
        GLO     R9              ; the column: the characters after it
        STR     R2
        GLO     R8
        SM
        PLO     RC
        GHI     R9
        STR     R2
        GHI     R8
        SMB
        PHI     RC
        LDI     0
        PHI     R9
JF6:    INC     R8
        LBR     JF1
JF9:    GHI     R8              ; R8: where the cursor goes (the paragraph's end)
        PHI     RA
        GLO     R8
        PLO     RA
        SEP     R4
        DW      MARK
        LOAD    R7, 0FFFFH      ; FIXUP: the rows' table stale (the gap kept its size)
        SEP     R4
        DW      PW
        DB      V_PGAP
        LDI     1
        SEP     R4
        DW      SETRD
        SEP     R4
        DW      GWB
        DB      V_GH
        GLO     RB              ; RC = the paragraph's bytes
        STR     R2
        GLO     RA
        SM
        PLO     RC
        GHI     RB
        STR     R2
        GHI     RA
        SMB
        PHI     RC
        SEP     R4
        DW      CUROFF          ; R7 = the cursor's place
        GLO     RC
        STR     R2
        GLO     R7
        ADD
        PLO     R7
        GHI     RC
        STR     R2
        GHI     R7
        ADC
        PHI     R7
        SEP     R4              ; (OVRUN takes the cursor there)
        DW      PVA
        DW      OVCUR
        LDI     0
        SEP     R5

        INCL    "rtcget.inc"
SEC:    DS      1               ; (RTCGET's: in this order)
MIN:    DS      1
HOUR:   DS      1
DAY:    DS      1
MON:    DS      1
YY:     DS      1
OVEND:
        END
