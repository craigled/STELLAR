; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; ltwov1.asm - LTWRITER.OV1: Enter, Tab and Shift-Tab on an outline line (ltwovl.inc runs it at OVBASE; the
;   text at [GH, TEND), the cursor's place in OVCUR). D = 0 Enter, 1 Tab, 2 Shift-Tab. It answers with an edit
;   (EDP EDK INB EDC; D = 1) or D = 2: the key as always. Enter: the new label's number is the line's
;   own + 1. Tab, Shift-Tab: counted, one more than the labelled lines at the new level before it, back to one
;   at a shallower level. Its style: the line's own (Enter), or the last
;   at that level's, or the level's own (STYLE: I. A. 1. a. i.). Enter on an item's other line (OFHEAD): as on
;   the item. After each edit, OV7 (OVMORE 74H) moves the item's other lines to its text's new column.
        CPU     1802
        INCL    "ltos.inc"
        INCL    "kapi.inc"
        INCL    "out/ksyms.inc"
        INCL    "out/ltwsyms.inc"

        ORG     OVBASE
        DW      PEND
OVGO:   PHI     RA
        SEP     R4              ; OTXB = GH: the text's start
        DW      GW
        DB      V_GH
        SEP     R4
        DW      PVA
        DW      OTXB
        SEP     R4              ; YCURP: the cursor in memory; OLSP: its line's start
        DW      GVA
        DW      OVCUR
        SEP     R4
        DW      OADDT
        SEP     R4
        DW      PVA
        DW      YCURP
        GHI     R7
        PHI     R8
        GLO     R7
        PLO     R8
        SEP     R4
        DW      OLSTRT
        GHI     R8
        PHI     R7
        GLO     R8
        PLO     R7
        SEP     R4
        DW      PVA
        DW      OLSP
        GHI     RA
        STXD
        SEP     R4              ; the line
        DW      OPARSL
        IRX
        LBZ     YCONT           ; (not an outline line: the key as always - but Enter on an item's other line)
        LDX
        BZ      YENT
        SMI     1
        BZ      YTAB
; Shift-Tab: a level up
        LOAD    RD, PLEV
        LDN     RD
        LBZ     YRET0
        SMI     1
        LBR     YRELEV
; Tab: a level down (the cursor in the indent or the label; past it: Tab as always)
YTAB:   SEP     R4
        DW      YCAFT
        LBDF    YRET2
        LOAD    RD, PLEV
        LDN     RD
        ADI     1
        SMI     8
        LBDF    YRET0           ; (8 levels at most)
        ADI     8
        LBR     YRELEV

; ---- Enter
YENT:   SEP     R4              ; the cursor before the label's end: Enter as always
        DW      YCBEF
        LBDF    YRET2
        SEP     R4              ; an empty item: up a level (at the top: the label goes)
        DW      GVA
        DW      PLEND
        GHI     R7
        PHI     RB
        GLO     R7
        PLO     RB
        SEP     R4
        DW      GVA
        DW      PEOL
        GLO     R7
        STR     R2
        GLO     RB
        XOR
        BNZ     YEN1
        GHI     R7
        STR     R2
        GHI     RB
        XOR
        BNZ     YEN1
        LOAD    RD, PLEV
        LDN     RD
        BZ      YEN0
        SMI     1
        LBR     YRELEV
YEN0:   LOAD    RF, INB
        LDI     0
        STR     RF
        LBR     YREPF
YEN1:   LOAD    RD, PKIND       ; a list line: its mark
        LDN     RD
        XRI     1
        BZ      YEN3
        LDI     0               ; a label: the new one is the line's own number + 1, in its style, so a list
        PLO     R8              ;  goes on from whatever number the user typed. Its number (R8.0): 1, 2, 3 ...
YOW1:   INC     R8              ;  made into a label at INB until one is the line's own, its term too (none by
        GLO     R8              ;  255: 0)
        BZ      YOW9
        LOAD    RF, INB
        GLO     R8
        SEP     R4
        DW      YFMTD
        LDI     0
        STR     RF
        SEP     R4
        DW      GVA
        DW      OTOK
        LOAD    RF, INB
YOW2:   LDA     RF
        BZ      YOW9
        STR     R2
        LDA     R7
        XOR
        BNZ     YOW1
        BR      YOW2
YOW9:   LOAD    RD, PVAL
        GLO     R8
        ADI     1
        STR     RD
YEN3:   LOAD    RF, INB         ; "\n", the indent, the label (or the mark), a space - at the cursor
        LDI     0AH
        STR     RF
        INC     RF
        LOAD    RD, PIND
        LDN     RD
        SEP     R4
        DW      YSPC
        SEP     R4
        DW      YLAB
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
        SEP     R4
        DW      YILEN
        BR      YEDC

; YCONT: not an outline line. Enter on an item's other line (indented, after a wrap): as at the item's end - the
;   item's next label, at its level (OFHEAD: the item's line parsed). Else the key as always.
YCONT:  LDX
        LBNZ    YRET2
        SEP     R4
        DW      GVA
        DW      OLSP
        GHI     R7
        PHI     R8
        GLO     R7
        PLO     R8
        SEP     R4
        DW      OFHEAD
        LBDF    YRET2
        LBR     YEN1

