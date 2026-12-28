; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; ltcalcb.asm - /LIB/LTCALC.OVL: LTCALC's ^B - the numbers of the cursor's column as bars, 20 rows a page. Read into the
;   kernel's two file buffers (KS_DATBUF and KS_OBUF, 1,024 bytes: free but while a file is read or written) each time ^B is pressed, so the sheet
;   keeps its room. It uses LTCALC's own routines (out/ltcsyms.inc, from build.py's ltcalc_ovl).
;   A line: the row, its name (column A's cell; B's when the cursor is in A), the number, the bar. The longest bar is 50;
;   with a minus number in the column the bars go left and right of a line in the middle, 25 at most. ERR: no bar.
;   verify_ltcalc.py's part 12 checks it against Python's sums.
        CPU     1802
        INCL    "ltos.inc"
        INCL    "kapi.inc"
        INCL    "out/ltcsyms.inc"
; the variables: SUM's and MAX's, which are free between formulas
ROWN    EQU     FSUM            ; the row looked at (from 0)
SCRR    EQU     FSUM + 1        ; the screen row the next bar goes on
SLOTN   EQU     FSUM + 2        ; that number's slot
SOME    EQU     FCNT            ; 1: there is a number
NEG     EQU     FCNT + 1        ; 1: there is a minus one
AXIS    EQU     27              ; the screen column of the line the bars start from (52 with minus numbers)

        ORG     KS_DATBUF
        DW      POOL            ; (LTCALC checks it)
        LOAD    RD, ROWN        ; ---- the biggest number, its sign left out -> FMAX (from 0.01 up)
        LDI     14
        PLO     RC
BZ1:    LDI     0
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        BNZ     BZ1
        LOAD    RD, FMAX + 3
        LDI     1
        STR     RD
        LDI     0
        PLO     R7
BM1:    GLO     R7
        PLO     RD
        LDI     HIGH(ROW)
        PHI     RD
        LDN     RD
        BZ      BM9             ; (a slot never used)
        XRI     GONE
        BZ      BM9
        LDI     HIGH(COL)
        PHI     RD
        LDN     RD
        STR     R2
        LOAD    RD, CURCOL
        LDN     RD
        XOR
        BNZ     BM9
        SEP     R4
        DW      KINDR7
        SMI     K_NUM
        BNF     BM9             ; text
        SMI     K_FERR - K_NUM
        BDF     BM9             ; ERR
        LOAD    RD, SOME
        LDI     1
        STR     RD
        SEP     R4
        DW      GETV
        LOAD    RD, ACC
        LDN     RD
        SHL
        BNF     BM2
        LOAD    RD, NEG
        LDI     1
        STR     RD
        LOAD    RD, ACC + 3
        SEP     R4
        DW      NEGP
BM2:    LOAD    RF, FMAX + 3
        LOAD    RD, ACC + 3
        SEP     R4
        DW      CMPV
        BDF     BM9
        LOAD    RF, ACC
        LOAD    RD, FMAX
        SEP     R4
        DW      COPY4
BM9:    INC     R7
        GLO     R7
        BNZ     BM1
        LOAD    RD, SOME
        LDN     RD
        BNZ     PAGE
        LOAD    R8, MNONE
        LBR     KMSG
; ---- a page: the heading, then 20 rows
PAGE:   SEP     R4
        DW      CLS
        SEP     R4
        DW      TPIN
        DB      'Column ',0
        LDI     0
        PHI     RA
        SEP     R4
        DW      CELLA
        LOAD    RF, NBUF
        SEP     R4
        DW      COLNM
        LDI     0
        STR     RF
        LOAD    R8, NBUF
        SEP     R4
        DW      TSTR
        SEP     R4              ; row 1's text, if it is one
        DW      FINDK
        XRI     K_TEXT
        BNZ     PG2
        SEP     R4
        DW      TPIN
        DB      ': ',0
        SEP     R4
        DW      SRCP
PG1:    LDA     R8
        PLO     RB
        SMI     20H
        BNF     PG2
        GLO     RB
        SEP     R4
        DW      TXB
        BR      PG1
PG2:    LOAD    RD, SCRR
        LDI     3
        STR     RD
; ---- a row
BR1:    LOAD    RD, ROWN
        LDN     RD
        PHI     RA
        SEP     R4
        DW      CELLA
        SEP     R4
        DW      FINDK
        SMI     K_NUM
        LBNF    BR9             ; nothing there, or text
        LOAD    RD, SCRR
        LDN     RD
        XRI     23
        LBZ     MORE
        LOAD    RD, SLOTN
        GLO     R7
        STR     RD
        LDI     1               ; the row's number
        SEP     R4
        DW      GOCOL
        GHI     RA
        ADI     1
        PHI     RA
        LOAD    RF, NBUF
        SEP     R4
        DW      ROWNM
        LOAD    R8, NBUF
        SEP     R4
        DW      TSTR
        LDI     5               ; its name
        SEP     R4
        DW      GOCOL
        LOAD    RD, ROWN
        LDN     RD
        PHI     RA
        GLO     RA
        BZ      BR2
        LDI     1
