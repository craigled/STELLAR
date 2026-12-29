; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; encfg.inc - in NANO.PRG, past the code that stays (RESEND): the start's work with /CFG/NANO.CFG, before
;   ATTACH.PRG is put over it. Its lines (capitals; any other line is left alone):
;     LAST=/DOCS/NOTES.TXT   the file NANO opened last: "File name (Enter: ...)" offers it; NANO writes it
;     TAB=4                  Tab: spaces to the next column that is a multiple of 1, 2, 4 (as before) or 8
;     INDENT=1               Enter: the new line starts with as many spaces as the one before
;     LINES=CRLF             written with CR LF line ends (LINES=LF, or none: LF, as before)
;     CMODE=0                (NANO) no C mode: a .C, .SC, .ASM or .H file is edited as any other (encmode.inc)
;   NANO +n name: CFGRD's end puts ^_ n Enter in the key ring, so NANO opens the file at line n.
;   CFGRD reads it and puts the settings into NANO's code (TAB=: HTAB's two numbers; INDENT=1: LBR AIND at
;   HENTER; LINES=CRLF: CLEN for GLEN in WB and XSAVE, FPUTC for FPUT in WB). ASKNM offers LAST=; CFGWR writes
;   the new LAST= (the other lines kept) once the name is good. /CFG is a folder the installer makes; no folder,
;   no file: NANO as before. All of it before NANO.OVL comes in: the kernel's folder and FAT sectors
;   ($6C00-$6FFF) are where NANO.OVL and the cut buffer go, so its calls are made first.
;   Its bytes in the text's room, $5800 up (free at the start; NANO.OVL comes in at $5000 later).
        IF      LTW
CFGX    EQU     40H             ; (its start-up code is longer: the next seven 64 bytes up)
CFGP    EQU     6000H           ; LTWRITER: the file as read (767 bytes at most: RECENT= lines), a 0 after it
        ELSE
CFGX    EQU     0
CFGP    EQU     5800H           ; the file as read (255 bytes at most), a 0 after it
        ENDI
CFGLP   EQU     CFGX + 5900H           ; LAST='s path, 0-ended ("": none)
SAVEN   EQU     CFGX + 5A00H           ; the name as given (to 255 characters), 0-ended
CFGB    EQU     CFGX + 5B00H           ; the file CFGWR writes (LAST=, the folder's path, /, the name, LF, the rest)
CFG11   EQU     CFGX + 5F80H           ; NANO    CFG
CFGW    EQU     CFGX + 5F90H           ; WDIR, kept
CFGR    EQU     CFGX + 5F92H           ; RF, kept
CMOFF   EQU     CFGX + 5F94H           ; (NANO) 1: CMODE=0 read
RESEND:                         ; NANO.PRG's code that stays ends here; the rest is for the start alone (ATTACH.PRG,
                                ;  at $4D00, and then the text are put over it)
OLD:    SEP     R4
        DW      K_PIN
        DB      'Not for this kernel - install LTOS again.',0DH,0AH,0
        LBR     K_MAIN
BADNM:  SEP     R4
        DW      K_PIN
        DB      'Not a file name.',0DH,0AH,0
        LBR     K_MAIN
NOATT:  SEP     R4
        DW      K_PIN
        DB      'No ATTACH.PRG on the card.',0DH,0AH,0
        LBR     K_MAIN
; CFGKP: WDIR -> CFGW.  CFGEND: WDIR back from CFGW.
CFGKP:  LOAD    RD, KS_WDIR
        LOAD    RC, CFGW
        BR      CK1
CFGEND: LOAD    RD, CFGW
        LOAD    RC, KS_WDIR
CK1:    LDA     RD
        STR     RC
        INC     RC
        LDN     RD
        STR     RC
        SEP     R5
LASTK:  DB      'LAST=',0
TABK:   DB      'TAB=',0
INDK:   DB      'INDENT=1',0
CRLFK:  DB      'LINES=CRLF',0
        IF      LTW
CFGNM:  DB      '/CFG/LTWRITER.CFG',0
WIDK:   DB      'WIDTH=',0
        ELSE
CFGNM:  DB      '/CFG/NANO.CFG',0
CMK:    DB      'CMODE=0',0
CMEXT:  DB      'C  ','SC ','ASM','H  ',0
        ENDI

