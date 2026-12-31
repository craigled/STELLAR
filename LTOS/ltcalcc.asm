; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; ltcalcc.asm - the second part of /LIB/LTCALC.OVL: LTCALC's ^C and ^V (Craig, 2026-12-30). Read into the kernel's two
;   file buffers each time, as ^B's part is (ltcalcb.asm), so the sheet keeps its room.
; ^C notes WHICH cell, row or column it is (CLIPM: 1 a cell, 2 a row, 3 a column; CLIPR CLIPC); ^V copies what is there
;   when it is pressed. CLIPM goes back to 0 when a sheet is opened, or rows or columns move (LTCALC's CLEAR1).
; ^V: a line for each cell copied is made in the pool's free room, references in formulas moved as far as the cell is
;   (off the sheet: A0, ERR); only if all fit are the cells pasted over taken out, and the lines read as a file's are.
;   A row or column is pasted whole: where the one copied is empty, so is the other after it.
        CPU     1802
        INCL    "ltos.inc"
        INCL    "kapi.inc"
        INCL    "out/ltccsyms.inc"

        ORG     KS_DATBUF
        DW      POOL            ; (LTCALC checks it)
        LOAD    RD, KEY
        LDN     RD
        XRI     03H
        LBNZ    PASTE
; ---- ^C
        LOAD    R8, QCOPY
        SEP     R4
        DW      MESSAGE
        SEP     R4
        DW      RKEYV
        LOAD    RD, KEY
        LDN     RD
        ANI     0DFH
        PLO     RC
        LDI     1
        PLO     RB
        GLO     RC
        XRI     'C'
        BZ      CP1
        INC     RB
        GLO     RC
        XRI     'R'
        BZ      CP1
        INC     RB
        GLO     RC
        XRI     'L'
        LBNZ    KCANCEL
CP1:    LOAD    RD, CLIPM
        GLO     RB
        STR     RD
        SEP     R4
        DW      WHERE
        LOAD    RD, CLIPR
        GHI     RA
        STR     RD
        INC     RD              ; CLIPC
        GLO     RA
        STR     RD
        SEP     R4              ; something in it?
        DW      SEEK
        DW      CLIPR
        BDF     CP2
        LOAD    R8, MCOPIED
        LBR     KMSG
CP2:    LOAD    RD, CLIPM
        LDI     0
        STR     RD
        LOAD    R8, MEMPTY
        LBR     KMSG
; ---- ^V
PASTE:  LOAD    R8, MNOCLIP
        LOAD    RD, CLIPM
        LDN     RD
        LBZ     KMSG
        SEP     R4
        DW      WHERE
        LOAD    RD, TOR
        GHI     RA
        STR     RD
        INC     RD              ; TOC
        GLO     RA
        STR     RD
        STR     R2
        LOAD    R8, MSAME       ; onto itself?
        LOAD    RD, CLIPC
        LDN     RD
        XOR
        BNZ     PS1
        DEC     RD
        GHI     RA
        STR     R2
        LDN     RD
        XOR
        LBZ     KMSG
PS1:    LOAD    R8, MEMPTY
        SEP     R4
        DW      SEEK
        DW      CLIPR
        LBDF    KMSG
        SEP     R4              ; something where it goes?
        DW      SEEK
        DW      TOR
        BDF     PS2
        LOAD    R8, QOVER
        SEP     R4
        DW      ASKYN
        LBNF    KCANCEL
PS2:    LOAD    RD, SPON
        LDI     1
        STR     RD
        LOAD    RD, CFULL
        LDI     0
        STR     RD
        LOAD    RD, TOPV        ; the new lines at the pool's top
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        LOAD    RD, OUTP
        GHI     RC
        STR     RD
        INC     RD
        GLO     RC
        STR     RD
        LOAD    RD, FREEN       ; the free slots: 256 (0: with FREEH 1) less those in use
        LDI     0
        STR     RD
        INC     RD
        STR     RD
        PLO     R7
PS3:    SEP     R4
        DW      USED
        BZ      PS4
        XRI     GONE
        BNZ     PS5
PS4:    LOAD    RD, FREEN + 1
        LDN     RD
        ADI     1
        STR     RD
        DEC     RD
        LDN     RD
        ADCI    0
        STR     RD
PS5:    INC     R7
        GLO     R7
        LBNZ    PS3
; each cell copied, its line written for where it goes
PL1:    SEP     R4
        DW      ISIN
        DW      CLIPR
        LBNZ    PL9
        GLO     R7
        STXD
        SEP     R4
        DW      SPINT
        IRX
        LDX
        PLO     R7
        SEP     R4
        DW      ISIN            ; RA = the cell again
        DW      CLIPR
        SEP     R4
        DW      MOVE
        SEP     R4              ; a slot more, if there is nothing there now
        DW      FIND
        BNF     PL3
        LOAD    RD, FREEN + 1
        LDN     RD
        SMI     1
        STR     RD
        DEC     RD
        LDN     RD
        SMBI    0
        STR     RD
        BDF     PL3
        LOAD    RD, CFULL
        LDI     1
        STR     RD
PL3:    SEP     R4
        DW      PUTR
        LDI     ' '
        SEP     R4
        DW      PUTO
        SEP     R4
        DW      SRCP
        LDN     R8
        XRI     '='
        PLO     R9              ; (R9.0 = 0: a formula)
PL4:    LDN     R8              ; a character at a time
        PLO     RC
        XRI     0AH
        BZ      PL8
        GLO     R9
        BNZ     PL6
        GLO     RC              ; a letter, after no letter or digit: a reference?
        SEP     R4
        DW      LETTER
        BNF     PL6
        LOAD    RD, PREVC
        LDN     RD
        PLO     RC
        SEP     R4
        DW      LETTER
        BDF     PL6
        GLO     RC
        SMI     '0'
        BNF     PL5
        SMI     10
        BNF     PL6
PL5:    GHI     R8              ; (R8 kept: PREF moves it even when it says no)
        STXD
        GLO     R8
        STXD
        SEP     R4
        DW      PREF
        IRX
        BNF     PL7
        LDXA
        PLO     R8
        LDX
        PHI     R8
PL6:    LDA     R8              ; any other, as it is
        PLO     RC
        LOAD    RD, PREVC
        GLO     RC
        STR     RD
        SEP     R4
        DW      PUTO
        LBR     PL4
PL7:    IRX                     ; one: moved as far as the cell is
        SEP     R4
        DW      MOVE
        BNF     PL75
        LOAD    RA, 0FF00H      ; (off the sheet: A0)
PL75:   SEP     R4
        DW      PUTR
        LOAD    RD, PREVC
        LDI     '1'
        STR     RD
        LBR     PL4
PL8:    LDI     0AH
        SEP     R4
        DW      PUTO
PL9:    INC     R7
        GLO     R7
        LBNZ    PL1
        LOAD    RD, CFULL       ; no room: nothing changed
        LDN     RD
        BZ      PT0
        SEP     R4
        DW      SPINEND
        LOAD    RD, SPON
        LDI     0
        STR     RD
        LOAD    R8, MNORM
        LBR     KMSG
; they fit. NEWL = minus the new lines' length; what they go over out (its slots kept for now: what needs them must
;   be worked out again)
PT0:    LOAD    RD, TOPV
        LOAD    RF, OUTP
        LDA     RF
        PHI     RC
        LDN     RF
        PLO     RC
        INC     RD              ; TOPV - OUTP
        SEX     RD
        GLO     RC
        SD
        PLO     RB
        DEC     RD
        GHI     RC
        SDB
        PHI     RB
        SEX     R2
        GHI     RC
        STR     RD
        INC     RD
        GLO     RC
        STR     RD
        LOAD    RD, NEWL
        GHI     RB
        STR     RD
        INC     RD
        GLO     RB
        STR     RD
        LDI     0
        PLO     R7