BR2:    XRI     1               ; (column A; the cursor in A: B)
        PLO     RA
        SEP     R4
        DW      FINDK
        BZ      BR4
        LOAD    RD, SLF
        LDI     1
        STR     RD
        SEP     R4
        DW      CELLTXT
        LOAD    R8, CBUF
        SEP     R4
        DW      TSTR
BR4:    LOAD    RD, SLOTN       ; the number
        LDN     RD
        PLO     R7
        SEP     R4
        DW      KINDR7
        SMI     K_FERR
        BNF     BR5
        LDI     23
        SEP     R4
        DW      GOCOL
        LOAD    R8, SERR
        SEP     R4
        DW      TSTR
        LBR     BR8
BR5:    SEP     R4
        DW      GETV
        SEP     R4
        DW      FMT
        LOAD    RD, FMTL
        LDN     RD
        SDI     26
        SEP     R4
        DW      GOCOL
        LOAD    R8, FMTB
        SEP     R4
        DW      TSTR
        LOAD    RF, ACC         ; ACC = the number * 100 / the biggest: -1.00 to 1.00
        LOAD    RD, BV
        SEP     R4
        DW      COPY4
        LOAD    RF, FMAX
        LOAD    RD, ACC
        SEP     R4
        DW      COPY4
        SEP     R4
        DW      DIVBA
        LOAD    RD, ACC + 3     ; RB.0 = that without its sign, 0 to 100
        LDN     RD
        PLO     RB
        LOAD    RD, MSIGN
        LDN     RD
        SHL
        BNF     BB1
        GLO     RB
        SDI     0
        PLO     RB
BB1:    LOAD    RD, NEG         ; R8.0 = the bar's length, R8.1 = the line's column
        LDN     RD
        BNZ     BB2
        LDI     AXIS
        PHI     R8
        GLO     RB
        ADI     1
        BR      BB3
BB2:    LDI     AXIS + 25
        PHI     R8
        GLO     RB
        ADI     2
        SHR
BB3:    SHR
        PLO     R8
        LBNZ     BB5
        LOAD    RD, BV          ; 0: but 1 if the number is not
        LDI     4
        PLO     RC
BB4:    LDA     RD
        LBNZ     BB45
        DEC     RC
        GLO     RC
        LBNZ     BB4
        BR      BB5
BB45:   INC     R8
BB5:    LOAD    RD, MSIGN
        LDN     RD
        SHL
        BNF     BB6
        GLO     R8              ; a minus one: the bar, then the line
        STR     R2
        GHI     R8
        SM
        SEP     R4
        DW      GOCOL
        SEP     R4
        DW      BLOCKS
        LDI     '|'
        SEP     R4
        DW      TXB
        BR      BR8
BB6:    GHI     R8
        SEP     R4
        DW      GOCOL
        LDI     '|'
        SEP     R4
        DW      TXB
        SEP     R4
        DW      BLOCKS
BR8:    LOAD    RD, SCRR
        LDN     RD
        ADI     1
        STR     RD
BR9:    LOAD    RD, ROWN
        LDN     RD
        ADI     1
        STR     RD
        XRI     NROW
        LBNZ    BR1
        SEP     R4
        DW      LINE24
        DB      'Any key: the sheet',0
        BR      BACK
MORE:   SEP     R4
        DW      LINE24
        DB      'Space: more rows   Esc: the sheet',0
        LOAD    RD, KEY
        LDN     RD
        XRI     1BH
        LBNZ    PAGE
BACK:   SEP     R4
        DW      REDRAW
        LBR     MAINL
; LINE24: the text after the call on the last line, and a key -> KEY
LINE24: LOAD    RC, 1801H
        SEP     R4
        DW      GOTO
LN1:    LDA     R6
        BZ      LN2
        SEP     R4
        DW      TXB
        BR      LN1
LN2:    LBR     RKEYV
; BLOCKS: R8.0 blocks
BLOCKS: SEP     R4
        DW      TPIN
        DB      1BH,'[7m',0
BK1:    GLO     R8
        BZ      BK2
        LDI     ' '
        SEP     R4
        DW      TXB
        DEC     R8
        BR      BK1
BK2:    SEP     R4
        DW      TPIN
        DB      1BH,'[0m',0
        SEP     R5
; GOCOL: the cursor to column D of the row SCRR
GOCOL:  PLO     RC
        LOAD    RD, SCRR
        LDN     RD
        PHI     RC
        LBR     GOTO
; CELLA: RA.0 = the cursor's column
CELLA:  LOAD    RD, CURCOL
        LDN     RD
        PLO     RA
        SEP     R5
; FINDK: R7.0 = the slot of the cell RA, D = its kind (0: it is empty)
FINDK:  SEP     R4
        DW      FIND
        BDF     FK1
        GLO     RC
        PLO     R7
        LBR     KINDR7
FK1:    LDI     0
        SEP     R5
MNONE:  DB      'No numbers in this column.',0
BEND:
        END