; CFGRD: the file -> CFGP; its settings into the code; CFGLP = LAST='s path. RF and WDIR kept.
CFGRD:
        IF      LTW             ; "Starting up..." already here (-p -k ...: they have something to say first)
        SEP     R4
        DW      K_SKIPSP
        LDN     RF
        XRI     '-'
        LBZ     ST0A
        SEP     R4
        DW      STUPM
ST0A:
        ENDI
        IF      LTW             ; LTWRITER: WIDTH 72 unless set; typing goes through WCHAR (word wrap, ltwc.inc)
        GLO     RF              ; where the gap overlays are (RF and WDIR kept)
        STXD
        GHI     RF
        STXD
        LOAD    RD, KS_WDIR
        LDA     RD
        STXD
        LDN     RD
        STXD
        SEP     R4
        DW      OVSCAN
        LOAD    RD, KS_WDIR
        IRX
        LDXA
        PHI     RA
        LDXA
        STR     RD
        INC     RD
        GHI     RA
        STR     RD
        LDXA
        PHI     RF
        LDX
        PLO     RF
        LOAD    RD, NOTE + V_WID
        LDI     72
        STR     RD
        LOAD    RD, LP5J + 1
        LDI     HIGH(WCHAR)
        STR     RD
        INC     RD
        LDI     LOW(WCHAR)
        STR     RD
        LOAD    RD, LOOP        ; LOOP's first call: UPOST (the undo log: what the key did), then FIXUP
        LDI     0C0H
        STR     RD
        INC     RD
        LDI     HIGH(UPOST)
        STR     RD
        INC     RD
        LDI     LOW(UPOST)
        STR     RD
        ENDI
        LOAD    RD, CFGP
        LDI     0
        STR     RD
        LOAD    RD, CFGLP
        IF      LTW             ; (LOAD leaves its low byte in D: NANO's is 0 already, LTWRITER's is 40H)
        LDI     0
        ENDI
        STR     RD
        IF      LTW = 0
        LOAD    RD, CMOFF       ; (LOAD leaves its low byte in D)
        LDI     0
        STR     RD
        ENDI
        LOAD    RD, CFGR
        GHI     RF
        STR     RD
        INC     RD
        GLO     RF
        STR     RD
        SEP     R4
        DW      CFGKP
        LOAD    RF, CFGNM
        LOAD    RD, CFG11
        SEP     R4
        DW      K_PARSE         ; WDIR = /CFG (DF: no such folder)
        LBDF    CR9
        LOAD    RD, CFG11
        SEP     R4
        DW      KS_FINDN
        LBDF    CR9
        LOAD    RD, KS_DSIZE    ; 255 bytes at most (the size: 4 bytes, the high one first)
        LDA     RD
        LBNZ    CR9
        LDA     RD
        LBNZ    CR9
        LDA     RD
        IF      LTW             ; (LTWRITER: 767 - CFGB, the file written, stays below CFG11)
        SMI     3
        LBDF    CR9
        ELSE
        LBNZ    CR9
        ENDI
        LOAD    RD, KS_LDDST
        LDI     HIGH(CFGP)
        STR     RD
        INC     RD
        LDI     LOW(CFGP)
        STR     RD
        LOAD    RD, KS_LDSKIP
        LDI     0
        STR     RD
        SEP     R4
        DW      KS_LOADF
        LBDF    CR8
        IF      LTW
        LOAD    RD, KS_DSIZE + 2 ; a 0 after it
        LDA     RD
        ADI     HIGH(CFGP)
        PHI     RA
        LDN     RD
        PLO     RA
        LDI     0
        STR     RA
        ELSE
        LOAD    RD, KS_DSIZE + 3 ; a 0 after it
        LDN     RD
        PLO     RD
        LDI     HIGH(CFGP)
        PHI     RD
        LDI     0
        STR     RD
        ENDI
        LOAD    R8, CFGP        ; each line
CR1:    LDN     R8
        LBZ     CR9
        LOAD    RC, LASTK
        SEP     R4
        DW      KEYM
        LBNF    CRL
        LOAD    RC, TABK
        SEP     R4
        DW      KEYM
        LBNF    CRT
        LOAD    RC, INDK
        SEP     R4
        DW      KEYM
        LBNF    CRI
        LOAD    RC, CRLFK
        SEP     R4
        DW      KEYM
        LBNF    CRC
        IF      LTW
        LOAD    RC, WIDK
        SEP     R4
        DW      KEYM
        LBNF    CRW
        LOAD    RC, ASK
        SEP     R4
        DW      KEYM
        LBNF    CRA
        ELSE
        LOAD    RC, CMK
        SEP     R4
        DW      KEYM
        LBNF    CRM
        ENDI