PT1:    SEP     R4
        DW      ISIN
        DW      TOR
        BNZ     PT2
        SEP     R4
        DW      REMOVE
        GLO     R7
        PLO     RD
        LDI     HIGH(TYP)
        PHI     RD
        LDI     F_DIRTY + F_CHG
        STR     RD
PT2:    INC     R7
        GLO     R7
        BNZ     PT1
        LOAD    RD, TOPV + 1    ; LNP = where the new lines are now
        LOAD    RF, NEWL + 1
        SEX     RF
        LDN     RD
        ADD
        PLO     RC
        DEC     RD
        DEC     RF
        LDN     RD
        ADC
        PHI     RC
        SEX     R2
        LOAD    RD, LNP
        GHI     RC
        STR     RD
        INC     RD
        GLO     RC
        STR     RD
        LOAD    RD, CSVM
        LDI     0
        STR     RD
        SEP     R4              ; read as a file's, all worked out
        DW      LO6
        LDI     0               ; what is left empty: its slot free
        PLO     R7
PT3:    SEP     R4
        DW      USED
        BZ      PT4
        XRI     GONE
        BZ      PT4
        SEP     R4
        DW      KINDR7
        BNZ     PT4
        SEP     R4
        DW      FREE
PT4:    INC     R7
        GLO     R7
        BNZ     PT3
        LOAD    RD, CHG
        LDI     1
        STR     RD
        SEP     R4
        DW      REDRAW
        LBR     MAINL
