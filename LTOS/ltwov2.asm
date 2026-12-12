; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; ltwov2.asm - LTWRITER.OV2: Alt-N, the part's outline numbered again (ltwovl.inc runs it at OVBASE: the text at
;   [GH, TEND), the gap [TS, GH)). Each labelled line at level L: one more than the last at L since a shallower
;   labelled line, in its own style. A blank line starts a new list, and a list's first label (after a blank
;   line, or the part's first) keeps its own number, so a list goes on from whatever number the user typed. Pass 1: which labels change, and the most the text grows on the way (the gap
;   must hold it); pass 2: the text copied down into the gap from TS with the new labels, then up to end at TEND.
;   The undo log is emptied (this can't be undone). D = 0.
        CPU     1802
        INCL    "ltos.inc"
        INCL    "kapi.inc"
        INCL    "out/ksyms.inc"
        INCL    "out/ltwsyms.inc"

        ORG     OVBASE
        DW      PEND
OVGO:   SEP     R4              ; OTXB = GH: the text's start
        DW      GW
        DB      V_GH
        SEP     R4
        DW      PVA
        DW      OTXB
        LOAD    RD, ZPASS
        LDI     0
        STR     RD
ZN0:    SEP     R4              ; the counts 0, a list starts
        DW      ZCLR
        LOAD    R7, 0           ; the growth, its most, the labels changed
        SEP     R4
        DW      PVA
        DW      ZGROW
        SEP     R4
        DW      PVA
        DW      ZGMAX
        SEP     R4
        DW      PVA
        DW      ZNCHG
        LOAD    R7, TS          ; where pass 2 writes
        SEP     R4
        DW      PVA
        DW      ZWP
        SEP     R4              ; R8: the line read
        DW      GVA
        DW      OTXB
        GHI     R7
        PHI     R8
        GLO     R7
        PLO     R8
ZN1:    GHI     R8              ; the end?
        XRI     HIGH(TEND)
        LBZ     ZN9
        GHI     R8
        STXD
        GLO     R8
        STXD
        SEP     R4
        DW      OPARSE
        IRX
        LDXA
        PLO     R8
        LDX
        PHI     R8
        LOAD    RD, PKIND
        LDN     RD
        SMI     K_DEC
        LBNF    ZNB             ; not labelled: as it is
        LOAD    RD, ZFRESH      ; a list's first label (after a blank line, or the first): it keeps its own
        LDN     RD              ;  number - ZCNT[L] = its number - 1 (the shallower ones are 0)
        BZ      ZNF9
        LDI     0
        STR     RD
        SEP     R4
        DW      ZOWN
        BZ      ZNF9            ; (none by 255: counted)
        SMI     1
        PHI     RC
        LOAD    RD, PLEV
        LDN     RD
        SMI     8
        BDF     ZNF9            ; (deeper than 7: counted)
        ADI     8
        ADI     LOW(ZCNT)
        PLO     RD
        LDI     HIGH(ZCNT)
        ADCI    0
        PHI     RD
        GHI     RC
        STR     RD
ZNF9:   LOAD    RD, PLEV        ; ZCNT[L] + 1; the deeper ones 0
        LDN     RD
        SMI     8
        BNF     ZN2
        LDI     7
        BR      ZN2A
ZN2:    ADI     8
ZN2A:   PLO     RC
        ADI     LOW(ZCNT)
        PLO     RD
        LDI     HIGH(ZCNT)
        ADCI    0
        PHI     RD
        LDN     RD
        ADI     1
        STR     RD
        PHI     RC
        INC     RD
ZN3:    GLO     RC
        XRI     7
        BZ      ZN4
        LDI     0
        STR     RD
        INC     RD
        INC     RC
        BR      ZN3
ZN4:    LOAD    RD, PVAL        ; the new label -> ZLBUF (its term after it, then a 0)
        GHI     RC
        STR     RD
        LOAD    RF, ZLBUF
        SEP     R4
        DW      YFMT
        LDI     0
        STR     RF
        DEC     RF              ; RB.0: its length (without the term)
        GLO     RF
        SMI     LOW(ZLBUF)
        PLO     RB
        LOAD    RD, PTLEN       ; the same as the old one? (its length, then its bytes)
        LDN     RD
        STR     R2
        GLO     RB
        XOR
        BNZ     ZN4C
        SEP     R4
        DW      GVA
        DW      OTOK
        LOAD    R9, ZLBUF
        GLO     RB
        PHI     RB
ZN4A:   LDA     R9
        STR     R2
        LDA     R7
        XOR
        BNZ     ZN4C
        GHI     RB
        SMI     1
        PHI     RB
        BNZ     ZN4A
        LBR     ZN6
ZN4C:   SEP     R4              ; changed: one more
        DW      GVA
        DW      ZNCHG
        INC     R7
        SEP     R4
        DW      PVA
        DW      ZNCHG
        LOAD    RD, PTLEN       ; RB.0 = new - old
        LDN     RD
        STR     R2
        GLO     RB
        SM
        PLO     RB
        LOAD    RD, ZPASS
        LDN     RD
        BNZ     ZN5
        SEP     R4              ; pass 1: ZGROW += it; ZGMAX = the most
        DW      GVA
        DW      ZGROW
        GLO     RB
        STR     R2
        GLO     R7
        ADD
        PLO     R7
        GLO     RB
        ANI     80H
        BZ      ZN4D
        LDI     0FFH
ZN4D:   STR     R2
        GHI     R7
        ADC
        PHI     R7
        SEP     R4
        DW      PVA
        DW      ZGROW
        GHI     R7              ; (below 0: no new most)
        ANI     80H
        BNZ     ZN6
        GHI     R7
        PHI     RB
        GLO     R7
        PLO     RB
        SEP     R4
        DW      GVA
        DW      ZGMAX
        GLO     R7
        STR     R2
        GLO     RB
        SM
        GHI     R7
        STR     R2
        GHI     RB
        SMB
        BNF     ZN6
        GHI     RB
        PHI     R7
        GLO     RB
        PLO     R7
        SEP     R4
        DW      PVA
        DW      ZGMAX
        BR      ZN6
ZN5:    SEP     R4              ; pass 2: up to the label as it was, the new label, then past the old one
        DW      GVA
        DW      OTOK
        GHI     R7
        PHI     RC
        GLO     R7
        PLO     RC
        SEP     R4
        DW      ZCOPY
        LOAD    R9, ZLBUF
        SEP     R4
        DW      GVA
        DW      ZWP
ZN5A:   LDA     R9
        BZ      ZN5B
        STR     R7
        INC     R7
        BR      ZN5A
ZN5B:   SEP     R4
        DW      PVA
        DW      ZWP
        LOAD    RD, PTLEN       ; R8 past the old label and its term
        LDN     RD
        ADI     1
        STR     R2
        GLO     R8
        ADD
        PLO     R8
        GHI     R8
        ADCI    0
        PHI     R8
ZNB:    SEP     R4              ; a blank line (spaces only): the counts 0, a new list starts
        DW      GVA
        DW      OTOK
        LDN     R7
        XRI     0AH
        BNZ     ZN6
        SEP     R4
        DW      ZCLR
ZN6:    SEP     R4              ; the rest of the line (pass 2: copied); R8 the next
        DW      ONEXTL
        LOAD    RD, ZPASS
        LDN     RD
        BZ      ZN7
        SEP     R4
        DW      ZCOPY
ZN7:    GHI     RC
        PHI     R8
        GLO     RC
        PLO     R8
        LBR     ZN1
ZN9:    LOAD    RD, ZPASS
        LDN     RD
        BNZ     ZN10
        SEP     R4              ; pass 1 done: nothing to change? room for the most it grows?
        DW      GVA
        DW      ZNCHG
        GLO     R7
        LBZ     ZNONE
        SEP     R4              ; the gap (OTXB - TS) - ZGMAX: no borrow, room
        DW      GVA
        DW      OTXB
        GLO     R7
        SMI     LOW(TS)
        PLO     RB
        GHI     R7
        SMBI    HIGH(TS)
        PHI     RB
        SEP     R4
        DW      GVA
        DW      ZGMAX
        GLO     R7
        STR     R2
        GLO     RB
        SM
        GHI     R7
        STR     R2
        GHI     RB
        SMB
        LBNF    ZFULL
        LOAD    RD, ZPASS
        LDI     1
        STR     RD
        LBR     ZN0
ZN10:   SEP     R4              ; the new text [TS, ZWP) up to end at TEND: GH = TEND - its length
        DW      GVA
        DW      ZWP
        GHI     R7
        PHI     R8
        GLO     R7
        PLO     R8
        LOAD    R9, TEND
ZN11:   GLO     R8
        XRI     LOW(TS)
        BNZ     ZN12
        GHI     R8
        XRI     HIGH(TS)
        LBZ     ZN13
ZN12:   DEC     R8
        DEC     R9
        LDN     R8
        STR     R9
        LBR     ZN11
ZN13:   GHI     R9
        PHI     R7
        GLO     R9
        PLO     R7
        SEP     R4
        DW      PW
        DB      V_GH
        SEP     R4              ; (the undo log can't undo this)
        DW      LOGCLR
        SEP     R4
        DW      MARK
        SEP     R4
        DW      MSGB
        SEP     R4
        DW      TPIN
        DB      'Renumbered ',0
        SEP     R4
        DW      GVA
        DW      ZNCHG
        SEP     R4
        DW      PDEC
        SEP     R4
        DW      MSGE
        LDI     0
        SEP     R5
ZNONE:  SEP     R4
        DW      MSGI
        DB      'The numbers are right',0
        LDI     0
        SEP     R5
ZFULL:  SEP     R4
        DW      MSGI
        DB      'Too full to renumber this part',0
        LDI     0
        SEP     R5

; ZCOPY: pass 2: R8 up to RC copied to ZWP (ZWP and R8 on)
ZCOPY:  SEP     R4
        DW      GVA
        DW      ZWP
ZC1:    GLO     R8
        STR     R2
        GLO     RC
        XOR
        BNZ     ZC2
        GHI     R8
        STR     R2
        GHI     RC
        XOR
        BZ      ZC3
ZC2:    LDA     R8
        STR     R7
        INC     R7
        BR      ZC1
ZC3:    SEP     R4
        DW      PVA
        DW      ZWP
        SEP     R5

; ZCLR: the counts (ZCNT) 0; ZFRESH 1 (the next label keeps its own number)
ZCLR:   LOAD    RD, ZCNT
        LDI     8
        PLO     RC
ZCL1:   LDI     0
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        BNZ     ZCL1
        LOAD    RD, ZFRESH
        LDI     1
        STR     RD
        SEP     R5
; ZOWN: D = the parsed line's own number: 1, 2, 3 ... made into its label (its style, at ZLBUF) until one is the
;   label on the line, its term too (0: none by 255)
ZOWN:   LOAD    RD, ZOV
        LDI     0
        STR     RD
ZO1:    LOAD    RF, ZLBUF
        LOAD    RD, ZOV
        LDN     RD
        ADI     1
        STR     RD
        BZ      ZO9
        SEP     R4
        DW      YFMTD
        LDI     0
        STR     RF
        SEP     R4
        DW      GVA
        DW      OTOK
        LOAD    RF, ZLBUF
ZO2:    LDA     RF
        BZ      ZO9
        STR     R2
        LDA     R7
        XOR
        BNZ     ZO1
        BR      ZO2
ZO9:    LOAD    RD, ZOV
        LDN     RD
        SEP     R5

        INCL    "ltwfmt.inc"

ZPASS:  DS      1
ZCNT:   DS      8
ZGROW:  DS      2
ZGMAX:  DS      2
ZNCHG:  DS      2
ZWP:    DS      2
ZLBUF:  DS      12
ZFRESH: DS      1
ZOV:    DS      1
PVAL:   DS      1
OVEND:
        END
