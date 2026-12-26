; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; snap.asm - SNAP.PRG: versions of a document in /DOCS, saved and put back (Craig 2026-12-22).
;   SNAP MYDOC.TXT         saves it as its next version
;   SNAP -l MYDOC.TXT      its versions: number, date and time, bytes
;   SNAP -l                every document that has versions: how many, the latest
;   SNAP -r MYDOC.TXT 2    puts version 2 back in /DOCS (no number: the latest). The document there now is saved as
;                          a new version first, so nothing is lost.
; The versions of /DOCS/MYDOC.TXT are ordinary files, /DOCS/SNAPS/MYDOC.TXT/001.TXT, 002.TXT ... (a folder for each
; document: A.TXT and A.RF stay apart; TYPE, DIFF and RM work on them). The folders are made when needed. A name typed
; alone is looked for in /DOCS whatever the current folder; a path must lead to /DOCS itself.
; A copy goes a sector at a time (KS_FREAD to DATBUF, then OBUF and the kernel's writer for >, redir.asm), so any size
; will do, and a document being replaced stays whole until the new one is all written.
        CPU     1802
        INCL    "ltos.inc"
        INCL    "kapi.inc"
        INCL    "out/ksyms.inc"

TAB     EQU     4800H           ; -l: 8 bytes a version (time, date, size with bit 7 set: there), number x 8; or the
TABE    EQU     TAB+8000        ;  documents' names, 11 bytes each (TABE is below PTOP)

        ORG     PRGORG - 6
        DW      PRGORG, PEND - PRGORG, START
        ORG     PRGORG
        DB      'VER:1.0',0
START:  SEP     R4              ; the output held back until there is some (hold.inc)
        DW      HOLDO
        LOAD    RD, 032DH       ; built for this kernel? (it uses the kernel's routines directly)
        LDA     RD
        XRI     HIGH(KS_STAMPV)
        LBNZ    OLD
        LDN     RD
        XRI     LOW(KS_STAMPV)
        LBNZ    OLD
        SEP     R4
        DW      KS_MNTCHK
        LOAD    RD, OPT         ; OPT RNUM(2): 0
        LDI     0
        STR     RD
        INC     RD
        STR     RD
        INC     RD
        STR     RD
        SEP     R4
        DW      K_SKIPSP
        LDN     RF
        LBZ     USE
        XRI     '-'
        LBNZ    AR2
        INC     RF              ; -l or -r, then a space or the end
        LDA     RF
        ANI     0DFH
        PLO     RB
        LOAD    RD, OPT
        GLO     RB
        STR     RD
        XRI     'L'
        LBZ     AR1
        XRI     'L' XOR 'R'
        LBNZ    USE
AR1:    LDN     RF
        LBZ     AR1A
        XRI     ' '
        LBNZ    USE
AR1A:   SEP     R4
        DW      K_SKIPSP
        LDN     RF
        LBNZ    AR2
        LOAD    RD, OPT         ; no name: SNAP -l
        LDN     RD
        XRI     'L'
        LBNZ    USE
        LBR     LISTA
AR2:    LOAD    RD, DOCN        ; the document's name (not a name, or no such folder: said, back to the prompt)
        SEP     R4
        DW      KS_NAMEP
        LOAD    RD, DOCN
        LDN     RD
        XRI     '.'
        LBZ     KS_BADNAME
        LOAD    RD, KS_WDIR     ; the folder a path led to
        LOAD    RC, ARGDIR
        SEP     R4
        DW      CP2
        SEP     R4
        DW      K_SKIPSP
        LDN     RF
        LBZ     AR4
        LOAD    RD, OPT         ; -r: a number may follow
        LDN     RD
        XRI     'R'
        LBNZ    USE
        SEP     R4
        DW      NUMARG
        LBDF    USE
        GHI     RD
        PHI     R9
        GLO     RD
        PLO     R9
        STR     R2              ; (0: no such version, and not "the latest")
        GHI     R9
        OR
        LBZ     USE
        LOAD    RD, RNUM
        GHI     R9
        STR     RD
        INC     RD
        GLO     R9
        STR     RD
        SEP     R4
        DW      K_SKIPSP
        LDN     RF
        LBNZ    USE
AR4:    SEP     R4
        DW      FDOCS           ; DOCSCL = /DOCS
        LOAD    RD, KS_PPSL     ; a path typed: it must be /DOCS
        LDN     RD
        LBZ     AR5
        LOAD    RD, ARGDIR
        LOAD    RC, DOCSCL
        LDA     RD
        STR     R2
        LDA     RC
        XOR
        LBNZ    NOTD
        LDN     RD
        STR     R2
        LDN     RC
        XOR
        LBNZ    NOTD
AR5:    LOAD    RD, OPT
        LDN     RD
        XRI     'L'
        LBZ     LISTD
        LOAD    RD, HOLDV       ; (K_RDIR, held back: hold.inc) SNAP uses the kernel's one writer itself
        LDN     RD
        LBNZ    BUSY
        LOAD    RD, OPT
        LDN     RD
        LBNZ    REST

; ---- SNAP name
        SEP     R4
        DW      FDOC            ; it must be there, and be a file
        LBDF    NODOC
        SEP     R4
        DW      SAVEV
        LBDF    FAIL
        SEP     R5

; ---- SNAP -r name [n]
REST:   SEP     R4
        DW      FVERS           ; VERCL = its versions' folder (none: said)
        LBDF    NOVERS
        SEP     R4
        DW      SCAN
        LOAD    RD, VMAX
        LDA     RD
        STR     R2
        LDN     RD
        OR
        LBZ     NOVERS
        LOAD    RD, RNUM        ; no number: the latest
        LDA     RD
        STR     R2
        LDN     RD
        OR
        LBNZ    RS1
        LOAD    RD, VMAX
        LOAD    RC, RNUM
        SEP     R4
        DW      CP2
RS1:    SEP     R4
        DW      FVER            ; version RNUM
        LBDF    NOVER
        LOAD    RD, KS_DTIME    ; its date, for the question
        LOAD    RC, VWHEN
        LDI     4
        SEP     R4
        DW      CPN
        SEP     R4
        DW      FDOC            ; the document as it is now
        LBDF    RS2             ; not there: nothing to ask, nothing to keep
        SEP     R4
        DW      PROTQ           ; protected: said
        LBDF    FAIL
        LOAD    RD, VWHEN
        LOAD    RC, KS_DTIME
        LDI     4
        SEP     R4
        DW      CPN
        SEP     R4
        DW      K_PIN
        DB      'Put version ',0
        SEP     R4
        DW      PRNUM
        SEP     R4
        DW      K_PIN
        DB      ' (',0
        SEP     R4
        DW      PDATE
        SEP     R4
        DW      K_PIN
        DB      ') back as /DOCS/',0
        SEP     R4
        DW      PDOC
        SEP     R4
        DW      K_PIN
        DB      '?',0DH,0AH,'The one there now is saved first. (Y/N) ',0
        SEP     R4
        DW      K_YESNO
        LBNF    NOCH
        SEP     R4
        DW      FDOC
        LBDF    FAIL
        SEP     R4
        DW      SAVEV
        LBDF    FAIL
RS2:    SEP     R4
        DW      FVER
        LBDF    NOVER
        LOAD    RD, DOCSCL      ; the version to /DOCS/name
        LOAD    RC, DCL
        SEP     R4
        DW      CP2
        LOAD    RD, DOCN
        LOAD    RC, DNM
        SEP     R4
        DW      CP11
        SEP     R4
        DW      CPYF
        LBDF    FAIL
        SEP     R4
        DW      K_PIN
        DB      'Version ',0
        SEP     R4
        DW      PRNUM
        SEP     R4
        DW      K_PIN
        DB      ' is back as /DOCS/',0
        SEP     R4
        DW      PDOC
        LBR     DOT

; ---- SNAP -l name
LISTD:  SEP     R4
        DW      FVERS
        LBDF    NOVERS
        LOAD    RD, TAB         ; no records yet (bit 7 of each size)
LD1:    LDI     0
        STR     RD
        INC     RD
        GHI     RD
        XRI     HIGH(TABE+0FFH)
        LBNZ    LD1
        LOAD    RD, TABF
        LDI     1
        STR     RD
        SEP     R4
        DW      SCAN
        LOAD    RD, VMAX
        LDA     RD
        STR     R2
        LDN     RD
        OR
        LBZ     NOVERS
        SEP     R4              ; the output from here on: where the line said (hold.inc)
        DW      GOUTO
        SEP     R4
        DW      PDOC
        SEP     R4
        DW      K_PIN
        DB      ' - its versions:',0DH,0AH,0
        LOAD    RD, VN          ; 1 .. VMAX, those there
        LDI     0
        STR     RD
        INC     RD
        LDI     1
        STR     RD
LD2:    LOAD    RD, VN
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        SEP     R4
        DW      RECA            ; RD = its record
        INC     RD
        INC     RD
        INC     RD
        INC     RD
        LDN     RD
        SHL
        LBNF    LD3             ; none of that number
        DEC     RD
        DEC     RD
        DEC     RD
        DEC     RD
        LOAD    RC, KS_DTIME
        LDI     4
        SEP     R4
        DW      CPN
        LOAD    RC, KS_DSIZE
        LDI     4
        SEP     R4
        DW      CPN
        LOAD    RD, KS_DSIZE
        LDN     RD
        ANI     7FH
        STR     RD
        LOAD    RD, VN
        SEP     R4
        DW      PN4
        SEP     R4
        DW      PDS
LD3:    LOAD    RD, VN          ; the next number, to VMAX
        LOAD    RC, VMAX
        LDA     RD
        STR     R2
        LDA     RC
        XOR
        LBNZ    LD4
        LDN     RD
        STR     R2
        LDN     RC
        XOR
        LBZ     LD9
LD4:    LOAD    RD, VN+1
        SEP     R4
        DW      INC2
        LBR     LD2
LD9:    SEP     R5

; ---- SNAP -l: the folders in SNAPS gathered first (a scan of one ends the walk), then a line for each
LISTA:  SEP     R4
        DW      FDOCS
        SEP     R4
        DW      FSNAPS
        LBDF    LNONE
        SEP     R4
        DW      PATALL
        SEP     R4
        DW      KS_DOPEN
        LOAD    RD, LPTR
        LDI     HIGH(TAB)
        STR     RD
        INC     RD
        LDI     LOW(TAB)
        STR     RD
LA1:    SEP     R4
        DW      KS_DNEXT
        LBDF    LA2
        LOAD    RD, KS_DATTR
        LDN     RD
        ANI     10H
        LBZ     LA1
        LDN     RF              ; ('.' and '..')
        XRI     '.'
        LBZ     LA1
        LOAD    RD, LPTR
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        GHI     RC              ; (room for 700: then no more are shown)
        XRI     HIGH(TABE)
        LBZ     LA2
        GHI     RF
        PHI     RD
        GLO     RF
        PLO     RD
        SEP     R4
        DW      CP11
        LOAD    RD, LPTR
        GHI     RC
        STR     RD
        INC     RD
        GLO     RC
        STR     RD
        LBR     LA1
LA2:    LOAD    RD, LPTR        ; a 0 ends them
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        LDI     0
        STR     RC
        LOAD    RD, HEADF       ; the heading once there is a line to go under it
        LDI     0
        STR     RD
        LOAD    RD, LPTR
        LDI     HIGH(TAB)
        STR     RD
        INC     RD
        LDI     LOW(TAB)
        STR     RD
LA3:    LOAD    RD, LPTR
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        LDN     RC
        LBZ     LA9
        GHI     RC              ; DOCN = the next one
        PHI     RD
        GLO     RC
        PLO     RD
        LOAD    RC, DOCN
        SEP     R4
        DW      CP11
        GHI     RD
        PHI     RC
        GLO     RD
        PLO     RC
        LOAD    RD, LPTR
        GHI     RC
        STR     RD
        INC     RD
        GLO     RC
        STR     RD
        SEP     R4
        DW      FVERS
        LBDF    LA3
        SEP     R4
        DW      SCAN
        LOAD    RD, NVER
        LDA     RD
        STR     R2
        LDN     RD
        OR
        LBZ     LA3             ; an empty folder
        LOAD    RD, HEADF
        LDN     RD
        LBNZ    LA4
        LDI     1
        STR     RD
        SEP     R4              ; the output from here on: where the line said (hold.inc)
        DW      GOUTO
        SEP     R4
        DW      K_PIN
        DB      'Document      Versions  The latest            Bytes',0DH,0AH,0
LA4:    SEP     R4
        DW      PDOC
        LOAD    RD, DOCN        ; RB.0 = the name's length, dot and all
        LDI     0
        PLO     RB
        LDI     11
        PLO     RC
LA5:    LDA     RD
        XRI     ' '
        LBZ     LA6
        INC     RB
LA6:    DEC     RC
        GLO     RC
        LBNZ    LA5
        LOAD    RD, DOCN+8
        LDN     RD
        XRI     ' '
        LBZ     LA7
        INC     RB
LA7:    LDI     ' '
        SEP     R4
        DW      K_OUT
        INC     RB
        GLO     RB
        XRI     18              ; (4 of the number's 8 columns are PN4's)
        LBNZ    LA7
        LOAD    RD, NVER
        SEP     R4
        DW      PN4
        LOAD    RD, LREC        ; the latest one's date, time and size
        LOAD    RC, KS_DTIME
        LDI     4
        SEP     R4
        DW      CPN
        INC     RD              ; (past its cluster)
        INC     RD
        LOAD    RC, KS_DSIZE
        LDI     4
        SEP     R4
        DW      CPN
        SEP     R4
        DW      PDS
        LBR     LA3
LA9:    LOAD    RD, HEADF
        LDN     RD
        LBZ     LNONE
        SEP     R5
LNONE:  SEP     R4              ; an answer, not a failure: the file emptied (GOUTO), this on the screen
        DW      GOUTO
        SEP     R4
        DW      K_TTYON
        SEP     R4
        DW      K_PIN
        DB      'No versions yet. To save one: SNAP MYDOC.TXT',0DH,0AH,0
        LBR     FAIL

; ---- SAVEV: the document (DOCN, in /DOCS) as its next version: DF = 0, and said. DF = 1: not saved (said why).
SAVEV:  LOAD    RD, DOCSCL      ; /DOCS/SNAPS, made if it is not there
        LOAD    RC, KS_WDIR
        SEP     R4
        DW      CP2
        LOAD    RD, SNAPN
        SEP     R4
        DW      GETF
        LOAD    RD, KS_WDIR     ; the document's folder in it, the same
        GHI     RC
        STR     RD
        INC     RD
        GLO     RC
        STR     RD
        LOAD    RD, DOCN
        SEP     R4
        DW      GETF
        LOAD    RD, VERCL
        GHI     RC
        STR     RD
        INC     RD
        GLO     RC
        STR     RD
        SEP     R4
        DW      SCAN            ; the next number
        LOAD    RD, VMAX
        LOAD    RC, VN
        SEP     R4
        DW      CP2
        LOAD    RD, VN+1
        SEP     R4
        DW      INC2
        LOAD    RD, VN          ; 1,000: no more
        LDA     RD
        PHI     RC
        LDN     RD
        SMI     LOW(1000)
        GHI     RC
        SMBI    HIGH(1000)
        LBDF    SV8
        SEP     R4
        DW      VNAME           ; DNM = 003.TXT
        LOAD    RD, VERCL
        LOAD    RC, DCL
        SEP     R4
        DW      CP2
        SEP     R4
        DW      FDOC
        LBDF    SV9
        SEP     R4
        DW      CPYF
        LBDF    SV7
        SEP     R4
        DW      PDOC
        SEP     R4
        DW      K_PIN
        DB      ' saved as version ',0
        LOAD    RD, VN
        SEP     R4
        DW      PN
        SEP     R4
        DW      K_PIN
        DB      '.',0DH,0AH,0
        LDI     0
        SHR
        SEP     R5
SV7:    SEP     R4
        DW      K_PIN
        DB      'No version was saved.',0DH,0AH,0
SV9:    LDI     1
        SHR
        SEP     R5
SV8:    SEP     R4
        DW      K_PIN
        DB      'It has a version 999, the last there can be: remove some with RM.',0DH,0AH,0
        LBR     SV9

; GETF: RC = the folder named by the 11 bytes at RD, in WDIR; made if it is not there. A file of that name: said,
; back to the prompt.
GETF:   LOAD    RC, KS_FNAME
        SEP     R4
        DW      CP11
        LOAD    RD, KS_FNAME
        SEP     R4
        DW      KS_FINDN
        LBDF    GF2
        LOAD    RD, KS_DATTR
        LDN     RD
        ANI     10H
        LBZ     GF3
        LOAD    RD, KS_DCLUS
        LBR     GF4
GF2:    SEP     R4
        DW      MK1             ; (a failure: said, back to the prompt)
        LOAD    RD, KS_MKCL
GF4:    LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        SEP     R5
GF3:    SEP     R4
        DW      KS_PFNAME
        SEP     R4
        DW      K_PIN
        DB      ' in the way: SNAP needs a folder of that name in /DOCS/SNAPS or /DOCS.',0DH,0AH,0
        LBR     FAIL

; CPYF: the file KS_FINDN just gave, copied to the name DNM in the folder DCL. DF = 1: it failed (said why): a file
; that was there is as it was, a new one is taken away again.
CPYF:   SEP     R4
        DW      KS_FOPEN
        LOAD    RD, DCL
        LOAD    RC, KS_WDIR
        SEP     R4
        DW      CP2
        LOAD    RD, DNM
        LOAD    RC, KS_RNAME
        SEP     R4
        DW      CP11
        LOAD    RD, KS_RAPP
        LDI     0
        STR     RD
        SEP     R4
        DW      KS_ROPEN
        LBDF    CF9
        LOAD    RD, KS_RISF     ; the writer is ours: nothing may be printed until RCLOSE
        LDI     1
        STR     RD
        LOAD    RD, K_RDIR
        LDI     1
        STR     RD
CF1:    SEP     R4
        DW      KS_FREAD        ; RC = the bytes, in DATBUF
        LBDF    CF5
        LOAD    RF, KS_DATBUF
        LOAD    RD, KS_OBUF
        LDI     0               ; 256 x 2
        PLO     RB
CF2:    LDA     RF
        STR     RD
        INC     RD
        LDA     RF
        STR     RD
        INC     RD
        DEC     RB
        GLO     RB
        LBNZ    CF2
        GHI     RC
        XRI     HIGH(512)
        LBNZ    CF3
        SEP     R4
        DW      KS_RFLUSH
        LOAD    RD, KS_RERR
        LDN     RD
        LBNZ    CF6
        LBR     CF1
CF3:    LOAD    RD, KS_RPTR     ; the last part of a sector: RCLOSE writes it
        GHI     RC
        ADI     HIGH(KS_OBUF)
        STR     RD
        INC     RD
        GLO     RC
        STR     RD
        LBR     CF6
CF5:    LBZ     CF6             ; the end (D = 2: it could not be read)
        LOAD    RD, KS_RERR
        LDI     3
        STR     RD
CF6:    SEP     R4
        DW      KS_RCLOSE
        LOAD    RD, KS_RERR
        LDN     RD
        LBZ     CF8
        LOAD    RD, KS_RNEWF    ; a new file: its entry was made at the start - out again
        LDN     RD
        LBZ     CF9
        LOAD    RD, DCL
        LOAD    RC, KS_WDIR
        SEP     R4
        DW      CP2
        LOAD    RD, DNM
        SEP     R4
        DW      KS_FINDN
        LBDF    CF9
        SEP     R4
        DW      KS_DELENT
CF9:    LDI     1
        LSKP
CF8:    LDI     0
        SHR
        SEP     R5

; FDOCS: DOCSCL = the folder /DOCS (none: said, back to the prompt).  FSNAPS: WDIR = /DOCS/SNAPS (DF = 1: none)
FDOCS:  LOAD    RD, KS_WDIR
        LDI     0
        STR     RD
        INC     RD
        STR     RD
        LOAD    RD, DOCSN
        SEP     R4
        DW      KS_FOLDIN
        LBDF    NODIR
        LOAD    RD, KS_WDIR
        LOAD    RC, DOCSCL
        LBR     CP2
FSNAPS: LOAD    RD, DOCSCL
        LOAD    RC, KS_WDIR
        SEP     R4
        DW      CP2
        LOAD    RD, SNAPN
        LBR     KS_FOLDIN
; FVERS: VERCL = the folder of DOCN's versions; DF = 1: there is none
FVERS:  SEP     R4
        DW      FSNAPS
        LBDF    FV9
        LOAD    RD, DOCN
        SEP     R4
        DW      KS_FOLDIN
        LBDF    FV9
        LOAD    RD, KS_WDIR
        LOAD    RC, VERCL
        SEP     R4
        DW      CP2
        LDI     0
        SHR
FV9:    SEP     R5
; FDOC: the document found, as KS_FINDN does (WDIR = /DOCS); DF = 1: not there. A folder: said, back to the prompt.
FDOC:   LOAD    RD, DOCSCL
        LOAD    RC, KS_WDIR
        SEP     R4
        DW      CP2
        LOAD    RD, DOCN
        SEP     R4
        DW      KS_FINDN
        LBDF    FV9
        LOAD    RD, KS_DATTR
        LDN     RD
        ANI     10H
        LBNZ    ISDIR
        LDI     0
        SHR
        SEP     R5
; FVER: version RNUM found, as KS_FINDN does; DF = 1: not there
FVER:   LOAD    RD, RNUM        ; over 999: none
        LDA     RD
        PHI     RC
        LDN     RD
        SMI     LOW(1000)
        GHI     RC
        SMBI    HIGH(1000)
        LBDF    FV9
        LOAD    RD, RNUM
        LOAD    RC, VN
        SEP     R4
        DW      CP2
        SEP     R4
        DW      VNAME
        LOAD    RD, VERCL
        LOAD    RC, KS_WDIR
        SEP     R4
        DW      CP2
        LOAD    RD, DNM
        LBR     KS_FINDN

; VNAME: DNM = version VN's name: three digits, DOCN's extension
VNAME:  LOAD    RD, DOCN
        LOAD    RC, DNM
        SEP     R4
        DW      CP11
        LOAD    RC, DNM+3
        LDI     5
        PLO     RB
VA1:    LDI     ' '
        STR     RC
        INC     RC
        DEC     RB
        GLO     RB
        LBNZ    VA1
        LOAD    RD, VN
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        LOAD    RD, DNM
        LDI     '0'
        PLO     RB
VA2:    GLO     RC              ; the hundreds
        SMI     100
        PLO     RE
        GHI     RC
        SMBI    0
        LBNF    VA3
        PHI     RC
        GLO     RE
        PLO     RC
        INC     RB
        LBR     VA2
VA3:    GLO     RB
        STR     RD
        INC     RD
        LDI     '0'
        PLO     RB
VA4:    GLO     RC              ; the tens
        SMI     10
        LBNF    VA5
        PLO     RC
        INC     RB
        LBR     VA4
VA5:    GLO     RB
        STR     RD
        INC     RD
        GLO     RC
        ADI     '0'
        STR     RD
        SEP     R5

; SCAN: the versions in the folder VERCL (nnn.EXT, EXT as DOCN's): NVER of them, VMAX the highest number (0: none),
; LREC its time, date, cluster and size. TABF = 1: a record for each at TAB too.
SCAN:   LOAD    RD, NVER        ; NVER VMAX: 0
        LDI     4
        PLO     RB
SC0:    LDI     0
        STR     RD
        INC     RD
        DEC     RB
        GLO     RB
        LBNZ    SC0
        LOAD    RD, VERCL
        LOAD    RC, KS_WDIR
        SEP     R4
        DW      CP2
        SEP     R4
        DW      PATALL
        LOAD    RD, DOCN+8      ; (the pattern: any name, DOCN's extension)
        LOAD    RC, KS_PAT+8
        LDI     3
        SEP     R4
        DW      CPN
        SEP     R4
        DW      KS_DOPEN
SC1:    SEP     R4
        DW      KS_DNEXT
        LBDF    SC9
        LOAD    RD, KS_DATTR
        LDN     RD
        ANI     10H
        LBNZ    SC1
        GHI     RF              ; three digits, then a space
        PHI     RD
        GLO     RF
        PLO     RD
        LOAD    RC, NBUF
        LDI     3
        SEP     R4
        DW      CPN
        LDI     0
        STR     RC
        LDN     RD
        XRI     ' '
        LBNZ    SC1
        LOAD    RF, NBUF
        SEP     R4
        DW      NUMARG          ; RD = it
        LBDF    SC1
        LDN     RF
        LBNZ    SC1
        GHI     RD
        PHI     RC
        GLO     RD
        PLO     RC
        STR     R2
        GHI     RC
        OR
        LBZ     SC1             ; (000)
        LOAD    RD, NVER+1
        SEP     R4
        DW      INC2
        LOAD    RD, TABF
        LDN     RD
        LBZ     SC3
        GHI     RC              ; its record
        STXD
        GLO     RC
        STXD
        SEP     R4
        DW      RECA
        GHI     RD
        PHI     RC
        GLO     RD
        PLO     RC
        LOAD    RD, KS_DTIME
        LDI     4
        SEP     R4
        DW      CPN
        LOAD    RD, KS_DSIZE
        LDI     4
        SEP     R4
        DW      CPN
        DEC     RC
        DEC     RC
        DEC     RC
        DEC     RC
        LDN     RC
        ORI     80H
        STR     RC
        IRX
        LDXA
        PLO     RC
        LDX
        PHI     RC
SC3:    LOAD    RD, VMAX+1      ; the highest so far? (VMAX - it borrows)
        GLO     RC
        STR     R2
        LDN     RD
        SM
        DEC     RD
        GHI     RC
        STR     R2
        LDN     RD
        SMB
        LBDF    SC1
        GHI     RC
        STR     RD
        INC     RD
        GLO     RC
        STR     RD
        LOAD    RD, KS_DTIME    ; DTIME DDATE DCLUS, DSIZE
        LOAD    RC, LREC
        LDI     6
        SEP     R4
        DW      CPN
        LOAD    RD, KS_DSIZE
        LDI     4
        SEP     R4
        DW      CPN
        LBR     SC1
SC9:    SEP     R5

; RECA: RD = TAB + 8 x RC
RECA:   LDI     3
        PLO     RB
RA1:    GLO     RC
        SHL
        PLO     RC
        GHI     RC
        SHLC
        PHI     RC
        DEC     RB
        GLO     RB
        LBNZ    RA1
        GLO     RC
        ADI     LOW(TAB)
        PLO     RD
        GHI     RC
        ADCI    HIGH(TAB)
        PHI     RD
        SEP     R5
; PATALL: DNEXT's pattern: every name
PATALL: LOAD    RC, KS_PAT
        LDI     11
        PLO     RB
PT1:    LDI     '?'
        STR     RC
        INC     RC
        DEC     RB
        GLO     RB
        LBNZ    PT1
        SEP     R5
; CP2, CP11, CPN: 2, 11 or D bytes from RD to RC; both move on. DF kept.
CP2:    LDI     2
        LSKP
CP11:   LDI     11
CPN:    PLO     RB
CN1:    LDA     RD
        STR     RC
        INC     RC
        DEC     RB
        GLO     RB
        LBNZ    CN1
        SEP     R5
; INC2: the two bytes ending at RD + 1
INC2:   LDN     RD
        ADI     1
        STR     RD
        DEC     RD
        LDN     RD
        ADCI    0
        STR     RD
        SEP     R5

; PRNUM: RNUM.  PN: the number at RD.  PN4: the same, in 4 columns (to 999).  PDOC: the document's name
PRNUM:  LOAD    RD, RNUM
PN:     LDA     RD
        PHI     RC
        LDN     RD
        PLO     RD
        GHI     RC
        PHI     RD
        LBR     K_PDEC
PN4:    LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        LDI     ' '
        SEP     R4
        DW      K_OUT
        GHI     RC
        LBNZ    P43
        GLO     RC
        SMI     100
        LBDF    P43
        LDI     ' '
        SEP     R4
        DW      K_OUT
        GLO     RC
        SMI     10
        LBDF    P43
        LDI     ' '
        SEP     R4
        DW      K_OUT
P43:    GHI     RC
        PHI     RD
        GLO     RC
        PLO     RD
        LBR     K_PDEC
PDOC:   LOAD    RD, DOCN
        LBR     KS_PFNAMD
; PDS: two spaces, the date and time, the size in 11 columns, a new line
PDS:    SEP     R4
        DW      K_PIN
        DB      '  ',0
        SEP     R4
        DW      PDATE
        LOAD    RD, KS_DSIZE
        SEP     R4
        DW      KS_LD32
        LDI     11
        SEP     R4
        DW      KS_PDEC32
        LBR     K_PCRLF
; PDATE: KS_DDATE, KS_DTIME as yyyy-mm-dd hh:mm (as DIR's)
PDATE:  LOAD    RD, KS_DDATE
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        GHI     RC              ; year = 1980 + date >> 9
        SHR
        ADI     LOW(1980)
        PLO     RD
        LDI     HIGH(1980)
        ADCI    0
        PHI     RD
        SEP     R4
        DW      K_PDEC
        LDI     '-'
        SEP     R4
        DW      K_OUT
        GHI     RC              ; month = date >> 5 & 15
        SHR
        GLO     RC
        SHRC
        SHR
        SHR
        SHR
        SHR
        ANI     0FH
        SEP     R4
        DW      P2D
        LDI     '-'
        SEP     R4
        DW      K_OUT
        GLO     RC              ; day = date & 31
        ANI     1FH
        SEP     R4
        DW      P2D
        LDI     ' '
        SEP     R4
        DW      K_OUT
        LOAD    RD, KS_DTIME
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        GHI     RC              ; hour = time >> 11
        SHR
        SHR
        SHR
        SEP     R4
        DW      P2D
        LDI     ':'
        SEP     R4
        DW      K_OUT
        GLO     RC              ; minute = (hi & 7) << 3 | lo >> 5
        SHR
        SHR
        SHR
        SHR
        SHR
        STR     R2
        GHI     RC
        ANI     07H
        SHL
        SHL
        SHL
        OR
        LBR     P2D

; ---- the messages; $? = 1
USE:    SEP     R4
        DW      K_PIN
        DB      'SNAP name          saves a version of a document in /DOCS',0DH,0AH
        DB      'SNAP -l [name]     lists its versions (no name: every document with versions)',0DH,0AH
        DB      'SNAP -r name [n]   puts version n back (no n: the latest)',0DH,0AH,0
        LBR     FAIL
OLD:    SEP     R4
        DW      K_PIN
        DB      'Not for this kernel - install LTOS again.',0DH,0AH,0
        LBR     FAIL
BUSY:   SEP     R4
        DW      K_TTYON
        SEP     R4
        DW      K_PIN
        DB      'SNAP writes files itself: only SNAP -l can be used with >.',0DH,0AH,0
        LBR     FAIL
NODIR:  SEP     R4
        DW      K_PIN
        DB      'There is no /DOCS folder. To make it: MKDIR /DOCS',0DH,0AH,0
        LBR     FAIL
NOTD:   SEP     R4
        DW      PDOC
        SEP     R4
        DW      K_PIN
        DB      ': SNAP keeps versions only of documents in /DOCS itself.',0DH,0AH,0
        LBR     FAIL
NODOC:  SEP     R4
        DW      K_PIN
        DB      'There is no /DOCS/',0
        SEP     R4
        DW      PDOC
        LBR     DOTF
ISDIR:  SEP     R4
        DW      PDOC
        SEP     R4
        DW      K_PIN
        DB      ' is a folder.',0DH,0AH,0
        LBR     FAIL
NOVERS: SEP     R4
        DW      K_PIN
        DB      'No versions of ',0
        SEP     R4
        DW      PDOC
DOTF:   SEP     R4
        DW      K_PIN
        DB      '.',0DH,0AH,0
        LBR     FAIL
NOVER:  SEP     R4
        DW      PDOC
        SEP     R4
        DW      K_PIN
        DB      ' has no version ',0
        SEP     R4
        DW      PRNUM
        LBR     DOTF
NOCH:   SEP     R4
        DW      K_PIN
        DB      'Nothing changed.',0DH,0AH,0
FAIL:   LOAD    RD, K_STAT
        LDI     1
        STR     RD
        LBR     K_MAIN          ; (from any depth)
DOT:    SEP     R4
        DW      K_PIN
        DB      '.',0DH,0AH,0
        SEP     R5

        INCL    "mkfold.inc"
        INCL    "protq.inc"
        INCL    "p2d.inc"
        INCL    "numarg.inc"

DOCSN:  DB      'DOCS       '
SNAPN:  DB      'SNAPS      '
TABF:   DB      0
        INCL    "hold.inc"
PEND:
OPT:    DS      1               ; 0 save, 'L', 'R'
RNUM:   DS      2               ; -r: the version (0: the latest). It follows OPT
DOCN:   DS      11              ; the document's name
ARGDIR: DS      2               ; the folder typed with it
DOCSCL: DS      2               ; /DOCS's cluster
VERCL:  DS      2               ; its versions' folder's
DCL:    DS      2               ; CPYF: to this folder ...
DNM:    DS      11              ; ... under this name
VN:     DS      2
NVER:   DS      2               ; SCAN: how many
VMAX:   DS      2               ; the highest (follows NVER)
LREC:   DS      10              ; its DTIME DDATE DCLUS DSIZE
VWHEN:  DS      4
NBUF:   DS      4
LPTR:   DS      2
HEADF:  DS      1
SNEND:
        END