CRN:    LDA     R8              ; the next line
        LBZ     CR8Z
        XRI     0AH
        LBNZ    CRN
        LBR     CR1
CR8Z:   DEC     R8
        LBR     CR1
CRL:    LOAD    RD, CFGLP       ; LAST=path
CRL1:   LDN     R8
        SMI     21H             ; (a CR, LF, space or 0 ends it)
        LBNF    CRL2
        LDA     R8
        STR     RD
        INC     RD
        LBR     CRL1
CRL2:   LDI     0
        STR     RD
        LBR     CRN
CRT:    LDN     R8              ; TAB=n: 1, 2, 4 or 8
        SMI     '1'
        LBNF    CRN
        SMI     8
        LBDF    CRN
        ADI     8               ; D = n - 1: n a power of 2 when (n - 1) AND n = 0
        PLO     RC
        ADI     1
        STR     R2
        GLO     RC
        AND
        LBNZ    CRN
        LOAD    RD, HTANI + 1   ; ANI n - 1
        GLO     RC
        STR     RD
        LOAD    RD, HTSDI + 1   ; SDI n
        LDN     R2
        STR     RD
        LBR     CRN
        IF      LTW
CRW:    LDI     0               ; WIDTH=n: 20 to 79
        PLO     RB
CRW1:   LDN     R8
        SMI     '0'
        LBNF    CRW2
        SMI     10
        LBDF    CRW2
        GLO     RB              ; RB.0 = RB.0 x 10 + the digit
        SHL
        STR     R2
        SHL
        SHL
        ADD
        STR     R2
        LDA     R8
        SMI     '0'
        ADD
        PLO     RB
        SMI     100
        LBDF    CRN
        LBR     CRW1
CRW2:   GLO     RB
        SMI     20
        LBNF    CRN
        SMI     60
        LBDF    CRN
        LOAD    RD, NOTE + V_WID
        GLO     RB
        STR     RD
        LBR     CRN
        ENDI
        IF      LTW = 0
CRM:    LOAD    RD, CMOFF       ; CMODE=0
        LDI     1
        STR     RD
        LBR     CRN
        ENDI
CRI:    LOAD    RD, HENTER      ; INDENT=1: LBR AIND
        LDI     0C0H
        STR     RD
        INC     RD
        LDI     HIGH(AIND)
        STR     RD
        INC     RD
        LDI     LOW(AIND)
        STR     RD
        LBR     CRN
CRC:    LOAD    RF, CRLFT       ; LINES=CRLF: CLEN, FPUTC in their places
CRC1:   LDA     RF
        PHI     RD
        LBZ     CRN
        LDA     RF
        PLO     RD
        LDA     RF
        STR     RD
        INC     RD
        LDA     RF
        STR     RD
        LBR     CRC1
CRLFT:  DW      WBL1, CLEN, WBL2, CLEN, XSL1, CLEN, WBP1, FPUTC, WBP2, FPUTC
        DB      0
CR8:    LOAD    RD, CFGP
        LDI     0
        STR     RD
CR9:    SEP     R4
        DW      CFGEND
        LOAD    RD, CFGR
        LDA     RD
        PHI     RF
        LDN     RD
        PLO     RF
        IF      LTW = 0         ; NANO +n name: ^_ n Enter in the key ring (a name must follow; RA scans, as
        SEP     R4              ;  PUSHK uses RF.1)
        DW      K_SKIPSP
        LDN     RF
        XRI     '+'
        LBNZ    CRP9
        GHI     RF
        PHI     RA
        GLO     RF
        PLO     RA
        INC     RA
CRP1:   LDN     RA              ; past the digits and the spaces after them
        SMI     '0'
        BNF     CRP2
        SMI     10
        BDF     CRP2
        INC     RA
        LBR     CRP1
CRP2:   LDN     RA
        XRI     ' '
        BNZ     CRP3
        INC     RA
        LBR     CRP2
