; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; spell.asm - SPELL.PRG: SPELL name - the words in a text file that are not in the word lists, each once, with the
;   line it is first on:
;       recieve (12)  teh (15)  Nicodemas (40)
;       312 words; 3 not in the word lists.
; The lists: /LIB/ENGLISH.DIC (SCOWL's common English words, US and UK spellings, names and places: build.py
; spell_files), /BIBLE/KJV.DIC on the big cards (the King James words ENGLISH.DIC hasn't: thee, begat ...) and
; /CFG/WORDS.TXT, your own (one a line, any case; 2,047 bytes at most).
; A word is letters, with ' inside it (don't). Not checked: a word with a digit or a byte over $7F in it (3rd, an
; accented letter), one letter alone, a word all in capitals (LTOS, NASA), and lines starting with a dot (EROFF's
; .ce .sp ...). A word ending 's not in a list is tried without it (Craig's). Case is not minded.
; A .DIC's blocks (spell_dic) are read straight from the card (IDERD), its pieces found first (OPEND: 40 at most), so
; the file being checked is read by the kernel (FREAD) at the same time. Its directory (each block's first 7 letters)
; is kept here, so a word costs a binary search and one sector.
        CPU     1802
        INCL    "ltos.inc"
        INCL    "kapi.inc"
        INCL    "out/ksyms.inc"
WMAX    EQU     30              ; a word's letters at most (longer: not checked)
EDMAX   EQU     8               ; ENGLISH.DIC's directory: sectors at most (it has 5)
KDMAX   EQU     2               ; KJV.DIC's (1)
UMAX    EQU     2047            ; WORDS.TXT: bytes at most
RMAX    EQU     2048            ; the words said, kept so each is said once
COLS    EQU     76
MAXR    EQU     40              ; a word list's pieces on the card at most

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
        SEP     R4
        DW      K_SKIPSP
        LDN     RF
        LBZ     USE
        LOAD    RD, ARGP        ; the name, for later
        GHI     RF
        STR     RD
        INC     RD
        GLO     RF
        STR     RD
        SEP     R4
        DW      KS_MNTCHK
        LOAD    RD, VARS        ; the counters and flags: 0
        LDI     VARE - VARS
        PLO     RB
ST1:    LDI     0
        STR     RD
        INC     RD
        DEC     RB
        GLO     RB
        LBNZ    ST1
        LOAD    RD, LINE + 1    ; LINE = 1, at a line's start, no block in DBUF, RPTE = RPT
        LDI     1
        STR     RD
        LOAD    RD, RPTE
        LDI     HIGH(RPT)
        STR     RD
        INC     RD
        LDI     LOW(RPT)
        STR     RD
        LOAD    RD, LSTART
        LDI     1
        STR     RD
        LOAD    RD, CDICT
        LDI     0FFH
        STR     RD
        LOAD    RD, KS_WDIR     ; WDIR kept (the lists' paths change it)
        LDA     RD
        PHI     RF
        LDN     RD
        PLO     RF
        LOAD    RD, WSAVE
        GHI     RF
        STR     RD
        INC     RD
        GLO     RF
        STR     RD
; ---- the lists
        SEP     R4              ; "Starting up..." (startup.inc)
        DW      STUP
        LOAD    RF, ENGP        ; /LIB/ENGLISH.DIC: it must be there
        LOAD    RA, DSC0
        LOAD    RB, EDIR
        LDI     EDMAX
        SEP     R4
        DW      OPEND
        LBNF    SL1
        PHI     RB
        SEP     R4              ; ... and rubbed out
        DW      STUPE
        SEP     R4
        DW      K_PIN
        DB      'SPELL: /LIB/ENGLISH.DIC ',0
        GHI     RB
        XRI     1
        LBNZ    SL0
        SEP     R4
        DW      K_PIN
        DB      'is not on this card.',0DH,0AH,0
        LBR     FAIL
SL0:    XRI     1 XOR 2
        LBNZ    SL0B
        SEP     R4
        DW      K_PIN
        DB      'is in too many pieces: copy it to the card again.',0DH,0AH,0
        LBR     FAIL
SL0B:   SEP     R4
        DW      K_PIN
        DB      'is not a word list.',0DH,0AH,0
        LBR     FAIL
SL1:    LOAD    RF, KJVP        ; /BIBLE/KJV.DIC: if it is there
        LOAD    RA, DSC1
        LOAD    RB, KDIR
        LDI     KDMAX
        SEP     R4
        DW      OPEND
        SEP     R4              ; /CFG/WORDS.TXT: if it is there
        DW      UREAD
        SEP     R4              ; WDIR back: the name as given
        DW      WBACK
        LOAD    RD, ARGP
        LDA     RD
        PHI     RF
        LDN     RD
        PLO     RF
        LOAD    RD, NM11
        SEP     R4
        DW      K_PARSE
        LBDF    NOF
        LOAD    RD, NM11
        SEP     R4
        DW      KS_FINDN
        LBDF    NOF
        LOAD    RD, KS_DATTR    ; a folder: no
        LDN     RD
        ANI     10H
        LBNZ    NOF
        SEP     R4
        DW      KS_FOPEN
        SEP     R4              ; the output from here on: where the line said (hold.inc)
        DW      GOUTO
; ---- the file, a sector at a time
RD1:    SEP     R4
        DW      KS_FREAD        ; RC = its bytes in DATBUF
        LBDF    RD9
        LOAD    RF, KS_DATBUF
RD2:    GHI     RC
        LBNZ    RD3
        GLO     RC
        LBZ     RD1
RD3:    DEC     RC
        LDA     RF
        PLO     RA
        GHI     RF              ; (RF, RC kept over a word's look-up)
        STXD
        GLO     RF
        STXD
        GHI     RC
        STXD
        GLO     RC
        STXD
        GLO     RA
        SEP     R4
        DW      ONEC
        IRX
        LDXA
        PLO     RC
        LDXA
        PHI     RC
        LDXA
        PLO     RF
        LDX
        PHI     RF
        LBR     RD2
RD9:    LDI     ' '             ; the last word
        SEP     R4
        DW      ONEC
        SEP     R4
        DW      WBACK
        LOAD    RD, COL         ; the summary, on its own line
        LDN     RD
        LBZ     RD9A
        SEP     R4
        DW      NL
RD9A:   SEP     R4
        DW      STUPE
        LOAD    RD, NWORD
        LDA     RD
        PHI     R7
        LDN     RD
        PLO     RD
        GHI     R7
        PHI     RD
        SEP     R4
        DW      K_PDEC
        SEP     R4
        DW      K_PIN
        DB      ' words; ',0
        LOAD    RD, NBAD
        LDA     RD
        PHI     R7
        LDN     RD
        PLO     RD
        GHI     R7
        PHI     RD
        SEP     R4
        DW      K_PDEC
        SEP     R4
        DW      K_PIN
        DB      ' not in the word lists.',0DH,0AH,0
        LOAD    RD, NBAD
        LDA     RD
        LBNZ    RD9B
        LDN     RD
        LBZ     RD9C
RD9B:   SEP     R4
        DW      K_PIN
        DB      'Your own words go in /CFG/WORDS.TXT, one a line.',0DH,0AH,0
RD9C:   SEP     R5
NOF:    SEP     R4
        DW      WBACK
        SEP     R4              ; ... and rubbed out
        DW      STUPE
        SEP     R4
        DW      K_PIN
        DB      'SPELL: no such file.',0DH,0AH,0
FAIL:   LOAD    RD, K_STAT
        LDI     1
        STR     RD
        SEP     R5
USE:    SEP     R4
        DW      K_PIN
        DB      'Usage:  SPELL name   (the words not in the word lists, with their lines)',0DH,0AH,0
        SEP     R5
OLD:    SEP     R4
        DW      K_PIN
        DB      'SPELL: built for another LTOS (put the new SPELL.PRG on the card).',0DH,0AH,0
        SEP     R5
; WBACK: WDIR as it was
WBACK:  LOAD    RD, WSAVE
        LDA     RD
        PHI     RF
        LDN     RD
        PLO     RF
        LOAD    RD, KS_WDIR
        GHI     RF
        STR     RD
        INC     RD
        GLO     RF
        STR     RD
        SEP     R5

; ONEC: the file's next byte (D): a word built in WB; at its end, looked up
ONEC:   PLO     RA
        XRI     0AH
        LBNZ    OC1
        SEP     R4              ; an LF: the word ends; the next line
        DW      WEND
        LOAD    RD, LINE + 1
        LDN     RD
        ADI     1
        STR     RD
        DEC     RD
        LDN     RD
        ADCI    0
        STR     RD
        LOAD    RD, LSTART      ; LSTART = 1, DOTL = 0
        LDI     1
        STR     RD
        INC     RD
        LDI     0
        STR     RD
        SEP     R5
OC1:    LOAD    RD, DOTL        ; a dot line: all of it passed
        LDN     RD
        LBNZ    OC9
        DEC     RD              ; LSTART: a dot first?
        LDN     RD
        LBZ     OC2
        LDI     0
        STR     RD
        GLO     RA
        XRI     '.'
        LBNZ    OC2
        INC     RD
        LDI     1
        STR     RD
        SEP     R5
OC2:    GLO     RA              ; a-z
        SMI     'a'
        LBNF    OC3
        SMI     26
        LBDF    OC4
        LOAD    RD, WLOW
        LDI     1
        STR     RD
        GLO     RA
        LBR     ADDC
OC3:    GLO     RA              ; A-Z: as a-z
        SMI     'A'
        LBNF    OC5
        SMI     26
        LBDF    OC4
        GLO     RA
        ORI     20H
        LBR     ADDC
OC5:    GLO     RA              ; ' inside a word
        XRI     27H
        LBNZ    OC6
        LOAD    RD, WLEN
        LDN     RD
        LBZ     OC9
        GLO     RA
        LBR     ADDC
OC6:    GLO     RA              ; a digit: the word not checked
        SMI     '0'
        LBNF    WEND
        SMI     10
        LBDF    OC4
OC7:    LOAD    RD, WSKIP
        LDI     1
        STR     RD
        GLO     RA
        LBR     ADDC
OC4:    GLO     RA              ; $80 up: (a UTF-8 letter) not checked; else the word ends
        ANI     80H
        LBNZ    OC7
        LBR     WEND
OC9:    SEP     R5
; ADDC: D onto the word (too long: not checked)
ADDC:   PLO     RA
        LOAD    RD, WLEN
        LDN     RD
        SMI     WMAX
        LBNF    AD1
        LOAD    RD, WSKIP
        LDI     1
        STR     RD
        SEP     R5
AD1:    LDN     RD
        ADI     1
        STR     RD
        SMI     1
        ADI     LOW(WB)
        PLO     RB
        LDI     HIGH(WB)
        ADCI    0
        PHI     RB
        GLO     RA
        STR     RB
        SEP     R5
; WEND: the word ends: trailing 's go; then checked (unless it is not to be) and said if it is in no list
WEND:   LOAD    RD, WLEN
        LDN     RD
        LBZ     WE9
WE1:    LDN     RD              ; trailing ' go
        LBZ     WEX
        SMI     1
        ADI     LOW(WB)
        PLO     RB
        LDI     HIGH(WB)
        ADCI    0
        PHI     RB
        LDN     RB
        XRI     27H
        LBNZ    WE2
        LDN     RD
        SMI     1
        STR     RD
        LBR     WE1
WE2:    INC     RB              ; a 0 after it
        LDI     0
        STR     RB
        LDN     RD              ; one letter: not checked
        SMI     2
        LBNF    WEX
        LOAD    RD, WSKIP
        LDN     RD
        LBNZ    WEX
        LOAD    RD, WLOW        ; all capitals: not checked
        LDN     RD
        LBZ     WEX
        LOAD    RD, NWORD + 1   ; a word
        LDN     RD
        ADI     1
        STR     RD
        DEC     RD
        LDN     RD
        ADCI    0
        STR     RD
        SEP     R4
        DW      CHECK
        LBDF    WEX
        LOAD    RD, WLEN        ; not there: ends 's? tried without it
        LDN     RD
        SMI     3
        LBNF    WE5
        LDN     RD
        SMI     2
        ADI     LOW(WB)
        PLO     RB
        LDI     HIGH(WB)
        ADCI    0
        PHI     RB
        LDA     RB
        XRI     27H
        LBNZ    WE5
        LDN     RB
        XRI     's'
        LBNZ    WE5
        DEC     RB
        LDI     0
        STR     RB
        SEP     R4
        DW      CHECK
        LBDF    WEX
        LOAD    RD, WLEN        ; (its ' back)
        LDN     RD
        SMI     2
        ADI     LOW(WB)
        PLO     RB
        LDI     HIGH(WB)
        ADCI    0
        PHI     RB
        LDI     27H
        STR     RB
WE5:    SEP     R4
        DW      SAYW
WEX:    LOAD    RD, WLEN        ; WLEN, WSKIP, WLOW = 0
        LDI     0
        STR     RD
        INC     RD
        STR     RD
        INC     RD
        STR     RD
WE9:    SEP     R5

; CHECK: WB (0-ended) in WORDS.TXT, ENGLISH.DIC or KJV.DIC? DF = 1
CHECK:  SEP     R4
        DW      UCHK
        LBDF    CK9
        LOAD    RA, DSC0
        SEP     R4
        DW      DLOOK
        LBDF    CK9
        LOAD    RA, DSC1
        LBR     DLOOK
CK9:    SEP     R5

; SAYW: WB, not in the lists: said with its line ("word (12)"), unless it has been; packed into lines of COLS
SAYW:   LOAD    RB, RPT         ; said already?
SW1:    LOAD    RD, RPTE        ; RB at RPTE: no
        LDA     RD
        STR     R2
        GHI     RB
        XOR
        LBNZ    SW2
        LDN     RD
        STR     R2
        GLO     RB
        XOR
        LBZ     SW4
SW2:    LOAD    RA, WB
SW3:    LDA     RA
        STR     R2
        LDA     RB
        XOR
        LBNZ    SW3N
        LDN     R2
        LBNZ    SW3
        SEP     R5              ; the same: said before
SW3N:   DEC     RB              ; (on past this one's 0)
SW3M:   LDA     RB
        LBNZ    SW3M
        LBR     SW1
SW4:    LOAD    RD, WLEN        ; kept, if there is room (RB = RPTE)
        LDN     RD
        ADI     1
        STR     R2
        GLO     RB
        ADD
        PLO     R7
        GHI     RB
        ADCI    0
        PHI     R7
        GLO     R7
        SMI     LOW(RPT + RMAX)
        GHI     R7
        SMBI    HIGH(RPT + RMAX)
        LBDF    SW6
        LOAD    RA, WB
SW5:    LDA     RA
        STR     RB
        INC     RB
        LBNZ    SW5
        LOAD    RD, RPTE
        GHI     RB
        STR     RD
        INC     RD
        GLO     RB
        STR     RD
SW6:    LOAD    RD, NBAD + 1
        LDN     RD
        ADI     1
        STR     RD
        DEC     RD
        LDN     RD
        ADCI    0
        STR     RD
        LOAD    RD, LINE        ; R9.0 = its width: the word, " (", the line's digits, ")"
        LDA     RD
        PHI     R7
        LDN     RD
        PLO     R7
        LDI     4
        PLO     R9
        GLO     R7              ; 10,000 up: 5 digits; 1,000: 4; 100: 3; 10: 2; else 1
        SMI     LOW(10)
        GHI     R7
        SMBI    HIGH(10)
        LBNF    SW7
        INC     R9
        GLO     R7
        SMI     LOW(100)
        GHI     R7
        SMBI    HIGH(100)
        LBNF    SW7
        INC     R9
        GLO     R7
        SMI     LOW(1000)
        GHI     R7
        SMBI    HIGH(1000)
        LBNF    SW7
        INC     R9
        GLO     R7
        SMI     LOW(10000)
        GHI     R7
        SMBI    HIGH(10000)
        LBNF    SW7
        INC     R9
SW7:    SEP     R4              ; ("Starting up..." rubbed out)
        DW      STUPE
        LOAD    RD, WLEN
        LDN     RD
        STR     R2
        GLO     R9
        ADD
        PLO     R9
        LOAD    RD, COL         ; on this line (2 spaces before it), or the next?
        LDN     RD
        LBZ     SW8
        ADI     2
        STR     R2
        GLO     R9
        ADD
        SMI     COLS + 1
        LBNF    SW7A
        SEP     R4
        DW      NL
        LBR     SW8
SW7A:   LOAD    RD, COL
        LDN     RD
        ADI     2
        STR     RD
        SEP     R4
        DW      K_PIN
        DB      '  ',0
SW8:    LOAD    RD, COL
        LDN     RD
        STR     R2
        GLO     R9
        ADD
        STR     RD
        LOAD    RA, WB
SW9:    LDA     RA
        LBZ     SW9A
        SEP     R4
        DW      K_OUT
        LBR     SW9
SW9A:   SEP     R4
        DW      K_PIN
        DB      ' (',0
        LOAD    RD, LINE
        LDA     RD
        PHI     R7
        LDN     RD
        PLO     RD
        GHI     R7
        PHI     RD
        SEP     R4
        DW      K_PDEC
        LDI     ')'
        SEP     R4
        DW      K_OUT
        SEP     R5
; NL: a new line, COL = 0, and a pause after each 22 (not when the output goes to a file): Q, Esc or Ctrl-C stops
NL:     SEP     R4
        DW      K_PCRLF
        LOAD    RD, COL
        LDI     0
        STR     RD
        LOAD    RD, LINES
        LDN     RD
        ADI     1
        STR     RD
        XRI     22
        LBNZ    NL9
        STR     RD
        LOAD    RD, K_RDIR
        LDN     RD
        LBNZ    NL9
        SEP     R4
        DW      K_PIN
        DB      '-- more: a key goes on, Q stops --',0
        SEP     R4
        DW      F_READ
        PLO     R9
        SEP     R4
        DW      K_PIN
        DB      0DH,'                                  ',0DH,0
        GLO     R9
        ANI     0DFH
        XRI     'Q'
        LBZ     QUIT
        GLO     R9
        XRI     03H
        LBZ     QUIT
        GLO     R9
        XRI     1BH
        LBZ     QUIT
NL9:    SEP     R5
QUIT:   SEP     R4
        DW      WBACK
        LBR     K_MAIN

; UCHK: WB in WORDS.TXT (UBUF: a word a line, any case)? DF = 1
UCHK:   LOAD    RB, UBUF
UC1:    LDN     RB              ; the end: no
        LBZ     UC8
        LOAD    RA, WB
UC2:    LDA     RB              ; RB's letter (as a-z) against WB's
        PLO     R7
        SMI     'A'
        LBNF    UC3
        SMI     26
        LBDF    UC3
        GLO     R7
        ORI     20H
        PLO     R7
UC3:    GLO     R7
        SMI     21H             ; the line's end (CR, LF, space, 0)
        LBNF    UC5
        LDA     RA
        STR     R2
        GLO     R7
        XOR
        LBZ     UC2
UC4:    LDN     RB              ; not it: the next line
        LBZ     UC8
        LDA     RB
        XRI     0AH
        LBNZ    UC4
        LBR     UC1
UC5:    DEC     RB              ; WB ended too? it
        LDN     RA
        LBNZ    UC4
        SMI     0               ; DF = 1
        SEP     R5
UC8:    ADI     0               ; DF = 0
        SEP     R5
; UREAD: /CFG/WORDS.TXT -> UBUF, 0-ended (none, or too big: UBUF empty)
UREAD:  LOAD    RD, UBUF
        LDI     0
        STR     RD
        LOAD    RF, USRP
        LOAD    RD, NM11
        SEP     R4
        DW      K_PARSE
        LBDF    UR9
        LOAD    RD, NM11
        SEP     R4
        DW      KS_FINDN
        LBDF    UR9
        LOAD    RD, KS_DSIZE    ; 2,047 bytes at most
        LDA     RD
        LBNZ    UR9
        LDA     RD
        LBNZ    UR9
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        GHI     RC
        SMI     8
        LBDF    UR9
        GLO     RC              ; (kept for the 0 after it)
        STXD
        GHI     RC
        STXD
        LOAD    RD, KS_LDDST
        LDI     HIGH(UBUF)
        STR     RD
        INC     RD
        LDI     LOW(UBUF)
        STR     RD
        LOAD    RD, KS_LDSKIP
        LDI     0
        STR     RD
        SEP     R4
        DW      KS_LOADF
        IRX
        LDXA
        PHI     RC
        LDX
        PLO     RC
        LBDF    UR8
        GLO     RC              ; a 0 after it
        ADI     LOW(UBUF)
        PLO     RD
        GHI     RC
        ADCI    HIGH(UBUF)
        PHI     RD
        LDI     0
        STR     RD
        SEP     R5
UR8:    LOAD    RD, UBUF
        LDI     0
        STR     RD
UR9:    SEP     R5

; OPEND: the word list at RF -> its descriptor at RA (its directory -> RB, D sectors at most). DF = 0 all right;
;   DF = 1, D: 1 not there, 2 in too many pieces, 3 not a word list (or too big, or unreadable). A descriptor: there
;   (1), 4 unused, its blocks (2), its first block's sector (2), its directory's place (2), then its runs: each a run
;   of sectors in a row on the card (its first, 4 bytes high first; how many, 2), MAXR at most, a count of 0 after
;   them. (The card may have written it in pieces: each run is a piece.)
OPEND:  PLO     R9
        LOAD    RD, ODM
        GLO     R9
        STR     RD
        INC     RD              ; ODA = RA, ODB = RB
        GHI     RA
        STR     RD
        INC     RD
        GLO     RA
        STR     RD
        INC     RD
        GHI     RB
        STR     RD
        INC     RD
        GLO     RB
        STR     RD
        LDI     0               ; not there (yet)
        STR     RA
        LOAD    RD, NM11
        SEP     R4
        DW      K_PARSE
        LBDF    OD1
        LOAD    RD, NM11
        SEP     R4
        DW      KS_FINDN
        LBDF    OD1
        LOAD    RD, KS_DCLUS    ; CLU = its first cluster (none: not a word list)
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        GHI     RC
        LBNZ    OP1
        GLO     RC
        LBZ     OD3
OP1:    LOAD    RD, CLU
        GHI     RC
        STR     RD
        INC     RD
        GLO     RC
        STR     RD
        INC     RC              ; SPC = a cluster's sectors: the sector of CLU + 1 less CLU's
        SEP     R4
        DW      KS_CL2LBA
        GLO     R7
        STXD
        SEP     R4
        DW      LCLU
        SEP     R4
        DW      KS_CL2LBA
        IRX
        LOAD    RD, SPC
        GLO     R7
        SD
        STR     RD
        LOAD    RD, ODA         ; RWP = the descriptor + 11 (its runs); NR = 0
        LDA     RD
        PHI     RF
        LDN     RD
        ADI     11
        PLO     RF
        GHI     RF
        ADCI    0
        PHI     RF
        LOAD    RD, RWP
        GHI     RF
        STR     RD
        INC     RD
        GLO     RF
        STR     RD
        LOAD    RD, NR
        LDI     0
        STR     RD
ORUN:   SEP     R4              ; a run from CLU: its first sector -> RWP; RCNT = SPC
        DW      LCLU
        SEP     R4
        DW      KS_CL2LBA
        LOAD    RD, RWP
        LDA     RD
        PHI     RF
        LDN     RD
        PLO     RF
        GHI     R8
        STR     RF
        INC     RF
        GLO     R8
        STR     RF
        INC     RF
        GHI     R7
        STR     RF
        INC     RF
        GLO     R7
        STR     RF
        LOAD    RD, SPC
        LDN     RD
        PLO     R9
        LOAD    RD, RCNT + 1
        GLO     R9
        STR     RD
        DEC     RD
        LDI     0
        STR     RD
ONXT:   SEP     R4              ; the next cluster
        DW      LCLU
        SEP     R4
        DW      KS_FATNEXT
        LBDF    OD3
        GHI     RC              ; $FFF8 up: the end
        XRI     0FFH
        LBNZ    ON1
        GLO     RC
        SMI     0F8H
        LBDF    OEND
ON1:    SEP     R4              ; CLU + 1? the run goes on
        DW      LCLU1
        GLO     R9
        STR     R2
        GLO     RC
        XOR
        LBNZ    ON2
        GHI     R9
        STR     R2
        GHI     RC
        XOR
        LBNZ    ON2
        SEP     R4              ; CLU = RC, RCNT += SPC
        DW      SCLU
        LOAD    RD, SPC
        LDN     RD
        PLO     R9
        LOAD    RD, RCNT + 1
        GLO     R9
        STR     R2
        LDN     RD
        ADD
        STR     RD
        DEC     RD
        LDN     RD
        ADCI    0
        STR     RD
        LBR     ONXT
ON2:    SEP     R4              ; a new run: this one's count; RWP + 6; too many: in pieces
        DW      WCNT
        LOAD    RD, NR
        LDN     RD
        ADI     1
        STR     RD
        XRI     MAXR
        LBZ     OD2X
        LOAD    RD, RWP + 1
        LDN     RD
        ADI     6
        STR     RD
        DEC     RD
        LDN     RD
        ADCI    0
        STR     RD
        SEP     R4
        DW      SCLU
        LBR     ORUN
OEND:   SEP     R4              ; the last run's count, then a count of 0
        DW      WCNT
        INC     RF
        LDI     0
        STR     RF
        INC     RF
        STR     RF
        LOAD    RC, 0           ; sector 0 -> DBUF: 'SDIC'?
        LOAD    RF, DBUF
        SEP     R4
        DW      RUNS
        SEP     R4
        DW      SECRD
        LBDF    OD3
        LOAD    RD, DBUF
        LDA     RD
        XRI     'S'
        LBNZ    OD3
        LDA     RD
        XRI     'D'
        LBNZ    OD3
        LDA     RD
        XRI     'I'
        LBNZ    OD3
        LDA     RD
        XRI     'C'
        LBNZ    OD3
        LOAD    RD, DBUF + 8    ; its directory's sectors: 1 up, <= ODM
        LDN     RD
        LBZ     OD3
        PLO     R9
        LOAD    RD, ODM
        LDN     RD
        STR     R2
        GLO     R9
        SD
        LBNF    OD3
        GLO     R9
        STR     RD              ; (ODM: the sectors left to read)
        LOAD    RD, ODA         ; RA = the descriptor; +5: its blocks, first block's sector, directory's place
        LDA     RD
        PHI     RA
        LDA     RD
        PLO     RA
        LDA     RD
        PHI     RB
        LDN     RD
        PLO     RB
        GLO     RA
        ADI     5
        PLO     RF
        GHI     RA
        ADCI    0
        PHI     RF
        LOAD    RD, DBUF + 4
        LDA     RD
        STR     RF
        INC     RF
        LDN     RD
        STR     RF
        INC     RF
        LOAD    RD, DBUF + 9
        LDA     RD
        STR     RF
        INC     RF
        LDN     RD
        STR     RF
        INC     RF
        GHI     RB
        STR     RF
        INC     RF
        GLO     RB
        STR     RF
        LOAD    RD, DBUF + 6    ; RC = its directory's first sector; RF = where it goes
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        GHI     RB
        PHI     RF
        GLO     RB
        PLO     RF
OD6:    SEP     R4
        DW      RUNS
        SEP     R4
        DW      SECRD
        LBDF    OD3
        INC     RC
        GHI     RF
        ADI     2
        PHI     RF
        LOAD    RD, ODM
        LDN     RD
        SMI     1
        STR     RD
        LBNZ    OD6
        LOAD    RD, ODA         ; there
        LDA     RD
        PHI     RA
        LDN     RD
        PLO     RA
        LDI     1
        STR     RA
        LOAD    RD, CDICT       ; (DBUF has no block in it now)
        LDI     0FFH
        STR     RD
        ADI     0               ; DF = 0
        SEP     R5
OD1:    LDI     1
        LBR     ODF
OD2X:   LDI     2
        LBR     ODF
OD3:    LDI     3
ODF:    SMI     0               ; DF = 1, D kept
        SEP     R5
; LCLU: RC = CLU; LCLU1: R9 = CLU + 1; SCLU: CLU = RC; WCNT: RCNT -> the run at RWP (+4), RF at its last byte;
; RUNS: RD = the descriptor at ODA's runs (+11)
LCLU:   LOAD    RD, CLU
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        SEP     R5
LCLU1:  LOAD    RD, CLU
        LDA     RD
        PHI     R9
        LDN     RD
        PLO     R9
        INC     R9
        SEP     R5
SCLU:   LOAD    RD, CLU
        GHI     RC
        STR     RD
        INC     RD
        GLO     RC
        STR     RD
        SEP     R5
WCNT:   LOAD    RD, RWP
        LDA     RD
        PHI     RF
        LDN     RD
        ADI     4
        PLO     RF
        GHI     RF
        ADCI    0
        PHI     RF
        LOAD    RD, RCNT
        LDA     RD
        STR     RF
        INC     RF
        LDN     RD
        STR     RF
        SEP     R5
RUNS:   LOAD    RD, ODA
        LDA     RD
        PHI     R9
        LDN     RD
        ADI     11
        PLO     RD
        GHI     R9
        ADCI    0
        PHI     RD
        SEP     R5
; SECRD: sector RC of a word list (RD: its runs) -> 512 bytes at RF. RC, RF kept; R7 R8 R9 RB RD changed. DF = 1:
;   past its end, or it could not be read.
SECRD:  GHI     RC              ; R9 = RC, less each run's count until it is in that run
        PHI     R9
        GLO     RC
        PLO     R9
SR1:    LDA     RD
        PHI     R8
        LDA     RD
        PLO     R8
        LDA     RD
        PHI     R7
        LDA     RD
        PLO     R7
        LDA     RD
        PHI     RB
        LDA     RD
        PLO     RB
        GHI     RB
        LBNZ    SR2
        GLO     RB
        LBZ     SRX
SR2:    GLO     RB              ; R9 - the count
        STR     R2
        GLO     R9
        SM
        PLO     RB
        GHI     RB
        STR     R2
        GHI     R9
        SMB
        LBNF    SR3             ; less: in this run
        PHI     R9
        GLO     RB
        PLO     R9
        LBR     SR1
SR3:    GLO     R9              ; R8:R7 += R9
        STR     R2
        GLO     R7
        ADD
        PLO     R7
        GHI     R9
        STR     R2
        GHI     R7
        ADC
        PHI     R7
        GLO     R8
        ADCI    0
        PLO     R8
        GHI     R8
        ADCI    0
        PHI     R8
        GHI     RC
        STXD
        GLO     RC
        STXD
        SEP     R4
        DW      KS_IDERD
        IRX
        LDXA
        PLO     RC
        LDX
        PHI     RC
        SEP     R5
SRX:    SMI     0               ; DF = 1
        SEP     R5

; DLOOK: WB in the word list RA describes? DF = 1. (Not there at all: DF = 0.)
DLOOK:  LDN     RA              ; there?
        LBZ     DL9
        LOAD    RB, KEYW        ; KEYW = WB's first 7 letters, 0s after
        LOAD    RD, WB
        LDI     7
        PLO     R9
DL1:    LDN     RD
        STR     RB
        INC     RB
        LBZ     DL2
        INC     RD
DL2:    DEC     R9
        GLO     R9
        LBNZ    DL1
        LDI     0
        STR     RB
        GLO     RA              ; RD = the descriptor's blocks (+5)
        ADI     5
        PLO     RD
        GHI     RA
        ADCI    0
        PHI     RD
        LDA     RD              ; RC = hi = the blocks; RB = lo = 0
        PHI     RC
        LDA     RD
        PLO     RC
        INC     RD              ; (past the first block's sector)
        INC     RD
        LDA     RD              ; DIRA = its directory's place
        PHI     R9
        LDN     RD
        PLO     R9
        LOAD    RD, DIRA
        GHI     R9
        STR     RD
        INC     RD
        GLO     R9
        STR     RD
        LOAD    RB, 0
        SEP     R4              ; the first block's key > KEYW: not there
        DW      KCMP
        XRI     1
        LBZ     DL9
DL3:    GLO     RB              ; hi - lo > 1: mid = (lo + hi) / 2
        STR     R2
        GLO     RC
        SM
        PLO     R7
        GHI     RB
        STR     R2
        GHI     RC
        SMB
        LBNZ    DL4
        GLO     R7
        SMI     2
        LBNF    DL6
DL4:    GLO     RB
        STR     R2
        GLO     RC
        ADD
        PLO     R7
        GHI     RB
        STR     R2
        GHI     RC
        ADC
        SHRC
        PHI     R7
        GLO     R7
        SHRC
        PLO     R7
        GHI     RB              ; (lo kept over KCMP: it takes the block in RB)
        STXD
        GLO     RB
        STXD
        GHI     R7
        PHI     RB
        GLO     R7
        PLO     RB
        SEP     R4
        DW      KCMP            ; D: 0 the same, 1 the key is more, 2 less
        PLO     R9
        IRX
        LDXA
        PLO     R8
        LDX
        PHI     R8
        GLO     R9
        XRI     1
        LBZ     DL5
        LBR     DL3             ; key <= KEYW: lo = mid (RB is it)
DL5:    GHI     RB              ; key > KEYW: hi = mid; lo back
        PHI     RC
        GLO     RB
        PLO     RC
        GHI     R8
        PHI     RB
        GLO     R8
        PLO     RB
        LBR     DL3
DL6:    LOAD    RD, CDICT       ; block RB: in DBUF already?
        LDA     RD
        STR     R2
        GLO     RA
        XOR
        LBNZ    DL7
        LDA     RD
        STR     R2
        GHI     RB
        XOR
        LBNZ    DL7
        LDN     RD
        STR     R2
        GLO     RB
        XOR
        LBZ     DL8
DL7:    LOAD    RD, CDICT       ; read: sector = the first block's + RB
        GLO     RA
        STR     RD
        INC     RD
        GHI     RB
        STR     RD
        INC     RD
        GLO     RB
        STR     RD
        GLO     RA              ; RC = the first block's sector + RB
        ADI     7
        PLO     RD
        GHI     RA
        ADCI    0
        PHI     RD
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        GLO     RB
        STR     R2
        GLO     RC
        ADD
        PLO     RC
        GHI     RB
        STR     R2
        GHI     RC
        ADC
        PHI     RC
        GLO     RA              ; (its runs: +11)
        ADI     11
        PLO     RD
        GHI     RA
        ADCI    0
        PHI     RD
        LOAD    RF, DBUF
        SEP     R4
        DW      SECRD
        LBDF    DL7X
DL8:    LOAD    R9, DBUF        ; the block's words, in order: R9 reads, RA builds CUR
DL8A:   LDA     R9              ; the letters it shares: $FF the end
        PLO     R7
        XRI     0FFH
        LBZ     DL9
        GLO     R7
        ADI     LOW(CUR)
        PLO     RA
        LDI     HIGH(CUR)
        ADCI    0
        PHI     RA
DL8B:   LDA     R9
        PLO     R7
        ANI     7FH
        STR     RA
        INC     RA
        GLO     R7
        ANI     80H
        LBZ     DL8B
        LDI     0
        STR     RA
        LOAD    RA, CUR         ; CUR against WB
        LOAD    RB, WB
DL8C:   LDA     RB
        STR     R2
        LDA     RA
        SD                      ; WB's - CUR's: DF = 0 CUR is past it
        LBNZ    DL8D
        LDN     R2
        LBNZ    DL8C
        SMI     0               ; the same: there
        SEP     R5
DL8D:   LBDF    DL8A            ; CUR before it: on
DL9:    ADI     0               ; DF = 0: not there
        SEP     R5
DL7X:   LOAD    RD, CDICT
        LDI     0FFH
        STR     RD
        LBR     DL9
; KCMP: block RB's key (DIRA + 8 x RB) against KEYW: D = 0 the same, 1 the key is more, 2 less. RB kept.
KCMP:   GLO     RB
        SHL
        PLO     RF
        GHI     RB
        SHLC
        PHI     RF
        GLO     RF
        SHL
        PLO     RF
        GHI     RF
        SHLC
        PHI     RF
        GLO     RF
        SHL
        PLO     RF
        GHI     RF
        SHLC
        PHI     RF
        LOAD    RD, DIRA
        LDA     RD
        PHI     R7
        LDN     RD
        STR     R2
        GLO     RF
        ADD
        PLO     RF
        GHI     R7
        STR     R2
        GHI     RF
        ADC
        PHI     RF
        LOAD    RD, KEYW
        LDI     8
        PLO     R7
KC1:    LDA     RD
        STR     R2
        LDA     RF
        SD                      ; KEYW's - the key's
        LBNZ    KC2
        DEC     R7
        GLO     R7
        LBNZ    KC1
        LDI     0
        SEP     R5
KC2:    LBNF    KC3
        LDI     2               ; the key is less
        SEP     R5
KC3:    LDI     1
        SEP     R5

ENGP:   DB      '/LIB/ENGLISH.DIC',0
KJVP:   DB      '/BIBLE/KJV.DIC',0
USRP:   DB      '/CFG/WORDS.TXT',0
ARGP:   DW      0
WSAVE:  DW      0
ODM:    DB      0               ; OPEND: the most directory sectors (then those left to read); ODA ODB its RA RB
ODA:    DW      0
ODB:    DW      0
CLU:    DW      0               ; the cluster; SPC a cluster's sectors; RWP the run being written, RCNT its count
SPC:    DB      0
RWP:    DW      0
RCNT:   DW      0
NR:     DB      0
        INCL    "hold.inc"
        INCL    "startup.inc"
NM11:   DS      11
KEYW:   DS      8
DIRA:   DW      0
DSC0:   DS      11 + MAXR * 6 + 2 ; ENGLISH.DIC's descriptor and its runs (OPEND)
DSC1:   DS      11 + MAXR * 6 + 2 ; KJV.DIC's
VARS:                           ; (0 at the start)
LINE:   DW      0               ; the line (1 up)
LSTART: DB      0               ; 1: at a line's start
DOTL:   DB      0               ; 1: on a dot line (passed)
WLEN:   DB      0               ; the word in WB: its length; WSKIP 1: not to be checked; WLOW 1: a small letter
WSKIP:  DB      0
WLOW:   DB      0
NWORD:  DW      0               ; the words checked
NBAD:   DW      0               ; not in the lists
COL:    DB      0               ; the column the next word goes at
LINES:  DB      0               ; lines since the last pause
CDICT:  DB      0               ; the block in DBUF: its list (DSC0/DSC1's low byte; $FF none), its number
CBLK:   DW      0
RPTE:   DW      0               ; RPT's end (0: set below)
VARE:
WB:     DS      WMAX + 2
CUR:    DS      34
DBUF:   DS      512
EDIR:   DS      EDMAX * 512
KDIR:   DS      KDMAX * 512
UBUF:   DS      UMAX + 1
RPT:    DS      RMAX
PEND:
        END
