; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; help.asm - HELP.PRG: HELP (every command, a line each, by group) / HELP name (that command's page).
;   The text is help.txt, made into HELP.HLP by build.py (HELP.PRG loads it at TEXT: from this folder, else the
;   root, else /BIN or a folder in it - where HELP.PRG itself is found): records of
;     1, heading, 0                                   - a group's name (the list only)
;     2, NAME[,OTHER...], 0, summary, 0, body, 0      - a command (lines end with LF)
;     0                                               - the end
;   HELP name looks the name up in HELP.IDX (found the same way; hlpseek.inc says what is in it) and reads only that
;   command's record from its part; no HELP.IDX, or one that does not go with these parts: the parts read in order.
;   HELP -f words: the commands whose names, summary or other words ("+" lines in help.txt) have all those words in
;   them, a line each. HELP2.IDX has just those, for every command (records as above, the other words in the page's
;   place). Nothing there, or no HELP2.IDX: the pages themselves are looked through, all the parts.
;   A screen (22 lines) at a time: a key goes on, Q (Ctrl-C, Esc) stops.
        CPU     1802
        INCL    "ltos.inc"
        INCL    "kapi.inc"
        INCL    "out/ksyms.inc"

        ORG     PRGORG - 6
        DW      START, PEND - START, START
        ORG     PRGORG
START:  SEP     R4              ; the output held back until there is some (hold.inc)
        DW      HOLDO
        LOAD    RD, 032DH       ; built for this kernel? (it uses the kernel's routines directly)
        LDA     RD
        XRI     HIGH(KS_STAMPV)
        LBNZ    OLD
        LDN     RD
        XRI     LOW(KS_STAMPV)
        LBNZ    OLD
        LOAD    RD, LINES
        LDI     0
        STR     RD
        LDN     RF
        LBZ     LIST
        XRI     '-'
        LBZ     FIND
; ---- HELP name: the word, in upper case, -> WORD
        LOAD    RD, WORD
        LDI     12
        PLO     RB
HW1:    LDN     RF
        LBZ     HW2
        XRI     ' '
        LBZ     HW2
        LDA     RF
        PLO     RC
        SMI     'a'
        LBNF    HW1A
        GLO     RC
        SMI     'z'+1
        LBDF    HW1A
        GLO     RC
        SMI     20H
        PLO     RC
HW1A:   GLO     RC
        STR     RD
        INC     RD
        DEC     RB
        GLO     RB
        LBNZ    HW1
HW2:    LDI     0
        STR     RD
; ---- HELP.IDX: which part has it, and where
        LOAD    RF, IDXN
        SEP     R4
        DW      LDONE
        LBDF    SLOW            ; (no index)
        LOAD    RD, LPTR        ; two 0s after it: one that is not an index stops there (a part 0)
        LDA     RD
        PHI     RA
        LDN     RD
        PLO     RA
        INC     RA
        LDI     0
        STR     RA
        INC     RA
        STR     RA
        LOAD    RA, TEXT
IX1:    LDN     RA
        LBZ     NOHELP
        SEP     R4
        DW      NMATCH
        LBDF    IX2
        LDA     RA              ; not this command: past its part (1-7, or it is no index) and offset
        LBZ     SLOW
        SMI     8
        LBDF    SLOW
        INC     RA
        INC     RA
        LBR     IX1
IX2:    LDA     RA              ; its part: the file's name -> RF
        PLO     RB
        LOAD    RD, IOFF        ; its offset, kept
        LDA     RA
        STR     RD
        INC     RD
        LDN     RA
        STR     RD
        LOAD    RF, DATN
        GLO     RB
        XRI     1
        LBZ     IX3
        LOAD    RF, DAT2N+4
        GLO     RB
        ADI     '0'
        STR     RF
        LOAD    RF, DAT2N
IX3:    SEP     R4
        DW      LFIND
        LBDF    SLOW
        SEP     R4
        DW      KS_FOPEN
        LOAD    RD, IOFF
        LDA     RD
        PHI     RA
        LDN     RD
        PLO     RA
        SEP     R4
        DW      HSEEK
        LBDF    SLOW
        LOAD    RA, TEXT        ; its record -> TEXT: to its third 0 (names, summary, page)
        LDI     3
        PLO     RB
IX4:    GHI     RC
        LBNZ    IX5
        GLO     RC
        LBNZ    IX5
        GHI     RA              ; the next sector (RA, RB kept)
        STXD
        GLO     RA
        STXD
        GLO     RB
        STXD
        SEP     R4
        DW      KS_FREAD
        LOAD    RF, KS_DATBUF
        IRX
        LDXA
        PLO     RB
        LDXA
        PLO     RA
        LDX
        PHI     RA
        LBDF    SLOW
        LBR     IX4
IX5:    GHI     RA              ; (not past $6BFF: the kernel's buffers)
        XRI     HIGH(PTOP)
        LBZ     SLOW
        DEC     RC
        LDA     RF
        STR     RA
        INC     RA
        LBNZ    IX4
        DEC     RB
        GLO     RB
        LBNZ    IX4
        LOAD    RA, TEXT        ; is it that command's?
        LDN     RA
        XRI     2
        LBNZ    SLOW
        GHI     RA
        PHI     R8
        GLO     RA
        PLO     R8
        INC     RA
        SEP     R4
        DW      NMATCH
        LBDF    SHOW
; ---- the parts from the first one on
SLOW:   SEP     R4
        DW      LDTEXT
        LOAD    RA, TEXT        ; look for it
FS1:    LDN     RA
        LBZ     FSE
        XRI     1
        LBZ     FSH
        GHI     RA              ; a command: R8 = its record
        PHI     R8
        GLO     RA
        PLO     R8
        INC     RA
        SEP     R4
        DW      NMATCH
        LBDF    SHOW
        SEP     R4              ; not this command: past its summary and body
        DW      SKIPS
        SEP     R4
        DW      SKIPS
        LBR     FS1
FSH:    INC     RA              ; a heading: past it
        SEP     R4
        DW      SKIPS
        LBR     FS1
FSE:    SEP     R4              ; the end of HELP.HLP: on with HELP2.HLP (RA = TEXT again)
        DW      NXPART
        LBNF    FS1
NOHELP: SEP     R4
        DW      K_PIN
        DB      'There is no help for ',0
        LOAD    RA, WORD
        SEP     R4
        DW      PSTR
        SEP     R4
        DW      K_PIN
        DB      '. HELP alone lists the commands.',0DH,0AH,0
        SEP     R5
; ---- one command: NAME, OTHER - summary, then its page
SHOW:   SEP     R4              ; the output from here on: where the line said (hold.inc)
        DW      GOUTO
        GHI     RA              ; R7 = the summary
        PHI     R7
        GLO     RA
        PLO     R7
        GHI     R8              ; its names, ', ' between them
        PHI     RA
        GLO     R8
        PLO     RA
        INC     RA
SH1:    LDA     RA
        LBZ     SH2
        XRI     ','
        LBZ     SH1C
        XRI     ','
        SEP     R4
        DW      F_TYPE
        LBR     SH1
SH1C:   LDI     ','
        SEP     R4
        DW      F_TYPE
        LDI     ' '
        SEP     R4
        DW      F_TYPE
        LBR     SH1
SH2:    GHI     R7
        PHI     RA
        GLO     R7
        PLO     RA
        LDI     ' '
        SEP     R4
        DW      F_TYPE
        LDI     '-'
        SEP     R4
        DW      F_TYPE
        LDI     ' '
        SEP     R4
        DW      F_TYPE
        SEP     R4              ; the summary
        DW      PSTR
        SEP     R4
        DW      NEWLN
        LDN     RA              ; the page, if it has one
        LBZ     SH9
        SEP     R4
        DW      NEWLN
        SEP     R4
        DW      PSTR
SH9:    SEP     R5
; ---- the list
LIST:   SEP     R4              ; the pages
        DW      LDTEXT
        SEP     R4              ; the output from here on: where the line said (hold.inc)
        DW      GOUTO
        LOAD    RA, TITLE
        SEP     R4
        DW      PSTR
        LOAD    RA, TEXT
LI1:    LDN     RA
        LBZ     LIE
        XRI     1
        LBZ     LIH
        SEP     R4              ; a command: its line
        DW      LNOUT
        SEP     R4              ; past the page
        DW      SKIPS
        LBR     LI1
LIH:    SEP     R4              ; a heading: a blank line, then it
        DW      NEWLN
        INC     RA
        SEP     R4
        DW      PSTR
        SEP     R4
        DW      NEWLN
        LBR     LI1
LI9:    SEP     R5
LIE:    SEP     R4              ; the end of HELP.HLP: on with HELP2.HLP (RA = TEXT again)
        DW      NXPART
        LBNF    LI1
        LBR     LI9

; LNOUT: RA at a command's record: two spaces, its names (padded to 12), its summary. RA ends at its page.
LNOUT:  INC     RA
        LDI     ' '
        SEP     R4
        DW      F_TYPE
        LDI     ' '
        SEP     R4
        DW      F_TYPE
        LDI     0
        PLO     RB
LI2:    LDA     RA
        LBZ     LI3
        XRI     ','
        LBNZ    LI2A
        LDI     ' '
        LSKP
LI2A:   XRI     ','
        SEP     R4
        DW      F_TYPE
        INC     RB
        LBR     LI2
LI3:    GLO     RB              ; (12 or more: one space all the same)
        SMI     12
        LBNF    LI3A
        LDI     ' '
        SEP     R4
        DW      F_TYPE
        LBR     LI4
LI3A:   GLO     RB
        SMI     12
        LBDF    LI4
        LDI     ' '
        SEP     R4
        DW      F_TYPE
        INC     RB
        LBR     LI3A
LI4:    SEP     R4              ; the summary
        DW      PSTR
        SEP     R4
        DW      NEWLN
        SEP     R5
; ---- HELP -f words: the words, upper case, one space between them, a 0 after -> PATB
FIND:   INC     RF
        LDA     RF
        ANI     0DFH
        XRI     'F'
        LBZ     FN1
        XRI     'F' XOR 'K'     ; (-k: man's letter for it)
        LBNZ    FUSE
FN1:    LDN     RF
        LBZ     FUSE
        XRI     ' '
        LBNZ    FUSE
        LOAD    RD, PATB
        LDI     60
        PLO     RB
FN2:    SEP     R4
        DW      K_SKIPSP
        LDN     RF
        LBZ     FN5
FN3:    LDN     RF
        LBZ     FN5
        LDA     RF
        PLO     RC
        XRI     ' '
        LBZ     FN4
        XRI     ' ' XOR '"'     ; (quotes: left out)
        LBZ     FN3
        GLO     RC
        SMI     'a'
        LBNF    FN3A
        SMI     26
        LBDF    FN3A
        GLO     RC
        SMI     20H
        PLO     RC
FN3A:   GLO     RC
        STR     RD
        INC     RD
        DEC     RB
        GLO     RB
        LBNZ    FN3
        LBR     FN5
FN4:    LDI     ' '
        STR     RD
        INC     RD
        DEC     RB
        GLO     RB
        LBNZ    FN2
FN5:    LDI     0
        STR     RD
        DEC     RD              ; (a space at the end: off)
        LDN     RD
        XRI     ' '
        LBNZ    FN6
        STR     RD
FN6:    LOAD    RD, PATB
        LDN     RD
        LBZ     FUSE
        LOAD    RD, HITS
        LDI     0
        STR     RD
        LOAD    RD, PART        ; 7: the index has no next part
        LDI     7
        STR     RD
        LOAD    RF, IDX2N
        SEP     R4
        DW      LDONE
        LBDF    FN7
        SEP     R4
        DW      SCAN
        LOAD    RD, HITS
        LDN     RD
        LBNZ    FN9
FN7:    SEP     R4              ; not in the short descriptions: the pages
        DW      K_PIN
        DB      'Looking in the pages ...',0DH,0AH,0
        SEP     R4
        DW      LDTEXT
        SEP     R4
        DW      SCAN
        LOAD    RD, HITS
        LDN     RD
        LBNZ    FN9
        SEP     R4
        DW      K_PIN
        DB      'Nothing in the help has that. HELP alone lists the commands.',0DH,0AH,0
        LBR     FN8
FUSE:   SEP     R4
        DW      K_PIN
        DB      'Usage: HELP [command]   or   HELP -f words   (finds the commands about them)',0DH,0AH,0
FN8:    LOAD    RD, K_STAT
        LDI     1
        STR     RD
FN9:    SEP     R5
; SCAN: every record in TEXT and the parts after it: the line of each command that has every word of PATB
SCAN:   LOAD    RA, TEXT
SC1:    LDN     RA
        LBZ     SCE
        XRI     1
        LBZ     SCH
        GHI     RA              ; R8 = the record
        PHI     R8
        GLO     RA
        PLO     R8
        LOAD    R7, PATB        ; R7 = the word looked for
SC2:    GHI     R8
        PHI     RA
        GLO     R8
        PLO     RA
        INC     RA
        LDI     3               ; three texts: names, summary, page
        PLO     RB
        LDN     R7              ; its first letter: at M(R2) in the loop (no calls in it)
        STR     R2
SC3:    LDA     RA
        LBZ     SC5
        XOR
        ANI     0DFH            ; (a capital or a small one)
        LBNZ    SC3
        GHI     RA              ; the rest of it
        PHI     RC
        GLO     RA
        PLO     RC
        GHI     R7
        PHI     RD
        GLO     R7
        PLO     RD
        INC     RD
SC4:    LDN     RD
        LBZ     SC7
        XRI     ' '
        LBZ     SC7
        LDA     RD
        STR     R2
        LDA     RC
        XOR
        ANI     0DFH
        LBZ     SC4
        LDN     R7
        STR     R2
        LBR     SC3
SC5:    DEC     RB
        GLO     RB
        LBNZ    SC3
        LBR     SC1             ; not this command: RA at the next record
SC7:    LDN     RD              ; that word is there: the next one, if any
        LBZ     SC8
        INC     RD
        GHI     RD
        PHI     R7
        GLO     RD
        PLO     R7
        LBR     SC2
SC8:    SEP     R4              ; the output from here on: where the line said (hold.inc)
        DW      GOUTO
        LOAD    RD, HITS
        LDI     1
        STR     RD
        GHI     R8
        PHI     RA
        GLO     R8
        PLO     RA
        SEP     R4
        DW      LNOUT
        SEP     R4
        DW      SKIPS
        LBR     SC1
SCH:    INC     RA              ; a heading: past it
        SEP     R4
        DW      SKIPS
        LBR     SC1
SCE:    SEP     R4
        DW      NXPART
        LBNF    SC1
        SEP     R5

; NMATCH: RA at a command's names (they end with ',' or 0): DF = 1 if WORD is one of them. RA past their 0. Uses R9 RC.
NMATCH: LOAD    RC, WORD
FM1:    LDA     RA
        PLO     R9
        LBZ     FME
        XRI     ','
        LBZ     FME
        LDA     RC
        STR     R2
        GLO     R9
        XOR
        LBZ     FM1
FMS:    LDA     RA              ; not this name: past it
        LBZ     FM8
        XRI     ','
        LBNZ    FMS
        LBR     NMATCH
FME:    LDN     RC              ; the name ended: did the word end too?
        LBNZ    FME2
        GLO     R9
        LBZ     FM9
FMK:    LDA     RA              ; (past the other names)
        LBNZ    FMK
FM9:    SMI     0
        SEP     R5
FME2:   GLO     R9
        LBNZ    NMATCH
FM8:    ADI     0
        SEP     R5

; PSTR: the text at RA (LF: a new line) up to its 0; RA ends past the 0.  SKIPS: RA past a 0-ended text.
PSTR:   LDA     RA
        LBZ     PS9
        XRI     0AH
        LBZ     PSN
        XRI     0AH
        SEP     R4
        DW      F_TYPE
        LBR     PSTR
PSN:    SEP     R4
        DW      NEWLN
        LBR     PSTR
PS9:    SEP     R5
SKIPS:  LDA     RA
        LBNZ    SKIPS
        SEP     R5
; NEWLN: CR LF; after 22 lines, wait for a key (Q, Ctrl-C or Esc: back to the prompt). RA kept.
NEWLN:  LDI     0DH
        SEP     R4
        DW      F_TYPE
        LDI     0AH
        SEP     R4
        DW      F_TYPE
        LOAD    RD, K_RDIR      ; the output in a file: no pages
        LDN     RD
        LBNZ    NL9
        LOAD    RD, LINES
        LDN     RD
        ADI     1
        STR     RD
        XRI     22
        LBNZ    NL9
        STR     RD
        GHI     RA
        STXD
        GLO     RA
        STXD
        SEP     R4
        DW      K_PIN
        DB      '-- more: a key goes on, Q stops --',0
        SEP     R4
        DW      F_READ
        PLO     RB
        SEP     R4
        DW      K_PIN
        DB      0DH,'                                  ',0DH,0
        IRX
        LDXA
        PLO     RA
        LDX
        PHI     RA
        GLO     RB
        ANI     0DFH
        XRI     'Q'
        LBZ     K_MAIN
        GLO     RB
        XRI     03H
        LBZ     K_MAIN
        GLO     RB
        XRI     1BH
        LBZ     K_MAIN
NL9:    SEP     R5

; ---- LDTEXT: HELP.HLP -> TEXT (as HELP.PRG is found: here, else the root, else /BIN); not there: said, back to the
;      prompt. RF kept. The list and the search go on with HELP2.HLP (NXPART) when they reach HELP.HLP's end -
;      one file in memory at a time (together they no longer fit below the kernel's buffers).
LDTEXT: LOAD    RD, ARGS
        GHI     RF
        STR     RD
        INC     RD
        GLO     RF
        STR     RD
        LOAD    RD, PART
        LDI     1
        STR     RD
        LOAD    RF, DATN
        SEP     R4
        DW      LDONE
        LBDF    LTNO
        LOAD    RD, ARGS
        LDA     RD
        PHI     RF
        LDN     RD
        PLO     RF
        SEP     R5
LTNO:   SEP     R4
        DW      K_PIN
        DB      'HELP.HLP (the pages) is not on the card, or could not be read.',0DH,0AH,0
        LBR     K_MAIN
; NXPART: a part's end reached - the next (HELP2.HLP to HELP7.HLP) into TEXT, RA = TEXT, DF = 0;
;         DF = 1: there is no more (HELP7.HLP's end, or the next is not there). PART: the part in TEXT (1-7)
NXPART: LOAD    RD, PART
        LDN     RD
        XRI     7
        LBZ     NXP9
        XRI     7
        ADI     1
        STR     RD
        ADI     '0'             ; HELP2 to HELP7
        STR     R2
        LOAD    RF, DAT2N+4
        LDN     R2
        STR     RF
        LOAD    RF, DAT2N
        SEP     R4
        DW      LDONE
        LBDF    NXP9
        LOAD    RA, TEXT
        LDI     0
        SHR
        SEP     R5
NXP9:   LDI     1
        SHR
        SEP     R5
; LDONE: the file named at RF (11 bytes) -> TEXT on; DF = 1: not there, or it could not be read, or too big
LDONE:  LOAD    RD, LPTR
        LDI     HIGH(TEXT)
        STR     RD
        INC     RD
        LDI     LOW(TEXT)
        STR     RD
        SEP     R4
        DW      LFIND
        LBNF    LD2
        SEP     R5              ; (DF = 1)
; LFIND: the file named at RF found, here, in the root or in /BIN (as HELP.PRG is): DF = 0; not there: DF = 1
LFIND:  LOAD    RD, DNP
        GHI     RF
        STR     RD
        INC     RD
        GLO     RF
        STR     RD
        LOAD    RD, KS_CWD      ; here ...
        LOAD    RC, KS_WDIR
        LDA     RD
        STR     RC
        INC     RC
        LDN     RD
        STR     RC
        SEP     R4
        DW      DNFIND
        LBNF    LF9
        LOAD    RD, KS_WDIR     ; ... the root ...
        LDI     0
        STR     RD
        INC     RD
        STR     RD
        SEP     R4
        DW      DNFIND
        LBNF    LF9
        LOAD    RD, DNP         ; ... /BIN, then its folders
        LDA     RD
        PHI     RF
        LDN     RD
        PLO     RD
        GHI     RF
        PHI     RD
        SEP     R4
        DW      BINFN
LF9:    SEP     R5
LD2:    SEP     R4
        DW      KS_FOPEN
LD3:    SEP     R4
        DW      KS_FREAD        ; RC = its bytes in DATBUF
        LBDF    LD8
        LOAD    RF, KS_DATBUF
        LOAD    RD, LPTR
        LDA     RD
        PHI     RA
        LDN     RD
        PLO     RA
LD4:    GHI     RC
        LBNZ    LD5
        GLO     RC
        LBZ     LD6
LD5:    GHI     RA              ; (not past $6BFF: the kernel's buffers)
        XRI     HIGH(PTOP)
        LBZ     LD9
        LDA     RF
        STR     RA
        INC     RA
        DEC     RC
        LBR     LD4
LD6:    LOAD    RD, LPTR
        GHI     RA
        STR     RD
        INC     RD
        GLO     RA
        STR     RD
        LBR     LD3
LD8:    XRI     2               ; D = 2: the card failed
        LBZ     LD9
        LOAD    RD, LPTR        ; LPTR back to the 0 at its end
        LDA     RD
        PHI     RA
        LDN     RD
        PLO     RA
        DEC     RA
        GLO     RA
        STR     RD
        DEC     RD
        GHI     RA
        STR     RD
        LDI     0
        SHR
        SEP     R5
LD9:    LDI     1
        SHR
        SEP     R5
DNFIND: LOAD    RD, DNP         ; FINDN of the name at DNP
        LDA     RD
        PHI     RF
        LDN     RD
        PLO     RD
        GHI     RF
        PHI     RD
        SEP     R4
        DW      KS_FINDN
        SEP     R5
        INCL    "binfn.inc"
        INCL    "hlpseek.inc"
OLD:    SEP     R4
        DW      K_PIN
        DB      'Not for this kernel - install LTOS again.',0DH,0AH,0
        SEP     R5
IDXN:   DB      'HELP    IDX'
IDX2N:  DB      'HELP2   IDX'
DATN:   DB      'HELP    HLP'
DAT2N:  DB      'HELP2   HLP'    ; (its digit set by NXPART)
TITLE:  DB      'LTOS 0.6 - the commands.  HELP name: more about one.  HELP -f word: finds some.',0AH,0
        INCL    "hold.inc"
PEND:
LINES:  DS      1
WORD:   DS      13
ARGS:   DS      2
LPTR:   DS      2
DNP:    DS      2
PART:   DS      1
IOFF:   DS      2
HITS:   DS      1
PATB:   DS      62
TEXT:                           ; HELP.HLP goes here
        END
