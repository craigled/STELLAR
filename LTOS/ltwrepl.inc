; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; ltwrepl.inc - LTWRITER's find and replace (^R), in ltwc.inc. It asks for the text (any case, as ^W) and what to
;   put in its place, then uses NANO's own search (FN1: from just past the cursor, across the parts). Back at
;   LOOP, UPOST comes here (RSTAT not 0): a match at the cursor, after the last one (RMIN: so a search that wraps
;   round ends it) - asked about (Y replace, N skip, A all the rest, Esc stop) or, after A, replaced at once.
;   The end: "Replaced n". One ^R is one step for undo (a 'D' and an 'I' record for each one replaced).
RSTAT:  DB      0               ; 0: not replacing; 1: searching (then ask); 2: asking; 3: replacing all
RMIN:   DW      0               ; the first place a match may be (in the file)
RPOS:   DW      0               ; the match being asked about (in the file)
RCNT:   DW      0               ; how many replaced
REPB:   DS      64              ; what goes in its place, 0-ended
RFT:    DB      'Find: ',0
RWT:    DB      'With: ',0

; ^R
HREPL:  LOAD    R8, RFT
        SEP     R4
        DW      PROMPT
        LBDF    LOOP
        LOAD    R8, INB         ; something typed: the new text to find, in upper case (Enter alone: the last)
        LDN     R8
        LBZ      QR1
        LOAD    R9, FINDB
QR0:    LDA     R8
        PLO     RB
        SMI     'a'
        BNF     QR0A
        SMI     26
        BDF     QR0A
        GLO     RB
        SMI     20H
        PLO     RB
QR0A:   GLO     RB
        STR     R9
        INC     R9
        LBNZ     QR0
QR1:    LOAD    R8, FINDB
        LDN     R8
        LBZ     LOOP
        LOAD    R8, RWT
        SEP     R4
        DW      PROMPT
        LBDF    LOOP
        LOAD    R8, INB
        LOAD    R9, REPB
QR2:    LDA     R8
        STR     R9
        INC     R9
        BNZ     QR2
        SEP     R4              ; from the cursor on
        DW      ABSPOS
        SEP     R4
        DW      PVA
        DW      RMIN
        LOAD    R7, 0
        SEP     R4
        DW      PVA
        DW      RCNT
        LOAD    RD, LGRP        ; (the undo log: this ^R one step)
        LDI     0
        STR     RD
        LOAD    RD, RSTAT
        LDI     1
        STR     RD
; RNEXT: the next match, from the cursor's place on (the cursor one back, as FN1 looks from just past it)
RNEXT:  SEP     R4
        DW      CUROFF
        GLO     R7
        LBNZ     RN1
        GHI     R7
        LBNZ     RN1
        SEP     R4              ; at the part's top: a match right here? (FN1 would look from just past it)
        DW      ATMAT
        LBNF    RCHK1
        LBR     FN1
RN1:    DEC     R7
        SEP     R4
        DW      MOVETO
        LBR     FN1

; RCHK: from UPOST, RSTAT not 0 (D: RSTAT)
RCHK:   XRI     2
        LBZ     UP9B            ; asking: the key does it
RCHK1:  SEP     R4              ; a match at the cursor, at RMIN or after?
        DW      ATMAT
        LBDF    RDONE
        SEP     R4
        DW      ABSPOS
        GHI     R7
        PHI     RB
        GLO     R7
        PLO     RB
        SEP     R4
        DW      GVA
        DW      RMIN
        GLO     R7
        STR     R2
        GLO     RB
        SM
        GHI     R7
        STR     R2
        GHI     RB
        SMB
        LBNF    RDONE           ; before RMIN: the search went round
        GHI     RB
        PHI     R7
        GLO     RB
        PLO     R7
        SEP     R4
        DW      PVA
        DW      RPOS
        LOAD    RD, RSTAT
        LDN     RD
        XRI     3
        LBZ     RDO
        LDI     2
        STR     RD
        SEP     R4
        DW      MSGI
        DB      'Replace? Y N A(ll) Esc',0
        LBR     UP9B
RDONE:  LOAD    RD, RSTAT
        LDI     0
        STR     RD
        SEP     R4
        DW      MSGB
        SEP     R4
        DW      TPIN
        DB      'Replaced ',0
        SEP     R4
        DW      GVA
        DW      RCNT
        SEP     R4
        DW      PDEC
        SEP     R4
        DW      MSGE
        LBR     UP9B

