; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; ltwov3.asm - LTWRITER.OV3: Alt-L, the layout menu (ltwovl.inc runs it at OVBASE: the text at [GH, TEND), the
;   cursor's place in OVCUR). Each choice puts EROFF's dot line above the cursor's line, so the document stays
;   plain text (EROFF prints it: Alt-P):
;     C .ce (centre the next line)   B .bp (a new page)   M .ll N (line length)   L .pl N (page length)
;     H .he 'text''' (a header)      N .fo ''- % -'' (page numbers at the foot)
;   W counts this part's words, lines and bytes (and the file's bytes). Esc: nothing.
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
        SEP     R4              ; OLSP: the cursor's line's start (in memory)
        DW      GVA
        DW      OVCUR
        GHI     R7
        PHI     RB
        GLO     R7
        PLO     RB
        SEP     R4
        DW      GVA
        DW      OTXB
        GLO     RB
        STR     R2
        GLO     R7
        ADD
        PLO     R8
        GHI     RB
        STR     R2
        GHI     R7
        ADC
        PHI     R8
        SEP     R4
        DW      OLSTRT
        GHI     R8
        PHI     R7
        GLO     R8
        PLO     R7
        SEP     R4
        DW      PVA
        DW      OLSP
        SEP     R4              ; the menu; a key
        DW      MSGI
        DB      'Layout: C centre  B new page  M margin  L page length  H header  N page no.  W words',0
        SEP     R4
        DW      RKEY
        ANI     0DFH            ; (upper case)
        PLO     RA
        LOAD    R9, ZMENU       ; the choice
ZM1:    LDA     R9
        LBZ     ZOUT            ; none of them: nothing
        STR     R2
        GLO     RA
        XOR
        BZ      ZM2
        INC     R9
        INC     R9
        INC     R9
        INC     R9
        BR      ZM1
ZM2:    LDA     R9              ; RF: its line (0: W, the words); R8: its question (0: none)
        PHI     RF
        LDA     R9
        PLO     RF
        LDA     R9
        PHI     R8
        LDN     R9
        PLO     R8
        GHI     RF
        LBZ     ZWORDS
        GHI     R8
        LBZ     ZM4
        GHI     RF              ; (RF kept over PROMPT)
        STXD
        GLO     RF
        STXD
        SEP     R4
        DW      PROMPT
        IRX
        LDXA
        PLO     RF
        LDX
        PHI     RF
        LBDF    ZOUT
        LOAD    RD, INB         ; nothing typed: nothing
        LDN     RD
        LBZ     ZOUT
        LOAD    R8, ZTYPED      ; what was typed, kept
ZM2A:   LDA     RD
        STR     R8
        INC     R8
        BNZ     ZM2A
ZM4:    LOAD    R8, INB         ; INB = the dot line ('|': what was typed), LF
ZM5:    LDA     RF
        LBZ     ZM7
        XRI     '|'
        BZ      ZM6
        XRI     '|'
        STR     R8
        INC     R8
        BR      ZM5
ZM6:    LOAD    RD, ZTYPED
ZM6A:   LDA     RD
        BZ      ZM5
        STR     R8
        INC     R8
        BR      ZM6A
ZM7:    LDI     0AH
        STR     R8
        INC     R8
        LDI     0
        STR     R8
        GLO     R8              ; RB.0: its length
        SMI     LOW(INB)
        PLO     RB
        SEP     R4              ; EDP: the line's start (from the text's start)
        DW      GVA
        DW      OTXB
        GHI     R7
        PHI     RC
        GLO     R7
        PLO     RC
        SEP     R4
        DW      GVA
        DW      OLSP
        GLO     RC
        STR     R2
        GLO     R7
        SM
        PLO     R7
        GHI     RC
        STR     R2
        GHI     R7
        SMB
        PHI     R7
        SEP     R4
        DW      PVA
        DW      EDP
        LOAD    RD, EDK
        LDI     0
        STR     RD
        SEP     R4              ; EDC: the cursor, after what went in above it
        DW      GVA
        DW      OVCUR
        GLO     RB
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
ZOUT:   SEP     R4
        DW      CLRMSG
        LDI     0
        SEP     R5
; W: this part's words, lines and bytes; the file's bytes
ZWORDS: SEP     R4
        DW      GVA
        DW      OTXB
        GHI     R7
        PHI     R8
        GLO     R7
        PLO     R8
        LOAD    R9, 0           ; words
        LOAD    RC, 0           ; lines
        LDI     1               ; RA.0: 1 after a space (a word starts at the next letter)
        PLO     RA
ZW1:    GHI     R8
        XRI     HIGH(TEND)
        BZ      ZW5
        LDA     R8
        XRI     0AH
        BNZ     ZW2
        INC     RC
        BR      ZW3
ZW2:    XRI     0AH XOR ' '
        BZ      ZW3
        XRI     ' ' XOR 09H
        BZ      ZW3
        GLO     RA
        BZ      ZW1
        INC     R9
        LDI     0
        PLO     RA
        BR      ZW1
ZW3:    LDI     1
        PLO     RA
        BR      ZW1
ZW5:    GLO     RC
        STXD
        GHI     RC
        STXD
        GLO     R9
        STXD
        GHI     R9
        STXD
        SEP     R4
        DW      MSGB
        SEP     R4
        DW      TPIN
        DB      'This part: ',0
        IRX
        LDXA
        PHI     R7
        LDX
        PLO     R7
        SEP     R4
        DW      PDEC
        SEP     R4
        DW      TPIN
        DB      ' words, ',0
        IRX
        LDXA
        PHI     R7
        LDX
        PLO     R7
        SEP     R4
        DW      PDEC
        SEP     R4
        DW      TPIN
        DB      ' lines, ',0
        SEP     R4              ; its bytes: TEND - the text's start
        DW      GVA
        DW      OTXB
        GLO     R7
        SDI     LOW(TEND)
        PLO     R7
        GHI     R7
        SDBI    HIGH(TEND)
        PHI     R7
        SEP     R4
        DW      PDEC
        SEP     R4
        DW      TPIN
        DB      ' bytes.  The file: ',0
        SEP     R4
        DW      GW
        DB      V_FLEN
        SEP     R4
        DW      PDEC
        SEP     R4
        DW      TPIN
        DB      ' bytes',0
        SEP     R4
        DW      MSGE
        LDI     0
        SEP     R5

; the choices: the key, its line ('|': what was typed), the question's address (0: none)
ZMENU:  DB      'C'
        DW      ZCE
        DB      0, 0
        DB      'B'
        DW      ZBP
        DB      0, 0
        DB      'N'
        DW      ZFO
        DB      0, 0
        DB      'M'
        DW      ZLL
        DW      ZQLL
        DB      'L'
        DW      ZPL
        DW      ZQPL
        DB      'H'
        DW      ZHE
        DW      ZQHE
        DB      'W'
        DW      0
        DB      0, 0
        DB      0
ZCE:    DB      '.ce',0
ZBP:    DB      '.bp',0
ZFO:    DB      '.fo ',27H,27H,'- % -',27H,27H,0
ZLL:    DB      '.ll |',0
ZPL:    DB      '.pl |',0
ZHE:    DB      '.he ',27H,'|',27H,27H,27H,0
ZQLL:   DB      'Line length (EROFF: 65): ',0
ZQPL:   DB      'Page length (EROFF: 60, 0 none): ',0
ZQHE:   DB      'Header: ',0
ZTYPED: DS      64
OVEND:
        END
