; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; copy.asm - COPY.PRG: COPY from to (a name, or a folder: into it, by the same name).
; A file of any size: a sector at a time, through the kernel's writer (wkeep.inc).
; The name taken already: asked first, and the old file stays whole until the new one is all written.
;   COPY *.TXT DOCS   every file that matches, into the folder DOCS (each named as it goes; one with a name
;                     DOCS has already is not copied - nothing is replaced)
; A copy over 32 KB shows a character turning while it works.
        CPU     1802
        INCL    "ltos.inc"
        INCL    "kapi.inc"
        INCL    "out/ksyms.inc"

        ORG     PRGORG - 6
        DW      START, PEND - START, START
        ORG     PRGORG
START:  LOAD    RD, 032DH       ; built for this kernel? (it uses the kernel's routines directly)
        LDA     RD
        XRI     HIGH(KS_STAMPV)
        LBNZ    OLD
        LDN     RD
        XRI     LOW(KS_STAMPV)
        LBNZ    OLD
        LDN     RF
        LBZ     USE
        SEP     R4
        DW      KS_MNTCHK
        LOAD    RD, LINE0       ; the line as typed, for the plain form
        GHI     RF
        STR     RD
        INC     RD
        GLO     RF
        STR     RD
        SEP     R4
        DW      SRCARG          ; SNM in SDIR (WILD: a pattern)
        LOAD    RD, WILD
        LDN     RD
        LBNZ    CW
; ---- one: COPY A B - asked first if B is taken
        LOAD    RD, LINE0
        LDA     RD
        PHI     RF
        LDN     RD
        PLO     RF
        SEP     R4              ; A found (not there, a folder: said, back to the prompt); RF past its name
        DW      KS_NAMEARG
        SEP     R4
        DW      KS_FOPEN
        SEP     R4
        DW      K_SKIPSP
        LDN     RF
        LBZ     USE
        SEP     R4              ; DNM in DDIR; a folder: into it, by A's name
        DW      DSTARG
        LOAD    RD, ISDIR
        LDN     RD
        LBZ     CO1
        LOAD    RD, SNM
        LBR     CO1A
CO1:    LOAD    RD, DNM
CO1A:   LOAD    RC, CUR
        SEP     R4
        DW      CP11
        LOAD    RD, CUR
        LOAD    RC, KS_FNAME
        SEP     R4
        DW      CP11
        LOAD    RD, DDIR
        LOAD    RC, KS_WDIR
        SEP     R4
        DW      CP2
        LOAD    RD, CUR
        SEP     R4
        DW      KS_FINDN
        LBDF    CO2             ; a new name
        LOAD    RD, KS_DATTR
        LDN     RD
        ANI     10H
        LBNZ    KS_ISDIR
        SEP     R4              ; read-only (PROTECT)? Said, nothing done
        DW      PROTQ
        LBDF    KS_MAINE
        SEP     R4              ; (the question on the screen)
        DW      K_TTYON
        SEP     R4
        DW      KS_PFNAME
        SEP     R4
        DW      K_PIN
        DB      ' is already on the card - replace it? (Y/N) ',0
        SEP     R4
        DW      K_YESNO
        LBNF    K_MAIN
CO2:    SEP     R4              ; "Starting up..." (startup.inc): CPYF rubs it out
        DW      STUP
        SEP     R4
        DW      CPYF
        LBDF    KS_MAINE
        SEP     R4              ; "Saved NAME.EXT, n bytes."
        DW      K_PIN
        DB      'Saved ',0
        LOAD    RD, CUR
        SEP     R4
        DW      KS_PFNAMD
        SEP     R4
        DW      K_PIN
        DB      ', ',0
        LOAD    RD, CSIZE
        SEP     R4
        DW      KS_LD32
        LDI     1
        SEP     R4
        DW      KS_PDEC32
        SEP     R4
        DW      K_PIN
        DB      ' bytes.',0DH,0AH,0
        SEP     R5
; ---- many: COPY *.TXT DOCS
CW:     SEP     R4
        DW      K_SKIPSP
        LDN     RF
        LBZ     USE
        SEP     R4
        DW      DSTARG
        LOAD    RD, ISDIR
        LDN     RD
        LBZ     NOTDIR
        SEP     R4
        DW      SAMED
        LBDF    SAMEDIR
        LOAD    RD, NSKIP       ; NSKIP = the files done (copied or not): the walk starts again each time
        LDI     0
        STR     RD
        LOAD    RD, NDONE
        LDI     0
        STR     RD
        INC     RD
        STR     RD
CW1:    SEP     R4
        DW      MATCHN
        LBDF    CW9
        GHI     RF              ; CUR = its name
        PHI     RD
        GLO     RF
        PLO     RD
        LOAD    RC, CUR
        SEP     R4
        DW      CP11
        LOAD    RD, NSKIP
        LDN     RD
        ADI     1
        STR     RD
        SEP     R4
        DW      PCUR
        SEP     R4              ; (DNEXT left DCLUS / DSIZE)
        DW      KS_FOPEN
        LOAD    RD, DDIR        ; the folder has one by that name: not copied
        LOAD    RC, KS_WDIR
        SEP     R4
        DW      CP2
        LOAD    RD, CUR
        SEP     R4
        DW      KS_FINDN
        LBDF    CW2
        SEP     R4
        DW      K_PIN
        DB      ' - the folder has one already: not copied',0DH,0AH,0
        LBR     CW1
CW2:    LOAD    RD, DDIR
        LOAD    RC, KS_WDIR
        SEP     R4
        DW      CP2
        SEP     R4
        DW      CPYF
        LBDF    KS_MAINE        ; the card is full, or failed: no more
        SEP     R4
        DW      K_PCRLF
        LOAD    RD, NDONE+1
        LDN     RD
        ADI     1
        STR     RD
        DEC     RD
        LDN     RD
        ADCI    0
        STR     RD
        LBR     CW1
CW9:    LOAD    RD, NDONE
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RD
        GHI     RC
        PHI     RD
        SEP     R4
        DW      K_PDEC
        SEP     R4
        DW      K_PIN
        DB      ' copied.',0DH,0AH,0
        SEP     R5
USE:    SEP     R4
        DW      K_PIN
        DB      'COPY from to - copies a file;  COPY *.TXT DOCS - all that match, into a folder',0DH,0AH,0
        SEP     R5
OLD:    SEP     R4
        DW      K_PIN
        DB      'Not for this kernel - install LTOS again.',0DH,0AH,0
        SEP     R5

; ---- CPYF: the file KS_FOPEN opened, copied to the name CUR in the folder WDIR. DF = 0: done, CSIZE = its bytes. DF = 1:
;      not (said why): a file that was there is as it was, a new one is taken away again.
CPYF:   LOAD    RD, KS_WDIR     ; (ROPEN and RCLOSE set WDIR)
        LOAD    RC, TDIR
        SEP     R4
        DW      CP2
        LOAD    RD, TURN        ; over 32 KB: something to see
        LDI     0
        STR     RD
        LOAD    RD, KS_FREM
        LDA     RD
        STR     R2
        LDA     RD
        OR
        LBNZ    CF0
        LDN     RD
        SHL
        LBNF    CF0A
CF0:    LOAD    RD, TURN
        LDI     1
        STR     RD
CF0A:   SEP     R4              ; the line's own > put aside
        DW      WKEEP
        LOAD    RD, CUR
        SEP     R4
        DW      WOPEN
        LBDF    CF8
CF1:    LOAD    RF, KS_OBUF     ; straight into the writer's buffer
        SEP     R4
        DW      FREADX
        LBDF    CF4
        GHI     RC
        XRI     2
        LBNZ    CF3
        SEP     R4
        DW      WSECT
        LBDF    CF6
        SEP     R4
        DW      SPIN
        LBR     CF1
CF3:    LOAD    RD, KS_RPTR     ; the last part of a sector: RCLOSE writes it
        GHI     RC
        ADI     HIGH(KS_OBUF)
        STR     RD
        INC     RD
        GLO     RC
        STR     RD
        LBR     CF6
CF4:    LBZ     CF6             ; the end (D = 2: it could not be read)
        LOAD    RD, KS_RERR
        LDI     3
        STR     RD
CF6:    SEP     R4
        DW      SPINE
        SEP     R4
        DW      KS_RCLOSE
        LOAD    RD, KS_RERR
        LDN     RD
        LBZ     CF7
        LOAD    RD, KS_RNEWF    ; a new file: its entry was made at the start - out again
        LDN     RD
        LBZ     CF8
        LOAD    RD, TDIR
        LOAD    RC, KS_WDIR
        SEP     R4
        DW      CP2
        LOAD    RD, CUR
        SEP     R4
        DW      KS_FINDN
        LBDF    CF8
        SEP     R4
        DW      KS_DELENT
CF8:    SEP     R4
        DW      WBACK
        SEP     R4              ; ... and rubbed out
        DW      STUPE
        SEP     R4
        DW      K_PIN
        DB      'Not copied.',0DH,0AH,0
        LDI     1
        SHR
        SEP     R5
CF7:    LOAD    RD, KS_RSIZE
        LOAD    RC, CSIZE
        SEP     R4
        DW      CP2
        INC     RD
        INC     RC
        SEP     R4
        DW      CP2
        SEP     R4
        DW      WBACK
        SEP     R4              ; ... and rubbed out
        DW      STUPE
        LDI     0
        SHR
        SEP     R5

        INCL    "spintty.inc"
        INCL    "startup.inc"
        INCL    "wkeep.inc"
        INCL    "wild.inc"
        INCL    "protq.inc"
LINE0:  DS      2
CSIZE:  DS      4
TDIR:   DS      2
TURN:   DS      1
PEND:
        END
