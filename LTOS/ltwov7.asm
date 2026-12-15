; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; ltwov7.asm - LTWRITER.OV7: an outline item's other lines (ltwovl.inc runs it at OVBASE: the text at [GH, TEND),
;   the cursor's place in OVCUR). An item's other lines: those after its labelled line with no label, indented and
;   not blank (OFHEAD, ltwout.inc). D (its low 4 bits):
;     3  the word wrap (WCHAR): the space at EDP becomes the line's end, the new line indented to the item's text
;        (the line's label or mark and its space), or as the line itself is if it is not an item's. Done here, not
;        by an edit (EDAPP): logged as part of the typed character's undo step, only the rows from DFROM drawn
;        again (as WCHAR's own break did); D = 2.
;     4  (OV1's edits run it, OVMORE): the item at the cursor - the first of its other lines not at its text's
;        column moved there, then again (OVMORE 74H) until none is; D = 0 then (the screen drawn again).
;     5  (OVPCX, after the part was written: Alt-I's file, opened by LTWRITE6.OVL, too big for the part) the part
;        emptied at the cursor (its text is on the card), then the file's next 2 KB read into it (CR left out);
;        OVKEY then OVPCX again (more to come) or OVPCF (the last: written, a part read from the cursor's line).
;        The kernel's file calls use $6C00-$6FFF and DATBUF (this overlay's first sector), so the reading is the
;        second sector's, $6C00-$6FFF kept at the empty part's top meanwhile (as LTWRITE6.OVL).
;   3 and 4 answer with an edit (EDP EDK INB EDC; D = 1) or D = 0; 5 with D = 2.
        CPU     1802
        INCL    "ltos.inc"
        INCL    "kapi.inc"
        INCL    "out/ksyms.inc"
        INCL    "out/ltwsyms.inc"

ZCMAX   EQU     60              ; the column at most (INB holds 63)

        ORG     OVBASE
        DW      PEND
OVGO:   PHI     RA
        SEP     R4              ; OTXB = GH: the text's start
        DW      GW
        DB      V_GH
        SEP     R4
        DW      PVA
        DW      OTXB
        GHI     RA
        ANI     0FH
        XRI     5
        LBZ     ZPC
        XRI     5 XOR 3
        LBNZ    ZREIN
; ---- 3: the wrap
        SEP     R4              ; the space's line
        DW      GVA
        DW      EDP
        SEP     R4
        DW      OADDT
        GHI     R7
        PHI     R8
        GLO     R7
        PLO     R8
        SEP     R4
        DW      OLSTRT
        GHI     R8
        STXD
        GLO     R8
        STXD
        SEP     R4
        DW      OFHEAD
        LBDF    ZW2
        IRX                     ; an item's: its text's column
        IRX
        SEP     R4
        DW      ZCOLC
        LBR     ZW3
ZW2:    IRX                     ; none: the line's own indent
        LDXA
        PLO     R8
        LDX
        PHI     R8
        SEP     R4
        DW      OPARSE
        LOAD    RD, PIND
        LDN     RD
        SEP     R4
        DW      ZCSET
ZW3:    SEP     R4              ; the space at EDP becomes the line's end ('R', part of the character's step,
        DW      GVA             ;  as WCHAR's break: the rows from DFROM drawn again)
        DW      EDP
        SEP     R4
        DW      PVA
        DW      UPOS
        SEP     R4
        DW      OADDT
        LDI     0AH
        STR     R7
        LOAD    R7, LFC
        SEP     R4
        DW      PVA
        DW      USRC
        LDI     'R' + 80H
        SEP     R4
        DW      LOGN1
        LDI     2
        SEP     R4
        DW      SETRD
        LOAD    RD, ZCOL        ; the spaces after it ('I', the same step); the cursor on by them
        LDN     RD
        LBZ     ZW9
        PLO     RC
        LOAD    RD, UN
        GLO     RC
        STR     RD
        LOAD    RF, INB
        SEP     R4
        DW      ZSPCS
        LOAD    R7, INB
        SEP     R4
        DW      PVA
        DW      USRC
        SEP     R4
        DW      GVA
        DW      UPOS
        INC     R7
        SEP     R4
        DW      PVA
        DW      UPOS
        LOAD    RD, LTYP
        LDI     'I' + 80H
        STR     RD
        SEP     R4
        DW      LOGADD
        SEP     R4
        DW      INSN
        SEP     R4              ; OVRUN puts the cursor back at OVCUR: on by the spaces
        DW      GVA
        DW      OVCUR
        LOAD    RD, ZCOL
        LDN     RD
        STR     R2
        GLO     R7
        ADD
        PLO     R7
        GHI     R7
        ADCI    0
        PHI     R7
        SEP     R4
        DW      PVA
        DW      OVCUR
ZW9:    LDI     2               ; done: LOOP (OVKEY), no redraw of all
        SEP     R5

; ---- 4: the item's other lines to its text's column
ZREIN:  SEP     R4
        DW      GVA
        DW      OVCUR
        SEP     R4
        DW      OADDT
        GHI     R7
        PHI     R8
        GLO     R7
        PLO     R8
        SEP     R4
        DW      OLSTRT
        SEP     R4
        DW      OFHEAD
        LBDF    ZR0
        SEP     R4
        DW      ZCOLC
        SEP     R4              ; from the item's line's end
        DW      GVA
        DW      PEOL
        GHI     R7
        PHI     R8
        GLO     R7
        PLO     R8
ZR1:    SEP     R4
        DW      ATEND
        LBDF    ZR0
        INC     R8              ; the next line
        SEP     R4
        DW      ATEND
        LBDF    ZR0
        SEP     R4
        DW      OFPAR
        XRI     1
        LBNZ    ZR0             ; not one of its lines: done
        LOAD    RD, ZCOL
        LDN     RD
        STR     R2
        LOAD    RD, PIND
        LDN     RD
        XOR
        LBNZ    ZR2
        SEP     R4              ; at the column already: the next
        DW      GVA
        DW      PEOL
        GHI     R7
        PHI     R8
        GLO     R7
        PLO     R8
        LBR     ZR1
ZR2:    GHI     R8              ; EDP: the line; EDK: its indent; INB: the column's spaces
        PHI     R7
        GLO     R8
        PLO     R7
        SEP     R4
        DW      OSUBT
        SEP     R4
        DW      PVA
        DW      EDP
        LOAD    RD, PIND
        LDN     RD
        PLO     RC
        LOAD    RD, EDK
        GLO     RC
        STR     RD
        LOAD    RF, INB
        SEP     R4
        DW      ZSPCS
        SEP     R4              ; the cursor stays (it is on the item's line, before these)
        DW      GVA
        DW      OVCUR
        SEP     R4
        DW      PVA
        DW      EDC
        LOAD    RD, OVMORE      ; then again
        LDI     74H
        STR     RD
        LDI     1
        SEP     R5
ZR0:    LDI     0
        SEP     R5

; ZCOLC: ZCOL = PLEND - R8 (the item's text's column). ZCSET: ZCOL = D. ZCMAX at most.
ZCOLC:  SEP     R4
        DW      GVA
        DW      PLEND
        GLO     R8
        STR     R2
        GLO     R7
        SM
ZCSET:  PLO     RC
        SMI     ZCMAX + 1
        BNF     ZCS1
        LDI     ZCMAX
        PLO     RC
ZCS1:   LOAD    RD, ZCOL
        GLO     RC
        STR     RD
        SEP     R5
; ---- 5: the part emptied at the cursor (OVCUR: its place; the text at [GH, TEND), written): WOFF and LOFF on by
;   the bytes and lines before it; nothing in memory (WCARD 0); the undo log cleared
ZPC:    SEP     R4              ; RB = the line ends in the OVCUR bytes at OTXB
        DW      GVA
        DW      OVCUR
        GHI     R7
        PHI     RC
        GLO     R7
        PLO     RC
        SEP     R4
        DW      GVA
        DW      OTXB
        GHI     R7
        PHI     R8
        GLO     R7
        PLO     R8
        LOAD    RB, 0
ZP1:    GHI     RC
        BNZ     ZP2
        GLO     RC
        BZ      ZP3
ZP2:    LDA     R8
        XRI     0AH
        BNZ     ZP2A
        INC     RB
ZP2A:   DEC     RC
        BR      ZP1
ZP3:    GHI     RB
        PHI     R7
        GLO     RB
        PLO     R7
        SEP     R4
        DW      ADDLOF
        SEP     R4              ; WOFF + OVCUR
        DW      GVA
        DW      OVCUR
        GHI     R7
        PHI     RB
        GLO     R7
        PLO     RB
        SEP     R4
        DW      GW
        DB      V_WOFF
        SEP     R4
        DW      ADDRB
        SEP     R4
        DW      PW
        DB      V_WOFF
        LOAD    R7, 0
        SEP     R4
        DW      PW
        DB      V_WCARD
        SEP     R4
        DW      PW
        DB      V_NLIN
        SEP     R4
        DW      PW
        DB      V_TLN
        LDI     0
        SEP     R4
        DW      PB
        DB      V_MKON
        LOAD    R7, TS
        SEP     R4
        DW      PW
        DB      V_GL
        SEP     R4
        DW      PW
        DB      V_TOPP
        LOAD    R7, TEND
        SEP     R4
        DW      PW
        DB      V_GH
        SEP     R4
        DW      LOGCLR
        LBR     ZPC2

SEC1E:                          ; (build.py: below OVBASE + 512)

; ==== the second sector: the kernel's calls (D 5)
        ORG     OVBASE + 512
ZPC2:   LOAD    R8, 6C00H       ; $6C00-$6FFF kept at the gap's top; the FAT sector forgotten
        LOAD    R9, TEND - 1024
        SEP     R4
        DW      ZCOPY
        SEP     R4
        DW      ZFATX
        LOAD    R7, TS
        SEP     R4
        DW      PVA
        DW      ZDST
        LOAD    R7, 0
        SEP     R4
        DW      PVA
        DW      ZLF
        LDI     4
        PLO     R7
        LOAD    RD, ZSC
        GLO     R7
        STR     RD
ZQ1:    SEP     R4              ; a sector of it: its bytes but CR to ZDST, its line ends counted
        DW      KS_FREAD
        LBDF    ZQ9
        SEP     R4
        DW      GVA
        DW      ZDST
        GHI     R7
        PHI     RA
        GLO     R7
        PLO     RA
        SEP     R4
        DW      GVA
        DW      ZLF
        LOAD    RF, KS_DATBUF
ZQ2:    GHI     RC
        BNZ     ZQ3
        GLO     RC
        BZ      ZQ4
ZQ3:    DEC     RC
        LDA     RF
        XRI     0DH
        BZ      ZQ2
        XRI     0DH XOR 0AH
        BNZ     ZQ3A
        INC     R7
ZQ3A:   XRI     0AH
        STR     RA
        INC     RA
        BR      ZQ2
ZQ4:    SEP     R4
        DW      PVA
        DW      ZLF
        GHI     RA
        PHI     R7
        GLO     RA
        PLO     R7
        SEP     R4
        DW      PVA
        DW      ZDST
        LOAD    RD, ZSC
        LDN     RD
        SMI     1
        STR     RD
        LBNZ    ZQ1
ZQ9:    LOAD    R8, TEND - 1024 ; the 1 KB back; the FAT sector forgotten
        LOAD    R9, 6C00H
        SEP     R4
        DW      ZCOPY
        SEP     R4
        DW      ZFATX
        SEP     R4              ; GL = ZDST, CLN = ZLF, OVCUR = the bytes; changed; all drawn again
        DW      GVA
        DW      ZDST
        SEP     R4
        DW      PW
        DB      V_GL
        GLO     R7
        SMI     LOW(TS)
        PLO     R7
        GHI     R7
        SMBI    HIGH(TS)
        PHI     R7
        SEP     R4
        DW      PVA
        DW      OVCUR
        SEP     R4
        DW      GVA
        DW      ZLF
        SEP     R4
        DW      PW
        DB      V_CLN
        LOAD    R7, 0FFFFH
        SEP     R4
        DW      PW
        DB      V_PGAP
        LDI     1
        SEP     R4
        DW      PB
        DB      V_MOD
        LDI     1
        SEP     R4
        DW      SETRD
        LOAD    R7, OVPCF       ; more of it (FREM not 0): OVPCX; else OVPCF, the last
        LOAD    RD, KS_FREM
        LDA     RD
        LBNZ    ZQM
        LDA     RD
        LBNZ    ZQM
        LDA     RD
        LBNZ    ZQM
        LDN     RD
        LBZ     ZQE
ZQM:    LOAD    R7, OVPCX
ZQE:    SEP     R4
        DW      PVA
        DW      OVKEY
        LDI     2
        SEP     R5
; ZCOPY: 1,024 bytes R8 -> R9
ZCOPY:  LDI     4
        PHI     RC
        LDI     0
        PLO     RC
ZC1:    LDA     R8
        STR     R9
        INC     R9
        DEC     RC
        GHI     RC
        BNZ     ZC1
        GLO     RC
        BNZ     ZC1
        SEP     R5
; ZFATX: the kernel's FAT sector forgotten
ZFATX:  LOAD    RD, KS_FATCUR
        LDI     0FFH
        STR     RD
        INC     RD
        STR     RD
        LOAD    RD, KS_FATDIRTY
        LDI     0
        STR     RD
        SEP     R5
; ZSPCS: ZCOL spaces at RF, then a 0
ZSPCS:  LOAD    RD, ZCOL
        LDN     RD
        PLO     RC
ZSP1:   GLO     RC
        BZ      ZSP9
        LDI     ' '
        STR     RF
        INC     RF
        DEC     RC
        BR      ZSP1
ZSP9:   STR     RF
        SEP     R5
ZCOL:   DS      1
ZDST:   DW      0
ZLF:    DW      0
ZSC:    DB      0
OVEND:
        END
