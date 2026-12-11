; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; encfg.inc - in NANO.PRG, past the code that stays (RESEND): the start's work with /CFG/NANO.CFG, before
;   ATTACH.PRG is put over it. Its lines (capitals; any other line is left alone):
;     LAST=/DOCS/NOTES.TXT   the file NANO opened last: "File name (Enter: ...)" offers it; NANO writes it
;     TAB=4                  Tab: spaces to the next column that is a multiple of 1, 2, 4 (as before) or 8
;     INDENT=1               Enter: the new line starts with as many spaces as the one before
;     LINES=CRLF             written with CR LF line ends (LINES=LF, or none: LF, as before)
;   CFGRD reads it and puts the settings into NANO's code (TAB=: HTAB's two numbers; INDENT=1: LBR AIND at
;   HENTER; LINES=CRLF: CLEN for GLEN in WB and XSAVE, FPUTC for FPUT in WB). ASKNM offers LAST=; CFGWR writes
;   the new LAST= (the other lines kept) once the name is good. /CFG is a folder the installer makes; no folder,
;   no file: NANO as before. All of it before NANO.OVL comes in: the kernel's folder and FAT sectors
;   ($6C00-$6FFF) are where NANO.OVL and the cut buffer go, so its calls are made first.
;   Its bytes in the text's room, $5800 up (free at the start; NANO.OVL comes in at $5000 later).
CFGP    EQU     5800H           ; the file as read (255 bytes at most), a 0 after it
CFGLP   EQU     5900H           ; LAST='s path, 0-ended ("": none)
SAVEN   EQU     5A00H           ; the name as given (to 255 characters), 0-ended
CFGB    EQU     5B00H           ; the file CFGWR writes (LAST=, the folder's path, /, the name, LF, the rest)
CFG11   EQU     5F80H           ; NANO    CFG
CFGW    EQU     5F90H           ; WDIR, kept
CFGR    EQU     5F92H           ; RF, kept
RESEND:                         ; NANO.PRG's code that stays ends here; the rest is for the start alone (ATTACH.PRG,
                                ;  at $4D00, and then the text are put over it)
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
CFGNM:  DB      '/CFG/NANO.CFG',0

; CFGRD: the file -> CFGP; its settings into the code; CFGLP = LAST='s path. RF and WDIR kept.
CFGRD:  LOAD    RD, CFGP
        LDI     0
        STR     RD
        LOAD    RD, CFGLP
        STR     RD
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
        LBNZ    CR9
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
        LOAD    RD, KS_DSIZE + 3 ; a 0 after it
        LDN     RD
        PLO     RD
        LDI     HIGH(CFGP)
        PHI     RD
        LDI     0
        STR     RD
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
        SEP     R5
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
ASKNM:  SEP     R4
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
AN9:    SEP     R5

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
CFGWR:  SEP     R4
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
        BZ      CW3E
        STR     RA
        INC     RA
        BR      CW3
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
        BNZ     CW7
        LDN     R2
        BNZ     CW6
        LBR     CW9
CW7:    DEC     RF              ; its 0 a LF
        LDI     0AH
        STR     RF
        INC     RF
        LOAD    R8, CFGP        ; then the other lines (a LAST= line left out)
CW8:    LDN     R8
        BZ      CWW
        LOAD    RC, LASTK
        SEP     R4
        DW      KEYM
        BNF     CW8S
CW8C:   LDA     R8              ; copy the line, its LF too
        BZ      CW8Z
        STR     RF
        INC     RF
        XRI     0AH
        BNZ     CW8C
        BR      CW8
CW8S:   LDA     R8              ; skip the line
        BZ      CW8Z
        XRI     0AH
        BNZ     CW8S
        BR      CW8
CW8Z:   DEC     R8
        BR      CW8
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
