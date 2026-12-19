; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; ltwov5.asm - LTWRITER.OV5 (ltwovl.inc runs it at OVBASE): D = 50H ^Z undo, 51H Alt-Z redo, 52H Alt-K (they were in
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
        BZ      XUNDO
        XRI     2
        BNZ     XREDO
        LBR     XDEL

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
        BR      UN4
UN2:    SEP     R4
        DW      DELN
        BR      UN4
UN3:    LOAD    RD, USRC        ; a line end was a space, a space a line end
        LDA     RD
        PHI     R9
        LDN     RD
        PLO     R9
        LDN     R9
        XRI     0AH
        BZ      UN3S
        LDI     0AH
        BR      UN3B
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
        BNZ     UN1
        GHI     R7
        XRI     HIGH(LOGB)
        BNZ     UN1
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
        BNZ      RE2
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
        BZ       RE4
        SEP     R4
        DW      DELN
        BR      RE5
RE3:    SEP     R4
        DW      INSN
        BR      RE5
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
        BNZ     RE6
        GHI     R7
        STR     R2
        GHI     RB
        XOR
        BZ      UFIN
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

; ---- Alt-K: lines first-last deleted, however many (a mark goes no further than the part, and ^K holds 512 bytes).
;   Asked and confirmed; then it works by keys queued for LTWRITER itself: ^_ first Enter Alt-K - and this Alt-K (DST's
;   'DL' says so) deletes from the cursor's line to the last, or to the part's end. More of the document, and lines
;   left: Alt-K queued again, and OVPCF (the part written, one read from the cursor's line). Each time the cursor must
;   be at the first line, with text there - if not (no such line; the card failed), it stops: never another line.
DST     EQU     LOGE - 7        ; kept in the undo log's end (the log is emptied): 'DL', the first line, the lines
DSTA    EQU     DST + 2         ;  left, 1: some are deleted already
DSTN    EQU     DST + 4
DSTF    EQU     DST + 6
XDEL:   LOAD    RD, DST
        LDA     RD
        XRI     'D'
        BNZ     DASK
        LDN     RD
        XRI     'L'
        LBZ     DGO
DASK:   LOAD    R8, DQ
        SEP     R4
        DW      PROMPT
        LBDF    DOUT
        LOAD    R8, INB
        SEP     R4
        DW      DNUM
        LBDF    DBAD
        SEP     R4
        DW      PVA
        DW      DA
        SEP     R4
        DW      DNUM            ; (one number: that line - R7 is still the first)
        SEP     R4
        DW      PVA
        DW      DB2
        SEP     R4              ; DN = last - first + 1; first 0, or the last before it: no
        DW      GVA
        DW      DA
        GHI     R7
        PHI     RB
        GLO     R7
        PLO     RB
        BNZ     DA1
        GHI     RB
        LBZ     DBAD
DA1:    SEP     R4
        DW      GVA
        DW      DB2
        SEP     R4
        DW      SUBRB
        LBNF    DBAD
        INC     R7
        SEP     R4
        DW      PVA
        DW      DN
        SEP     R4
        DW      MSGB
        SEP     R4
        DW      TPIN
        DB      'Delete lines ',0
        SEP     R4
        DW      GVA
        DW      DA
        SEP     R4
        DW      PDEC
        SEP     R4
        DW      TPIN
        DB      ' to ',0
        SEP     R4
        DW      GVA
        DW      DB2
        SEP     R4
        DW      PDEC
        SEP     R4
        DW      TPIN
        DB      '? No undo.  Y N',0
        SEP     R4
        DW      MSGE
        SEP     R4
        DW      RKEY
        ORI     20H
        XRI     'y'
        BNZ     DOUT
        SEP     R4
        DW      LOGCLR
        SEP     R4
        DW      GVA
        DW      DA
        SEP     R4
        DW      PVA
        DW      DSTA
        SEP     R4
        DW      GVA
        DW      DN
        SEP     R4
        DW      PVA
        DW      DSTN
        LOAD    RD, DSTF
        LDI     0
        STR     RD
        LDI     1FH             ; ^_ and what was typed
        SEP     R4
        DW      PUSHK
        LOAD    R9, INB
DK1:    LDA     R9              ; (^_ takes the number it starts with; a word first: line 0 - not found)
        BZ      DK4
        SEP     R4
        DW      PUSHK
        BR      DK1
DK4:    LDI     0DH
        SEP     R4
        DW      PUSHK
        SEP     R4
        DW      DAGAIN
DOUT:   SEP     R4
        DW      CLRMSG
        LDI     0
        SEP     R5
DBAD:   SEP     R4
        DW      MSGI
        DB      'Type them so: 20-119',0
        LDI     0
        SEP     R5
; -- the queued Alt-K: at the first line?
DGO:    LDI     0               ; ('DL' gone: the next Alt-K asks, unless DAGAIN)
        STR     RD
        SEP     R4
        DW      GWB
        DB      V_LOFF
        SEP     R4
        DW      GW
        DB      V_CLN
        SEP     R4
        DW      ADDRB
        INC     R7
        GHI     R7
        PHI     RB
        GLO     R7
        PLO     RB
        SEP     R4
        DW      GVA
        DW      DSTA
        SEP     R4
        DW      SUBRB
        GLO     R7
        LBNZ    DNO
        GHI     R7
        LBNZ    DNO
        SEP     R4              ; the cursor to its start
        DW      LSTART
        SEP     R4
        DW      MOVETO
        SEP     R4
        DW      GW8
        DB      V_GH
        GHI     R8
        XRI     HIGH(TEND)
        LBZ     DNO             ; (nothing there)
        SEP     R4
        DW      GVA
        DW      DSTN
        GHI     R7
        PHI     RC
        GLO     R7
        PLO     RC
DX1:    GHI     R8              ; RC lines out, or all to the part's end
        XRI     HIGH(TEND)
        BZ      DX2
        LDA     R8
        XRI     0AH
        BNZ     DX1
        DEC     RC
        GLO     RC
        BNZ     DX1
        GHI     RC
        BNZ     DX1
DX2:    GHI     RC
        PHI     R7
        GLO     RC
        PLO     R7
        SEP     R4
        DW      PVA
        DW      DSTN
        SEP     R4
        DW      PW8
        DB      V_GH
        SEP     R4
        DW      MARK
        SEP     R4
        DW      LOGCLR
        SEP     R4
        DW      CUROFF
        SEP     R4
        DW      PVA
        DW      OVCUR
        LOAD    RD, DSTF
        LDI     1
        STR     RD
        SEP     R4              ; lines left, and more of the document?
        DW      GVA
        DW      DSTN
        GLO     R7
        BNZ     DX3
        GHI     R7
        BZ      DEND
DX3:    SEP     R4
        DW      LASTP
        BDF     DEND
        SEP     R4
        DW      DAGAIN
        LOAD    R7, OVPCF
        SEP     R4
        DW      PVA
        DW      OVKEY
        LDI     2
        SEP     R5
DEND:   SEP     R4
        DW      MSGI
        DB      'Lines deleted',0
        LDI     0
        SEP     R5
DNO:    LOAD    RD, DSTF        ; (some deleted already: the save said why)
        LDN     RD
        BNZ     DNO1
        SEP     R4
        DW      MSGI
        DB      'Line not found: nothing deleted',0
DNO1:   LDI     0
        SEP     R5
; DAGAIN: 'DL', and Alt-K queued
DAGAIN: LOAD    RD, DST
        LDI     'D'
        STR     RD
        INC     RD
        LDI     'L'
        STR     RD
        LDI     1BH
        SEP     R4
        DW      PUSHK
        LDI     'k'
        LBR     PUSHK
; DNUM: R7 = the next number at R8 (to 63,999), DF = 0; none: DF = 1, R7 as it was. R8 past it.
DNUM:   LDN     R8
        BZ      DNX
        SMI     '0'
        BNF     DNS
        SMI     10
        BNF     DN1
DNS:    INC     R8
        BR      DNUM
DNX:    SMI     0
        SEP     R5
DN1:    LOAD    R7, 0
DN2:    LDN     R8
        SMI     '0'
        BNF     DN9
        SMI     10
        BDF     DN9
        GHI     R7              ; (too big: 0, which is refused)
        SMI     19H
        BDF     DN8
        GLO     R7              ; x 10: RB = x 2, R7 = x 8 + x 2
        SHL
        PLO     RB
        GHI     R7
        SHLC
        PHI     RB
        GLO     RB
        SHL
        PLO     R7
        GHI     RB
        SHLC
        PHI     R7
        GLO     R7
        SHL
        PLO     R7
        GHI     R7
        SHLC
        PHI     R7
        SEP     R4
        DW      ADDRB
        LDA     R8
        SMI     '0'
        STR     R2
        GLO     R7
        ADD
        PLO     R7
        GHI     R7
        ADCI    0
        PHI     R7
        BR      DN2
DN8:    LOAD    R7, 0
DN9:    ADI     0
        SEP     R5
DQ:     DB      'Delete lines (first-last): ',0
DA:     DW      0
DB2:    DW      0
DN:     DW      0
OVEND:
        END
