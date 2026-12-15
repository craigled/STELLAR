; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; ltwov6.asm - LTWRITER.OV6 (ltwovl.inc runs it at OVBASE): D = 60H Alt-I (a file put in at the cursor), 61H
;   Alt-O (the marked text written to a new file).
;   The kernel's file calls use $6C00-$6FFF (its folder and FAT sectors: here NANO.OVL's last part and the cut
;   buffer) and DATBUF, $7200-$73FF (this overlay's first sector). So: the first sector asks and checks; then the
;   second ($7400 on, OB: the kernel doesn't use it) keeps $6C00-$6FFF in the gap's top 1 KB, makes the calls, puts
;   the 1 KB back and finishes. (A part always leaves the gap 1 KB: RLIM.) FATCUR is forgotten before and after.
        CPU     1802
        INCL    "ltos.inc"
        INCL    "kapi.inc"
        INCL    "out/ksyms.inc"
        INCL    "out/ltwsyms.inc"

        ORG     OVBASE
        DW      PEND
OVGO:   ANI     0FH
        LBZ     QAI
        SMI     1
        LBZ     WOUT
        LBR     QAI2             ; 62H: Alt-V's file, its name in INB already
; ---- Alt-I: the gap to the cursor; the name
QAI:    LOAD    R8, QINS
        SEP     R4
        DW      PROMPT
        LBDF    QOUT
QAI2:   SEP     R4
        DW      QNAME
        LBDF    QOUT
        SEP     R4              ; the gap at the cursor: [GL, GH)
        DW      GVA
        DW      OVCUR
        SEP     R4
        DW      MOVETO
        SEP     R4
        DW      QGAP
        LBDF    QOUT0
        LDI     0
        LBR     WIN
; ---- Alt-O: the marked text (the mark to the cursor), its name
WOUT:   SEP     R4
        DW      GB
        DB      V_MKON
        LBNZ    WO1
        SEP     R4
        DW      MSGI
        DB      'Mark the text first (Alt-A)',0
        LDI     0
        SEP     R5
WO1:    SEP     R4              ; QA = the smaller of the mark and the cursor, QN = the bytes between
        DW      GW8
        DB      V_MARK
        SEP     R4
        DW      GVA
        DW      OVCUR
        GLO     R8              ; R7 - R8: a borrow - the cursor first
        STR     R2
        GLO     R7
        SM
        PLO     RC
        GHI     R8
        STR     R2
        GHI     R7
        SMB
        PHI     RC
        BDF     WO2
        GLO     RC              ; (negative: QN = -RC, QA = the cursor)
        SDI     0
        PLO     RC
        GHI     RC
        SDBI    0
        PHI     RC
        GHI     R7
        PHI     R8
        GLO     R7
        PLO     R8
WO2:    GHI     RC
        LBNZ    WO3
        GLO     RC
        LBZ     QOUT
WO3:    LOAD    RD, QN
        GHI     RC
        STR     RD
        INC     RD
        GLO     RC
        STR     RD
        SEP     R4              ; QA in memory: GH + it (the text all at [GH, TEND))
        DW      GW
        DB      V_GH
        GLO     R8
        STR     R2
        GLO     R7
        ADD
        PLO     R7
        GHI     R8
        STR     R2
        GHI     R7
        ADC
        PHI     R7
        SEP     R4
        DW      PVA
        DW      QA
        LOAD    R8, QOUTT
        SEP     R4
        DW      PROMPT
        LBDF    QOUT
        SEP     R4
        DW      QNAME
        LBDF    QOUT
        SEP     R4
        DW      QGAP
        LBDF    QOUT0
        LDI     1
        LBR     WIN
QOUT:   SEP     R4
        DW      CLRMSG
QOUT0:  LDI     0
        SEP     R5
; QGAP: the gap at least 1 KB (the kernel's $6C00-$6FFF is kept at its top)? No: said, DF = 1
QGAP:   SEP     R4
        DW      GW8
        DB      V_GL
        SEP     R4
        DW      GW
        DB      V_GH
        GLO     R8
        STR     R2
        GLO     R7
        SM
        GHI     R8
        STR     R2
        GHI     R7
        SMB
        SMI     4
        LBDF    QG9
        SEP     R4
        DW      MSGI
        DB      'Too full: write the file first',0
        SMI     0
        SEP     R5
QG9:    ADI     0
        SEP     R5

; WFIN: after the kernel's calls (the second sector's WEND, this sector read again): said, or finished
WFIN:
        LOAD    RD, QERR        ; said
        LDN     RD
        LBNZ    WSAY
        LOAD    RD, QWH
        LDN     RD
        LBNZ    WOK
; -- Alt-I done: GL past the bytes, CLN + their line ends; the cursor after them; the undo log cleared. An empty
;   file said (Alt-V's /CFG/_VERSE.TXT is empty when the shell made it but found no VERSE)
        SEP     R4
        DW      GW8
        DB      V_GL
        LOAD    RD, QN          ; RC = the bytes
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        LBNZ    QV1
        GHI     RC
        LBNZ    QV1
        SEP     R4
        DW      MSGI
        DB      'Empty file (no VERSE?)',0
        LDI     0
        SEP     R5
QV1:    GHI     RC
        STXD
        GLO     RC
        STXD
        SEP     R4
        DW      GWB
        DB      V_CLN
WI1:    GHI     RC
        BNZ     WI2
        GLO     RC
        BZ      WI3
WI2:    LDA     R8
        XRI     0AH
        BNZ     WI2A
        INC     RB
WI2A:   DEC     RC
        BR      WI1
WI3:    SEP     R4
        DW      PW8
        DB      V_GL
        SEP     R4
        DW      PWB
        DB      V_CLN
        IRX                     ; OVCUR += the bytes
        LDXA
        PLO     RC
        LDX
        PHI     RC
        SEP     R4
        DW      GVA
        DW      OVCUR
        GLO     RC
        STR     R2
        GLO     R7
        ADD
        PLO     R7
        GHI     RC
        STR     R2
        GHI     R7
        ADC
        PHI     R7
        SEP     R4
        DW      PVA
        DW      OVCUR
        SEP     R4
        DW      LOGCLR
        SEP     R4
        DW      MARK
        SEP     R4
        DW      MSGB
        SEP     R4
        DW      TPIN
        DB      'Put in ',0
        LBR     WN
WOK:    SEP     R4
        DW      MSGB
        SEP     R4
        DW      TPIN
        DB      'Wrote ',0
WN:     LOAD    RD, QN          ; n bytes
        LDA     RD
        PHI     R7
        LDN     RD
        PLO     R7
        SEP     R4
        DW      PDEC
        SEP     R4
        DW      TPIN
        DB      ' bytes',0
        SEP     R4
        DW      MSGE
        LDI     0
        SEP     R5
WSAY:   XRI     7               ; 7: Alt-I's file a piece at a time - the part written first (OVPCX), then OV7
        LBZ     WPC1
        XRI     7
        PLO     RC              ; the error's words: QERRT's n-th
        LOAD    R8, QERRT
WS1:    DEC     RC
        GLO     RC
        BZ      WS3
WS2:    LDA     R8
        BNZ     WS2
        BR      WS1
WS3:    SEP     R4
        DW      MSGB
        SEP     R4
        DW      TSTR
        SEP     R4
        DW      MSGE
        LDI     0
        SEP     R5
QINS:   DB      'Put in: ',0
QOUTT:  DB      'Write to: ',0
SEC1E:                          ; (build.py: below OVBASE + 512)

; ==== the second sector: the kernel's calls (D = 0 Alt-I, 1 Alt-O)
        ORG     OVBASE + 512
WIN:    PHI     RA              ; QWH: which
        LOAD    RD, QWH
        GHI     RA
        STR     RD
        LOAD    RD, QERR
        LDI     0
        STR     RD
        LOAD    RD, KS_WDIR     ; WDIR kept
        LDA     RD
        PHI     R9
        LDN     RD
        PLO     R9
        LOAD    RD, QWD
        GHI     R9
        STR     RD
        INC     RD
        GLO     R9
        STR     RD
        SEP     R4              ; R9 = GH - 1024: where $6C00-$6FFF is kept
        DW      GW
        DB      V_GH
        GHI     R7
        SMI     4
        PHI     R9
        GLO     R7
        PLO     R9
        LOAD    R8, 6C00H
        SEP     R4
        DW      QCOPY
        SEP     R4
        DW      QFATX
        LOAD    RF, INB         ; the name -> its 11 bytes (a path: WDIR its folder)
        LOAD    RD, Q11
        SEP     R4
        DW      K_PARSE
        LDI     1
        LBDF    WER
        LOAD    RD, QWH
        LDN     RD
        LBNZ    WW              ; Alt-O
; -- Alt-I: there? its size fits? read to GL
        LOAD    RD, Q11
        SEP     R4
        DW      KS_FINDN
        LDI     2
        LBDF    WER
        LOAD    RD, KS_DSIZE    ; RC = its size (below 64 KB)
        LDA     RD
        LBNZ    WBIG
        LDA     RD
        LBNZ    WBIG
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        SEP     R4              ; room: (GH - 1024) - GL, at least RC
        DW      GW8
        DB      V_GL
        SEP     R4
        DW      GW
        DB      V_GH
        GHI     R7
        SMI     4
        PHI     R7
        GLO     R8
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
        SM
        GHI     RC
        STR     R2
        GHI     R7
        SMB
        LBNF    WPCE            ; (too big for the part: a piece at a time)
        LOAD    RD, QN
        GHI     RC
        STR     RD
        INC     RD
        GLO     RC
        STR     RD
        LOAD    RD, KS_LDDST    ; read to GL
        GHI     R8
        STR     RD
        INC     RD
        GLO     R8
        STR     RD
        LOAD    RD, KS_LDSKIP
        LDI     0
        STR     RD
        SEP     R4
        DW      KS_LOADF
        LDI     3
        LBDF    WER
        LBR     WEND
WBIG:   LDI     4
        LBR     WER
WPC1:   LOAD    R7, OVPCX       ; (WSAY: the first sector read again, this one still here)
        SEP     R4
        DW      PVA
        DW      OVKEY
        LDI     2
        SEP     R5
WPCE:   SEP     R4              ; opened: LTWRITE7.OVL reads it a piece at a time (QERR 7: WSAY)
        DW      KS_FOPEN
        LDI     7
        LBR     WER
; -- Alt-O: not there already; written
WW:     LOAD    RD, Q11
        SEP     R4
        DW      KS_FINDN
        LDI     5
        LBNF    WER
        LOAD    RD, QN          ; RC = the bytes
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        SEP     R4
        DW      GVA
        DW      QA
        GHI     R7
        PHI     RA
        GLO     R7
        PLO     RA
        LOAD    RD, Q11
        SEP     R4
        DW      K_SAVER
        LBNF    WEND
        LDI     6
WER:    PHI     RB
        LOAD    RD, QERR
        GHI     RB
        STR     RD
WEND:   SEP     R4              ; the 1 KB back; WDIR back; FATCUR forgotten
        DW      GW
        DB      V_GH
        GHI     R7
        SMI     4
        PHI     R8
        GLO     R7
        PLO     R8
        LOAD    R9, 6C00H
        SEP     R4
        DW      QCOPY
        SEP     R4
        DW      QFATX
        LOAD    RD, QWD
        LDA     RD
        PHI     R9
        LDN     RD
        PLO     R9
        LOAD    RD, KS_WDIR
        GHI     R9
        STR     RD
        INC     RD
        GLO     R9
        STR     RD
        LOAD    RA, OVT + 30    ; the first sector back (DATBUF was over it): OVT's OV6, its first sector
        INC     RA
        LDA     RA
        PHI     R8
        LDA     RA
        PLO     R8
        LDA     RA
        PHI     R7
        LDN     RA
        PLO     R7
        LOAD    RF, OVBASE
        SEP     R4
        DW      KS_IDERD
        LBR     WFIN

; QCOPY: 1,024 bytes R8 -> R9
QCOPY:  LDI     4
        PHI     RC
        LDI     0
        PLO     RC
QC1:    LDA     R8
        STR     R9
        INC     R9
        DEC     RC
        GHI     RC
        BNZ     QC1
        GLO     RC
        BNZ     QC1
        SEP     R5
; QFATX: the kernel's FAT sector forgotten
QFATX:  LOAD    RD, KS_FATCUR
        LDI     0FFH
        STR     RD
        INC     RD
        STR     RD
        LOAD    RD, KS_FATDIRTY
        LDI     0
        STR     RD
        SEP     R5
QERRT:  DB      'Bad name',0
        DB      'No such file',0
        DB      'Not read',0
        DB      'Too big',0
        DB      'There already',0
        DB      'Not written',0
; QNAME: INB's name ended at its first space (0); none: DF = 1
QNAME:  LOAD    RD, INB
QN1:    LDN     RD
        SMI     21H
        BNF     QN2
        INC     RD
        BR      QN1
QN2:    LDI     0
        STR     RD
        LOAD    RD, INB
        LDN     RD
        BZ      QN3
        ADI     0
        SEP     R5
QN3:    SMI     0
        SEP     R5
QERR:   DB      0
QWH:    DB      0               ; 0 Alt-I, 1 Alt-O
QWD:    DW      0
QA:     DW      0
QN:     DW      0               ; (high first)
Q11:    DS      11
OVEND:
        END
