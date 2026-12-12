; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; ltwovl.inc - LTWRITER's overlays (in ltwc.inc): LTWRITER.OV1 (Enter, Tab, Shift-Tab on an outline line) and OV2
;   (Alt-N), each at most 2 sectors, built by build.py at OVBASE with LTWRITER's names. They run in IB and OB
;   ($7200-$75FF: the card's sector buffers, free while no part is read or written). The cursor is taken to the
;   part's top first (the text all at [GH, TEND)); its place is in OVCUR. Called at OVBASE + 2 (OVBASE: PEND, this
;   LTWRITER's) with D = what to do, an overlay reads the text and returns
;     D = 0  done (a message, perhaps);   2  not for it - the key does what it always does (OVKEY);
;     D = 1  an edit: EDK bytes out at the place EDP, then the text at INB (0-ended) in, the cursor to EDC.
OVBASE  EQU     IB
OVENT:  DB      0               ; what to do: its high 4 bits OVT's entry (0 OV1, 1 OV2, 3 OV3), the low 4 for it
OVCUR:  DW      0               ; the cursor's place (put back after)
OVKEY:  DW      0               ; D = 2: where the key goes
EDP:    DW      0               ; D = 1: the edit
EDK:    DB      0
EDC:    DW      0

; OVRUN: D = what to do; RF = where the key goes if the overlay says 2 (an LBR: never returns)
OVRUN:  PHI     RA
        LOAD    RD, OVENT
        GHI     RA
        STR     RD
        GHI     RF
        PHI     R7
        GLO     RF
        PLO     R7
        SEP     R4
        DW      PVA
        DW      OVKEY
        LOAD    RD, OVENT       ; which: OVENT's high 4 bits (OV1 0, OV2 1, OV3 3) -> OVT + 5 x that
        LDN     RD
        SHR
        SHR
        SHR
        SHR
        STR     R2
        SHL
        SHL
        ADD
        ADI     LOW(OVT)
        PLO     RA
        LDI     HIGH(OVT)
        ADCI    0
        PHI     RA
        LDN     RA              ; there?
        LBZ     OVMIS
        SEP     R4              ; the cursor to the top: the text all at [GH, TEND)
        DW      CUROFF
        SEP     R4
        DW      PVA
        DW      OVCUR
        LOAD    R7, 0
        SEP     R4
        DW      MOVETO
        LDA     RA              ; its sectors -> OVBASE
        PLO     RC
        LDA     RA
        PHI     R8
        LDA     RA
        PLO     R8
        LDA     RA
        PHI     R7
        LDN     RA
        PLO     R7
        LOAD    RF, OVBASE
OV2:    GLO     R7
        STXD
        GHI     R7
        STXD
        GLO     R8
        STXD
        GHI     R8
        STXD
        GLO     RC
        STXD
        SEP     R4
        DW      RXPOLL
        SEP     R4
        DW      KS_IDERD
        IRX
        LDXA
        PLO     RC
        LDXA
        PHI     R8
        LDXA
        PLO     R8
        LDXA
        PHI     R7
        LDX
        PLO     R7
        LBDF    OVBAD
        GHI     RF
        ADI     2
        PHI     RF
        INC     R7
        GLO     R7
        BNZ     OV3
        GHI     R7
        BNZ     OV3
        INC     R8
OV3:    DEC     RC
        GLO     RC
        BNZ     OV2
        LOAD    RD, OVBASE      ; this LTWRITER's?
        LDA     RD
        XRI     HIGH(PEND)
        LBNZ    OVBAD
        LDN     RD
        XRI     LOW(PEND)
        LBNZ    OVBAD
        LOAD    RD, OVENT
        LDN     RD
        SEP     R4
        DW      OVBASE + 2
        STXD                    ; (its answer, kept over MOVETO)
        SEP     R4              ; the cursor back
        DW      GVA
        DW      OVCUR
        SEP     R4
        DW      MOVETO
        IRX
        LDX
        LBZ     OVDRAW
        XRI     2
        LBNZ    EDAPP
        SEP     R4              ; 2: the key as always (an LBR to OVKEY)
        DW      GVA
        DW      OVKEY
        LOAD    RF, OVJ + 1
        GHI     R7
        STR     RF
        INC     RF
        GLO     R7
        STR     RF
OVJ:    LBR     LOOP
OVBAD:  SEP     R4              ; the cursor back
        DW      GVA
        DW      OVCUR
        SEP     R4
        DW      MOVETO
OVMIS:  SEP     R4
        DW      MSGI
        DB      'LTWRITER.OVn: missing, in pieces or wrong',0
        LBR     LOOP

; EDAPP: the overlay's edit (D = 1): EDK bytes out at EDP, INB in; the cursor to EDC. One step for undo.
EDAPP:  LOAD    RD, LGRP
        LDI     0
        STR     RD
        SEP     R4
        DW      GVA
        DW      EDP
        SEP     R4
        DW      PVA
        DW      UPOS
        SEP     R4              ; the cursor to EDP
        DW      MOVETO
        LOAD    RD, EDK
        LDN     RD
        LBZ     EA1
        PHI     RA
        LOAD    RD, UN
        GHI     RA
        STR     RD
        SEP     R4              ; the bytes going: logged ('D'), then out
        DW      GW
        DB      V_GH
        SEP     R4
        DW      PVA
        DW      USRC
        LOAD    RD, LTYP
        LDI     'D'
        STR     RD
        LOAD    RD, LGRP
        LDI     80H
        STR     RD
        SEP     R4
        DW      LOGADD
        SEP     R4
        DW      DELN
EA1:    LOAD    R8, INB         ; the new text: logged ('I'), then in
        SEP     R4
        DW      SLEN
        LBZ     EA2
        PHI     RA
        LOAD    RD, UN
        GHI     RA
        STR     RD
        LOAD    R7, INB
        SEP     R4
        DW      PVA
        DW      USRC
        LOAD    RD, LGRP
        LDN     RD
        ORI     'I'
        PHI     RA
        LOAD    RD, LTYP
        GHI     RA
        STR     RD
        SEP     R4
        DW      LOGADD
        SEP     R4
        DW      INSN
EA2:    SEP     R4
        DW      GVA
        DW      EDC
        SEP     R4
        DW      MOVETO
        SEP     R4
        DW      MARK
OVDRAW: LOAD    R7, 0FFFFH      ; the screen drawn again
        SEP     R4
        DW      PW
        DB      V_PGAP
        LDI     1
        SEP     R4
        DW      SETRD
        LBR     LOOP