CRP3:   LDN     RA              ; no name after it: +n left as it is
        LBZ     CRP9
        GHI     RA              ; RC = the name; RA back to the digits
        PHI     RC
        GLO     RA
        PLO     RC
        GHI     RF
        PHI     RA
        GLO     RF
        PLO     RA
        INC     RA
        LDI     1FH
        SEP     R4
        DW      PUSHK
CRP4:   LDN     RA
        SMI     '0'
        BNF     CRP5
        SMI     10
        BDF     CRP5
        LDA     RA
        SEP     R4
        DW      PUSHK
        BR      CRP4
CRP5:   LDI     0DH
        SEP     R4
        DW      PUSHK
        GHI     RC              ; RF = the name
        PHI     RF
        GLO     RC
        PLO     RF
        ENDI
CRP9:   SEP     R5
; KEYM: the line at R8 starts with the text at RC (0-ended)? DF = 0: yes, R8 past it; DF = 1: no, R8 kept
KEYM:   GHI     R8
        PHI     RD
        GLO     R8
        PLO     RD
KM1:    LDA     RC
        BZ      KM9
        STR     R2
        LDA     RD
        XOR
        BZ      KM1
        SMI     0               ; (D not 0: DF = 1)
        SEP     R5
KM9:    GHI     RD
        PHI     R8
        GLO     RD
        PLO     R8
        ADI     0               ; DF = 0
        SEP     R5

; ASKNM: "File name (Enter: the last file): " - RF -> the name typed, or the last file's; nothing: back to LTOS
;   (LTWRITER: the recent ones listed first, 1-5; a number picks one)
ASKNM:
        IF      LTW
        SEP     R4
        DW      RECL
        ENDI
        SEP     R4
        DW      K_PIN
        DB      'File name',0
        LOAD    RD, CFGLP
        LDN     RD
        LBZ     AN1
        SEP     R4
        DW      K_PIN
        DB      ' (Enter: ',0
        LOAD    R8, CFGLP
        SEP     R4
        DW      TSTR
        LDI     ')'
        SEP     R4
        DW      TXB
AN1:    SEP     R4
        DW      K_PIN
        DB      ': ',0
        LOAD    RF, INB
        LOAD    RC, INMAX
        SEP     R4
        DW      F_INPUTL
        LBDF    K_MAIN
        SEP     R4
        DW      K_PCRLF
        LOAD    RF, INB
        SEP     R4
        DW      K_SKIPSP
        LDN     RF
        LBNZ    AN9
        LOAD    RF, CFGLP       ; Enter: the last file, if there is one
        LDN     RF
        LBZ     K_MAIN
AN9:
        IF      LTW
        LBR     RECN            ; (1-5: a recent one)
        ELSE
        SEP     R5
        ENDI

; KEEPNM: the name at RF (to a space, CR or 0) -> SAVEN, 0-ended. RF kept.
KEEPNM: LOAD    RD, SAVEN
        GHI     RF
        PHI     RC
        GLO     RF
        PLO     RC
KN1:    LDA     RC
        STR     RD
        INC     RD
        SMI     21H
        BDF     KN1
        DEC     RD
        LDI     0
        STR     RD
        SEP     R5

; CFGWR: /CFG/NANO.CFG = LAST= the file's path (the folder's path first for a name not from the root), a LF,
;   then the file's other lines as they were - written only when the path is not LAST='s already. No /CFG:
;   nothing; a write that fails: nothing said. WDIR kept (WHERE moves it).
CFGWR:
        IF      LTW = 0
        SEP     R4              ; C mode, for this file?
        DW      CMSET
        ENDI
        SEP     R4
        DW      CFGKP
        LOAD    RF, CFGB        ; LAST=
        LOAD    RD, LASTK
CW1:    LDA     RD
        BZ      CW2
        STR     RF
        INC     RF
        BR      CW1
CW2:    LOAD    RD, SAVEN
        LDN     RD
        XRI     '/'
        LBZ     CW4
        LOAD    RD, CFGR        ; the current folder's path, then /
        GHI     RF
        STR     RD
        INC     RD
        GLO     RF
        STR     RD
        SEP     R4
        DW      KS_WHERE        ; RF -> it ("" for the root)
        LOAD    RD, CFGR
        LDA     RD
        PHI     RA
        LDN     RD
        PLO     RA
CW3:    LDA     RF
        LBZ     CW3E
        STR     RA
        INC     RA
        LBR     CW3