; WHERE: RA = the cursor's cell; for a row its column 0, for a column its row 0
WHERE:  SEP     R4
        DW      CURP
        LOAD    RD, CLIPM
        LDN     RD
        SMI     2
        BNF     WH9
        BNZ     WH2
        PLO     RA
        SEP     R5
WH2:    LDI     0
        PHI     RA
WH9:    SEP     R5
; USED: D = slot R7.0's row (from 1; 0 never used, GONE emptied)
USED:   GLO     R7
        PLO     RD
        LDI     HIGH(ROW)
        PHI     RD
        LDN     RD
        SEP     R5
; SEEK: DF = 0 if any cell is in the one (row, column) the address after the call names. R7 used
SEEK:   LDA     R6
        PHI     RF
        LDA     R6
        PLO     RF
        LDI     0
        PLO     R7
SK1:    SEP     R4
        DW      ISINF
        BZ      SK8
        INC     R7
        GLO     R7
        BNZ     SK1
        SMI     0
        SEP     R5
SK8:    ADI     0
        SEP     R5
; ISIN: D = 0 if slot R7.0's cell (RA = it) is in the one the address after the call names. ISINF: the one at RF (kept)
ISIN:   LDA     R6
        PHI     RF
        LDA     R6
        PLO     RF
ISINF:  SEP     R4
        DW      USED
        BZ      IS1
        XRI     GONE
        BZ      IS1
        LDN     RD
        SMI     1
        PHI     RA
        LDI     HIGH(COL)
        PHI     RD
        LDN     RD
        PLO     RA
        LOAD    RD, CLIPM
        LDN     RD
        XRI     3
        BZ      IS2
        LDN     RF              ; the row
        STR     R2
        GHI     RA
        XOR
        BNZ     IS1
        LDN     RD
        XRI     2
        BZ      IS3
IS2:    INC     RF              ; the column
        LDN     RF
        DEC     RF
        STR     R2
        GLO     RA
        XOR
IS3:    SEP     R5
IS1:    LDI     1
        SEP     R5
; MOVE: the cell RA moved from (CLIPR, CLIPC) to (TOR, TOC). DF = 1: off the sheet
MOVE:   LOAD    RD, TOR
        LOAD    RF, CLIPR
        GHI     RA
        SEP     R4
        DW      MV1
        PHI     RA
        LBDF    MO9
        SMI     NROW            ; (rows 0-253)
        LBDF    MO9
        INC     RD
        INC     RF
        GLO     RA
        SEP     R4
        DW      MV1
        PLO     RA
MO9:    SEP     R5
; MV1: D + M(RD) - M(RF) -> D; DF = 1 if it is under 0 or over 255
MV1:    SEX     RD
        ADD
        PLO     RC
        LDI     0
        ADCI    0
        PHI     RC
        SEX     RF
        GLO     RC
        SM
        PLO     RC
        GHI     RC
        SMBI    0
        SEX     R2
        ADI     0FFH            ; 0: DF = 0; 1 or FF: DF = 1
        GLO     RC
        SEP     R5
; PUTR: the cell RA (its row from 0; FF: row 0) written
PUTR:   GHI     RA
        ADI     1
        PHI     RA
        LBR     PUTREF
; LETTER: DF = 1 if D is a letter (RC.0 kept)
LETTER: ANI     0DFH
        SMI     'A'
        BNF     LE9
        SDI     25
LE9:    SEP     R5
QCOPY:  DB      'Copy: C cell, R row, L column (Esc: nothing) ',0
MCOPIED: DB     'Copied: ^V pastes it.',0
MNOCLIP: DB     'Nothing copied yet (^C).',0
MEMPTY: DB      'Nothing there to copy.',0
MSAME:  DB      'That is the one you copied.',0
QOVER:  DB      'Paste over what is there? Y/N ',0
TOR:    DB      0               ; where it goes (TOC follows)
TOC:    DB      0
FREEN:  DB      0,0
NEWL:   DB      0,0
CEND:
        END
