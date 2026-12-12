; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; ltwov5.asm - LTWRITER.OV5 (ltwovl.inc runs it at OVBASE): D = 50H ^Z undo, 51H Alt-Z redo (they were in
;   ltwundo.inc, which keeps the log: LOGADD and the rest). The cursor is put back first, as the undo log's places
;   are the part's; at the end OVCUR = where the cursor is now.
        CPU     1802
        INCL    "ltos.inc"
        INCL    "kapi.inc"
        INCL    "out/ksyms.inc"
        INCL    "out/ltwsyms.inc"

        ORG     OVBASE
        DW      PEND
OVGO:   PHI     RA
        SEP     R4              ; the cursor where it was
        DW      GVA
        DW      OVCUR
        SEP     R4
        DW      MOVETO
        GHI     RA
        ANI     0FH
        LBZ     XUNDO
        LBR     XREDO

; ---- ^Z: the last step undone. Alt-Z: the last step undone, done again.
XUNDO:  SEP     R4
        DW      UCHK
        LBDF    UNONE
        SEP     R4
        DW      GVA
        DW      LTOP
        GLO     R7
        XRI     LOW(LOGB)
        BNZ     UN1
        GHI     R7
        XRI     HIGH(LOGB)
        LBZ     UNONE
UN1:    SEP     R4              ; the record before LTOP
        DW      GVA
        DW      LTOP
        DEC     R7
        LDN     R7
        ADI     4
        STR     R2
        GLO     R7
        SM
        PLO     R7
        GHI     R7
        SMBI    0
        PHI     R7
        SEP     R4
        DW      PVA
        DW      LTOP
        GHI     R7
        PHI     RA
        GLO     R7
        PLO     RA
        SEP     R4
        DW      URD
        LOAD    RD, UT          ; its opposite: 'I' deleted, 'R' the other byte, the rest put back
        LDN     RD
        ANI     7FH
        XRI     'I'
        BZ      UN2
        XRI     'I' XOR 'R'
        BZ      UN3
        SEP     R4
        DW      INSN
        LBR     UN4
UN2:    SEP     R4
        DW      DELN
        LBR     UN4
UN3:    LOAD    RD, USRC        ; a line end was a space, a space a line end
        LDA     RD
        PHI     R9
        LDN     RD
        PLO     R9
        LDN     R9
        XRI     0AH
        LBZ     UN3S
        LDI     0AH
        LBR     UN3B
UN3S:   LDI     ' '
UN3B:   SEP     R4
        DW      SETB
UN4:    LOAD    RD, UT          ; part of the step before: that too
        LDN     RD
        ANI     80H
        LBZ     UFIN
        SEP     R4
        DW      GVA
        DW      LTOP
        GLO     R7
        XRI     LOW(LOGB)
        LBNZ    UN1
        GHI     R7
        XRI     HIGH(LOGB)
        LBNZ    UN1
        LBR     UFIN
XREDO:  SEP     R4
        DW      UCHK
        LBDF    RNONE
RE1:    SEP     R4              ; LTOP = UEND: nothing undone
        DW      GVA
        DW      UEND
        GHI     R7
        PHI     RB
        GLO     R7
        PLO     RB
        SEP     R4
        DW      GVA
        DW      LTOP
        GLO     R7
        STR     R2
        GLO     RB
        XOR
        LBNZ     RE2
        GHI     R7
        STR     R2
        GHI     RB
        XOR
        LBZ     RNONE
RE2:    GHI     R7
        PHI     RA
        GLO     R7
        PLO     RA
        SEP     R4
        DW      URD             ; RA past its bytes, at its last n: LTOP past that
        INC     RA
        GHI     RA
        PHI     R7
        GLO     RA
        PLO     R7
        SEP     R4
        DW      PVA
        DW      LTOP
        LOAD    RD, UT
        LDN     RD
        ANI     7FH
        XRI     'I'
        BZ      RE3
        XRI     'I' XOR 'R'
        LBZ      RE4
        SEP     R4
        DW      DELN
        LBR     RE5
RE3:    SEP     R4
        DW      INSN
        LBR     RE5
RE4:    LOAD    RD, USRC
        LDA     RD
        PHI     R9
        LDN     RD
        PLO     R9
        LDN     R9
        SEP     R4
        DW      SETB
RE5:    SEP     R4              ; the next record part of this step: that too
        DW      GVA
        DW      UEND
        GHI     R7
        PHI     RB
        GLO     R7
        PLO     RB
        SEP     R4
        DW      GVA
        DW      LTOP
        GLO     R7
        STR     R2
        GLO     RB
        XOR
        LBNZ    RE6
        GHI     R7
        STR     R2
        GHI     RB
        XOR
        LBZ     UFIN
RE6:    LDN     R7
        ANI     80H
        LBNZ    RE2
UFIN:   SEP     R4              ; changed: the screen drawn again (OVRUN: OVDRAW), the cursor where it is now
        DW      MARK
        SEP     R4
        DW      CUROFF
        SEP     R4
        DW      PVA
        DW      OVCUR
        LDI     0
        SEP     R5
UNONE:  SEP     R4
        DW      MSGI
        DB      'Nothing to undo',0
        LDI     0
        SEP     R5
RNONE:  SEP     R4
        DW      MSGI
        DB      'Nothing to redo',0
        LDI     0
        SEP     R5
; URD: the record at RA -> UT, UPOS, UN, USRC (its bytes); RA left at its last n
URD:    LOAD    RD, UT
        LDA     RA
        STR     RD
        LOAD    RD, UPOS
        LDA     RA
        STR     RD
        INC     RD
        LDA     RA
        STR     RD
        LOAD    RD, UN
        LDA     RA
        STR     RD
        PLO     RC
        LOAD    RD, USRC
        GHI     RA
        STR     RD
        INC     RD
        GLO     RA
        STR     RD
        GLO     RC              ; RA += n
        STR     R2
        GLO     RA
        ADD
        PLO     RA
        GHI     RA
        ADCI    0
        PHI     RA
        SEP     R5
; SETB: the byte at UPOS := D (the cursor taken there; it is after it)
SETB:   PHI     RA
        LOAD    RD, UB
        GHI     RA
        STR     RD
        SEP     R4
        DW      GVA
        DW      UPOS
        SEP     R4
        DW      MOVETO
        SEP     R4
        DW      GW
        DB      V_GH
        GHI     R7
        XRI     HIGH(TEND)
        BZ      SB9
        LOAD    RD, UB
        LDN     RD
        STR     R7
SB9:    SEP     R5
OVEND:
        END
