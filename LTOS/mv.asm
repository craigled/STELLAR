; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; mv.asm - MV.PRG: MV from to - a file or a folder to another folder, and / or a new name.
;   MV A.TXT DOCS        into DOCS (a folder there), keeping its name
;   MV A.TXT DOCS/B.TXT  into DOCS as B.TXT        MV DOCS/B.TXT ..   up a level
;   (a file there already: asked, Y replaces it; not a folder, or a protected file)
;   MV *.STL GAMES       every file that matches, into the folder GAMES (each named as it goes; one with a
;                        name GAMES has already is left where it is)
; The entry moves; the data stays where it is. A folder moved: its '..' entry points at its new folder. A folder
; cannot go into itself or a folder inside it. The new entry is written first, then the old one goes.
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
        SEP     R4
        DW      KS_MNTCHK
        LDN     RF
        LBZ     USE
        SEP     R4
        DW      SRCARG          ; SNM in SDIR (WILD: a pattern)
        SEP     R4
        DW      K_SKIPSP
        LDN     RF
        LBZ     USE
        SEP     R4
        DW      DSTARG          ; DNM in DDIR (ISDIR: DDIR is the folder named)
        LOAD    RD, WILD
        LDN     RD
        LBNZ    MW
; ---- one: MV A B
        LOAD    RD, ISDIR       ; into a folder: the same name
        LDN     RD
        LBZ     M1
        LOAD    RD, SNM
        LOAD    RC, DNM
        SEP     R4
        DW      CP11
M1:     LOAD    RD, SNM
        LOAD    RC, SNM1
        SEP     R4
        DW      CP11
        SEP     R4
        DW      MOVE1
        LBNF    DONE
        XRI     3
        LBZ     NOF
        XRI     3 XOR 1
        LBZ     TAKEN
        XRI     1 XOR 2
        LBZ     INTO
        XRI     2 XOR 6
        LBNZ    KS_CARDF
        LOAD    RD, SNM         ; "NAME is protected ..."
        LOAD    RC, KS_FNAME
        SEP     R4
        DW      CP11
        SEP     R4
        DW      KS_PFNAME
        LBR     PRTM
NOF:    LOAD    RD, SNM         ; (the kernel's "There is no file" prints FNAME)
        LOAD    RC, KS_FNAME
        SEP     R4
        DW      CP11
        LBR     KS_NOFILE
; the new name is taken (MOVE1 has found it: RF -> its entry): a file over a file is asked about, as COPY does; a folder,
; or the file itself (MV A.TXT A.TXT), is refused. MOVE1 has checked the file to move first, so nothing is deleted
; for a move that cannot be.
TAKEN:  LOAD    RD, KS_DATTR    ; a folder has the name, or a folder is moved
        LDN     RD
        STR     R2
        LOAD    RD, ENT+11
        LDN     RD
        OR
        ANI     10H
        LBNZ    TK9
        SEP     R4              ; the same folder and the same name: the file itself
        DW      SAMED
        LBNF    TK2
        LOAD    RD, SNM1
        LOAD    RC, DNM
        LDI     11
        PLO     RB
TK1:    LDA     RD
        STR     R2
        LDA     RC
        XOR
        LBNZ    TK2
        DEC     RB
        GLO     RB
        LBNZ    TK1
        LBR     TK9
TK2:    SEP     R4
        DW      FINDD
        LBDF    KS_CARDF
        SEP     R4              ; read-only (PROTECT): said, left
        DW      PROTQ
        LBDF    DONE
        SEP     R4              ; (the question on the screen, even with the output in a file)
        DW      K_TTYON
        LOAD    RD, DNM
        SEP     R4
        DW      KS_PFNAMD
        SEP     R4
        DW      K_PIN
        DB      ' is already on the card - replace it? (Y/N) ',0
        SEP     R4
        DW      K_YESNO
        LBNF    K_MAIN
        SEP     R4
        DW      FINDD
        LBDF    KS_CARDF
        SEP     R4
        DW      KS_DELENT
        LBDF    KS_CARDF
        LBR     M1              ; the name is free now
FINDD:  LOAD    RD, DDIR        ; DNM in DDIR, as KS_FINDN finds it
        LOAD    RC, KS_WDIR
        SEP     R4
        DW      CP2
        LOAD    RD, DNM
        LBR     KS_FINDN
TK9:    SEP     R4
        DW      K_PIN
        DB      'There is already a ',0
        LOAD    RD, DNM
        SEP     R4
        DW      KS_PFNAMD
        SEP     R4
        DW      K_PCRLF
DONE:   SEP     R5
INTO:   SEP     R4
        DW      K_PIN
        DB      'A folder cannot go into itself.',0DH,0AH,0
        SEP     R5
PRTM:   SEP     R4
        DW      K_PIN
        DB      ' is protected (PROTECT -U to change it).',0DH,0AH,0
        SEP     R5
; ---- many: MV *.STL GAMES - each file that matches; NSKIP = the ones left behind (a name already there)
MW:     LOAD    RD, ISDIR
        LDN     RD
        LBZ     NOTDIR
        SEP     R4
        DW      SAMED
        LBDF    SAMEDIR
        LOAD    RD, NSKIP
        LDI     0
        STR     RD
        LOAD    RD, NDONE
        LDI     0
        STR     RD
        INC     RD
        STR     RD
MW1:    SEP     R4              ; the next one (moved ones are gone from SDIR: the walk starts again)
        DW      MATCHN
        LBDF    MW9
        GHI     RF              ; CUR = its name; it keeps it
        PHI     RD
        GLO     RF
        PLO     RD
        LOAD    RC, CUR
        SEP     R4
        DW      CP11
        SEP     R4
        DW      PCUR
        LOAD    RD, CUR         ; SNM, DNM = CUR (SNM is the pattern: kept in PATN)
        LOAD    RC, SNM1
        SEP     R4
        DW      CP11
        LOAD    RD, CUR
        LOAD    RC, DNM
        SEP     R4
        DW      CP11
        SEP     R4
        DW      MOVE1
        LBNF    MW2
        XRI     1
        LBZ     MWT
        XRI     1 XOR 6
        LBNZ    KS_CARDF        ; (the card failed)
        SEP     R4
        DW      K_PIN
        DB      ' - protected: left where it is',0DH,0AH,0
        LBR     MWS
MWT:    SEP     R4
        DW      K_PIN
        DB      ' - the folder has one already: left where it is',0DH,0AH,0
MWS:    LOAD    RD, NSKIP
        LDN     RD
        ADI     1
        STR     RD
        LBR     MW1
MW2:    SEP     R4
        DW      K_PCRLF
        LOAD    RD, NDONE+1
        LDN     RD
        ADI     1
        STR     RD
        DEC     RD
        LDN     RD
        ADCI    0
        STR     RD
        LBR     MW1
MW9:    LOAD    RD, NDONE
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
        DB      ' moved.',0DH,0AH,0
        SEP     R5

        INCL    "move1.inc"
        INCL    "protq.inc"

USE:    SEP     R4
        DW      K_PIN
        DB      'MV from to  (to: a folder, a new name, or a folder/name; MV *.STL GAMES: all into a folder)',0DH,0AH,0
        SEP     R5
OLD:    SEP     R4
        DW      K_PIN
        DB      'Not for this kernel - install LTOS again.',0DH,0AH,0
        SEP     R5
DOTDOT: DB      '..         '
        INCL    "wild.inc"
SNM1:   DS      11              ; MOVE1's one name (SNM may be a pattern)
MCL:    DS      2
ENT:    DS      32
PEND:
        END