CW3E:   LDI     '/'
        STR     RA
        INC     RA
        GHI     RA
        PHI     RF
        GLO     RA
        PLO     RF
CW4:    LOAD    RD, SAVEN       ; the name, with its 0
CW5:    LDA     RD
        STR     RF
        INC     RF
        BNZ     CW5
        LOAD    RD, CFGB + 5    ; the same as LAST='s path: nothing to write
        LOAD    RC, CFGLP
CW6:    LDA     RD
        STR     R2
        LDA     RC
        XOR
        IF      LTW
        LBNZ    CW7
        ELSE
        BNZ     CW7
        ENDI
        LDN     R2
        IF      LTW
        LBNZ    CW6
        ELSE
        BNZ     CW6
        ENDI
        LBR     CW9
CW7:    DEC     RF              ; its 0 a LF
        LDI     0AH
        STR     RF
        INC     RF
        IF      LTW             ; LTWRITER: the last file the first RECENT=, then 3 more (not this one)
        SEP     R4
        DW      RECW
        ENDI
        LOAD    R8, CFGP        ; then the other lines (a LAST= line left out)
CW8:    LDN     R8
        IF      LTW
        LBZ     CWW
        ELSE
        BZ      CWW
        ENDI
        LOAD    RC, LASTK
        SEP     R4
        DW      KEYM
        BNF     CW8S
        IF      LTW
        SEP     R4              ; (RECENT= lines: RECQ says which go)
        DW      RECQ
        BDF     CW8S
        ENDI
CW8C:   LDA     R8              ; copy the line, its LF too
        IF      LTW
        LBZ     CW8Z
        ELSE
        BZ      CW8Z
        ENDI
        STR     RF
        INC     RF
        XRI     0AH
        BNZ     CW8C
        IF      LTW
        LBR     CW8
        ELSE
        BR      CW8
        ENDI
CW8S:   LDA     R8              ; skip the line
        IF      LTW
        LBZ     CW8Z
        ELSE
        BZ      CW8Z
        ENDI
        XRI     0AH
        IF      LTW
        LBNZ    CW8S
        SKP                     ; (past the DEC)
        ELSE
        BNZ     CW8S
        BR      CW8
        ENDI
CW8Z:   DEC     R8
        IF      LTW
        LBR     CW8
        ELSE
        BR      CW8
        ENDI
CWW:    LOAD    RD, CFGR        ; the end, kept
        GHI     RF
        STR     RD
        INC     RD
        GLO     RF
        STR     RD
        LOAD    RF, CFGNM
        LOAD    RD, CFG11
        SEP     R4
        DW      K_PARSE         ; WDIR = /CFG
        LBDF    CW9
        LOAD    RD, CFGR        ; RC = the bytes
        LDA     RD
        PHI     RC
        LDN     RD
        SMI     LOW(CFGB)
        PLO     RC
        GHI     RC
        SMBI    HIGH(CFGB)
        PHI     RC
        LOAD    RD, CFG11
        LOAD    RA, CFGB
        SEP     R4
        DW      K_SAVER
CW9:    LBR     CFGEND
        IF      LTW
        INCL    "ltwscan.inc"
        ENDI

        IF      LTW = 0
; CMSET: C mode for a .C, .SC, .ASM or .H file (unless CMODE=0): LBR CIND at HENTER, CINS in HCHAR (encmode.inc)
CMSET:  LOAD    RD, CMOFF
        LDN     RD
        LBNZ    CMS9
        LOAD    RF, CMEXT
CMS1:   LDN     RF
        LBZ     CMS9            ; none of them
        LOAD    RD, NOTE + V_DOCNM + 8
        LDI     3
        PLO     RC
        LDI     0
        PLO     RB
CMS2:   LDA     RF
        STR     R2
        LDA     RD
        XOR
        BZ      CMS3
        LDI     1
        PLO     RB
CMS3:   DEC     RC
        GLO     RC
        BNZ     CMS2
        GLO     RB
        LBNZ    CMS1
        LOAD    RD, HENTER
        LDI     0C0H
        STR     RD
        INC     RD
        LDI     HIGH(CIND)
        STR     RD
        INC     RD
        LDI     LOW(CIND)
        STR     RD
        LOAD    RD, HCHAR + 1
        LDI     HIGH(CINS)
        STR     RD
        INC     RD
        LDI     LOW(CINS)
        STR     RD
CMS9:   SEP     R5
        ENDI