; LTWKEY: a key (RC), at LP2: asking? Y N A Esc; else LTWRITER's keys
LTWKEY: LOAD    RD, RSTAT
        LDN     RD
        XRI     2
        LBZ      QK1
        LOAD    R8, KTABW
        LBR     LP3
QK1:    GLO     RC
        ANI     0DFH
        XRI     'Y'
        LBZ     QK2
        XRI     'Y' XOR 'A'
        BZ      QK3
        XRI     'A' XOR 'N'
        BZ      QK4
        GLO     RC
        XRI     1BH
        BZ      RDONE2
        XRI     1BH XOR 03H
        LBNZ    LOOP            ; any other key: still asking
RDONE2: LBR     RDONE
QK2:    LDI     1               ; Y
        BR      QK5
QK3:    LDI     3               ; A
QK5:    STR     RD
        LBR     RDO
QK4:    LDI     1               ; N: on from just past it
        STR     RD
        SEP     R4
        DW      GVA
        DW      RPOS
        INC     R7
        SEP     R4
        DW      PVA
        DW      RMIN
        LBR     FN1
; RDO: the match at the cursor replaced; then the next
RDO:    SEP     R4              ; room: the gap + the match's length >= the new text's?
        DW      FLEN0
        PLO     RC              ; RC.0 the match's length
        LOAD    R8, REPB
        SEP     R4
        DW      SLEN
        PHI     RC              ; RC.1 the new text's
        SEP     R4
        DW      GW8
        DB      V_GL
        SEP     R4
        DW      GW
        DB      V_GH
        GLO     R8              ; R7 = the gap
        STR     R2
        GLO     R7
        SM
        PLO     R7
        GHI     R8
        STR     R2
        GHI     R7
        SMB
        PHI     R7
        GLO     RC
        STR     R2
        GLO     R7
        ADD
        PLO     R7
        GHI     R7
        ADCI    0
        LBNZ    QX1
        GHI     RC
        STR     R2
        GLO     R7
        SM
        LBDF    QX1
        LOAD    RD, RSTAT
        LDI     0
        STR     RD
        SEP     R4
        DW      MSGI
        DB      'No room to replace',0
        LBR     UP9B
QX1:    SEP     R4              ; the undo log: 'D' the match (from the text), 'I' the new text
        DW      CUROFF
        SEP     R4
        DW      PVA
        DW      UPOS
        SEP     R4
        DW      GW
        DB      V_GH
        SEP     R4
        DW      PVA
        DW      USRC
        LOAD    RD, UN
        GLO     RC
        STR     RD
        LOAD    RD, LGRP
        LDN     RD
        ORI     'D'
        PHI     RA
        LDI     80H
        STR     RD
        LOAD    RD, LTYP
        GHI     RA
        STR     RD
        GLO     RC
        STXD
        GHI     RC
        STXD
        SEP     R4
        DW      LOGADD
        LOAD    R7, REPB
        SEP     R4
        DW      PVA
        DW      USRC
        IRX
        LDXA
        PHI     RC
        LDX
        PLO     RC
        LOAD    RD, UN
        GHI     RC
        STR     RD
        LOAD    RD, LTYP
        LDI     'I' + 80H
        STR     RD
        GLO     RC
        STXD
        GHI     RC
        STXD
        SEP     R4
        DW      LOGADD
        IRX
        LDXA
        PHI     RC
        LDX
        PLO     RC
        SEP     R4              ; the match out: GH on by its length
        DW      GW
        DB      V_GH
        GLO     RC
        STR     R2
        GLO     R7
        ADD
        PLO     R7
        GHI     R7
        ADCI    0
        PHI     R7
        SEP     R4
        DW      PW
        DB      V_GH
        SEP     R4              ; the new text in, at GL
        DW      GW8
        DB      V_GL
        LOAD    R9, REPB
QX2:    LDA     R9
        BZ      QX3
        STR     R8
        INC     R8
        LBR      QX2
QX3:    SEP     R4
        DW      PW8
        DB      V_GL
        SEP     R4
        DW      GVA
        DW      RCNT
        INC     R7
        SEP     R4
        DW      PVA
        DW      RCNT
        SEP     R4              ; RMIN: just past the new text
        DW      ABSPOS
        SEP     R4
        DW      PVA
        DW      RMIN
        SEP     R4
        DW      MARK
        LOAD    R7, 0FFFFH
        SEP     R4
        DW      PW
        DB      V_PGAP
        LDI     1
        SEP     R4
        DW      SETRD
        SEP     R4
        DW      FIXUP
        LBR     RNEXT