; YRELEV: the line made one at level D (its indent, its label: counted; a list line keeps its mark)
YRELEV: PHI     RA
        LOAD    RD, YNLEV
        GHI     RA
        STR     RD
        SEP     R4
        DW      YSAVE
        LOAD    RD, PKIND
        LDN     RD
        XRI     1
        BZ      YRL2
        LOAD    RD, YNLEV       ; the ones at that level before it; the style: the nearest's, or the level's
        LDN     RD
        SEP     R4
        DW      YSIBS
        SEP     R4              ; (the line's own back: PIND, PLEND)
        DW      YREST
        LOAD    RD, YFKND
        LDN     RD
        BZ      YRL1
        LOAD    RD, YFKND       ; its PKIND PUP PTERM
        LOAD    RF, PKIND
        LDI     3
        SEP     R4
        DW      YCPN
        BR      YRL1B
YRL1:   LOAD    RD, YNLEV
        LDN     RD
        SEP     R4
        DW      STYLE
        LOAD    RD, PTERM
        LDI     '.'
        STR     RD
YRL1B:  LOAD    RD, YSCNT
        LDN     RD
        ADI     1
        PHI     RA
        LOAD    RD, PVAL
        GHI     RA
        STR     RD
        BR      YRL3
YRL2:   SEP     R4              ; a list line: its mark (and PLEND: the line's own again)
        DW      YREST
YRL3:   LOAD    RF, INB
        LOAD    RD, YNLEV
        LDN     RD
        SHL
        SHL
        SEP     R4
        DW      YSPC
        SEP     R4
        DW      YLAB
        LDI     0
        STR     RF
; YREPF: the line's start to its text (OLSP..PLEND) becomes INB; the cursor after it
YREPF:  SEP     R4              ; EDK = PLEND - OLSP
        DW      GVA
        DW      OLSP
        GHI     R7
        PHI     RB
        GLO     R7
        PLO     RB
        SEP     R4
        DW      GVA
        DW      PLEND
        GLO     RB
        STR     R2
        GLO     R7
        SM
        PHI     RA
        LOAD    RD, EDK
        GHI     RA
        STR     RD
        SEP     R4              ; EDP: the line's place
        DW      GVA
        DW      OLSP
        SEP     R4
        DW      OSUBT
        SEP     R4
        DW      PVA
        DW      EDP
        SEP     R4
        DW      YILEN
; YEDC: EDC = R7 + D (INB's length); D = 1
YEDC:   STR     R2
        GLO     R7
        ADD
        PLO     R7
        GHI     R7
        ADCI    0
        PHI     R7
        SEP     R4
        DW      PVA
        DW      EDC
        LOAD    RD, OVMORE      ; then LTWRITER.OV7: the item's other lines to its text's column
        LDI     74H
        STR     RD
        LDI     1
        SEP     R5
YRET0:  LDI     0
        SEP     R5
YRET2:  LDI     2
        SEP     R5

; YLAB: the label (PKIND PUP PTERM PVAL) or the mark (PKIND 1: PBUL), then a space -> at RF
YLAB:   LOAD    RD, PKIND
        LDN     RD
        XRI     1
        LBNZ    YLB1
        LOAD    RD, PBUL
        LDN     RD
        STR     RF
        INC     RF
        BR      YLB2
YLB1:   SEP     R4
        DW      YFMT
YLB2:   LDI     ' '
        STR     RF
        INC     RF
        SEP     R5

; YSIBS: D = a level; back from the line at OLSP: YSCNT the labelled lines at that level (past deeper ones and
;   lines with no label), to one at a shallower level; YFKND YFUP YFTRM the nearest's (YFKND 0: none)
YSIBS:  PHI     RA
        LOAD    RD, YNLEV
        GHI     RA
        STR     RD
        LOAD    RD, YSCNT
        LDI     0
        STR     RD
        INC     RD              ; (YFKND: after YSCNT)
        STR     RD
        SEP     R4
        DW      GVA
        DW      OLSP
        GHI     R7
        PHI     R8
        GLO     R7
        PLO     R8
YSB1:   SEP     R4              ; the line before (none: done)
        DW      ATTOP
        BDF     YSB9
        DEC     R8
        SEP     R4
        DW      OLSTRT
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
        BNF     YSB1            ; not labelled: on back
        LOAD    RD, YNLEV
        LDN     RD
        STR     R2
        LOAD    RD, PLEV
        LDN     RD
        SM
        BZ      YSB2            ; that level: one more
        BDF     YSB1            ; deeper: on back
YSB9:   SEP     R5              ; shallower: done
YSB2:   LOAD    RD, YSCNT
        LDN     RD
        ADI     1
        STR     RD
        LOAD    RD, YFKND       ; the nearest: its style
        LDN     RD
        BNZ     YSB1
        LOAD    RD, PKIND
        LOAD    RF, YFKND
        LDI     3
        SEP     R4
        DW      YCPN
        BR      YSB1

; YSAVE / YREST: the line's PIND PLEV PKIND PUP PTERM PBUL PLEND kept (YSIBS parses others) / put back
YSAVE:  LOAD    RD, PIND
        LOAD    RF, YCKND
        BR      YCP8
YREST:  LOAD    RD, YCKND
        LOAD    RF, PIND
YCP8:   LDI     8
; YCPN: D bytes RD -> RF
YCPN:   PLO     RC
YC1:    LDA     RD
        STR     RF
        INC     RF
        DEC     RC
        GLO     RC
        BNZ     YC1
        SEP     R5

; ---- small helpers
; YCBEF: the cursor before PLEND? DF = 1. YCAFT: after it? DF = 1.
YCBEF:  SEP     R4
        DW      GVA
        DW      PLEND
        GHI     R7
        PHI     RB
        GLO     R7
        PLO     RB
        SEP     R4
        DW      GVA
        DW      YCURP
        BR      YCB1
YCAFT:  SEP     R4
        DW      GVA
        DW      YCURP
        GHI     R7
        PHI     RB
        GLO     R7
        PLO     RB
        SEP     R4
        DW      GVA
        DW      PLEND
YCB1:   GLO     RB              ; R7 - RB: a borrow, DF = 1
        STR     R2
        GLO     R7
        SM
        GHI     RB
        STR     R2
        GHI     R7
        SMB
        LBNF    AT1
        LBR     AT0
; YSPC: D spaces at RF (RF on)
YSPC:   PLO     RC
YSP1:   GLO     RC
        LBZ     YSP9
        LDI     ' '
        STR     RF
        INC     RF
        DEC     RC
        LBR     YSP1
YSP9:   SEP     R5
; YILEN: D = INB's length
YILEN:  LOAD    R8, INB
        LDI     0
        PLO     RB
YIL1:   LDA     R8
        BZ      YIL9
        INC     RB
        BR      YIL1
YIL9:   GLO     RB
        SEP     R5

        INCL    "ltwfmt.inc"

YCURP:  DS      2
YNLEV:  DS      1
YSCNT:  DS      1
YFKND:  DS      1
YFUP:   DS      1
YFTRM:  DS      1
YCKND:  DS      8               ; PIND PLEV PKIND PUP PTERM PBUL PLEND kept
PVAL:   DS      1
OVEND:
        END
