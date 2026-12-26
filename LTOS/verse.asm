; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; verse.asm - VERSE.PRG: the Bible at the prompt. VERSE JOHN 3:16, VERSE PS 23, VERSE 1 COR 13:4-8, VERSE ROM 8:28-9:5;
; VERSE -l the books. The text is /BIBLE/KJV.TXT, a verse a line ("John 3:16 For God so loved ..."), 4.6 MB;
; /BIBLE/KJV.IDX (7.5 KB, made by BIBLE/make_kjv.py) has the books' names and other names, and for each chapter the
; sector of the text its first verse starts in, where in that sector, and its verses. So a verse is found without
; reading the text before it: the file is opened, its cluster chain walked to that sector (FATNEXT, one FAT sector
; read for each 256 clusters), and read from there.
;   VERSE book                 a one-chapter book: all of it; else how many chapters it has
;   VERSE book c               chapter c (a one-chapter book: verse c)
;   VERSE book c:v             one verse, as the file has it: "John 3:16 For God ..."
;   VERSE book c:v-w  c-d  c:v-d:w      a range: a heading for each chapter ("John 3"), then "16 For God ..."
; A book is its name (upper or lower case, its spaces left out or not: 1 JOHN, 1JOHN, SONG OF SOLOMON), one of the
; other names the index gives it (JN, PS, 1COR ...), or the start of just one book's name (PHILE). Lines are wrapped
; at the words, 76 wide; a pause every 22 lines (not into a file: VERSE PS 119 > PS119.TXT).
; VERSE -b NAME ...: another Bible, /BIBLE/NAME.IDX and the text it names (VERSE -b IRISH JOHN 3:16: IRISH.TXT, made
; by BIBLE/make_irish.py). Its text may be UTF-8: a letter's later bytes ($80-$BF) take no column when wrapping.
        CPU     1802
        INCL    "ltos.inc"
        INCL    "kapi.inc"
        INCL    "out/ksyms.inc"
WIDTH   EQU     76              ; columns of text
IND     EQU     4               ; a range's verse, its later lines: this far in
ISIZE   EQU     3072            ; the most index head (the names; KJV.IDX's: 1,673 bytes)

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
        LOAD    RD, ARGS        ; the arguments, for later
        GHI     RF
        STR     RD
        INC     RD
        GLO     RF
        STR     RD
        LOAD    RD, LINES       ; nothing shown yet
        LDI     0
        STR     RD
        LOAD    RD, FAST        ; (the index: its chain followed)
        LDI     0
        STR     RD
        SEP     R4
        DW      KS_MNTCHK
; ---- -b NAME: another Bible, /BIBLE/NAME.IDX (the arguments go on after the name)
        SEP     R4
        DW      ARGRF
        SEP     R4
        DW      K_SKIPSP
        LDN     RF
        XRI     '-'
        LBNZ    BB9
        INC     RF
        LDA     RF
        SEP     R4
        DW      UPPER
        XRI     'B'
        LBNZ    BB9
        SEP     R4              ; the name -> NAMEB
        DW      BNAMEC
        LBDF    USAGE
        LOAD    RA, IDXN+7      ; /BIBLE/NAME.IDX
        SEP     R4
        DW      BPATH
        LOAD    RD, ARGS        ; the rest: the book and the verses
        GHI     RF
        STR     RD
        INC     RD
        GLO     RF
        STR     RD
BB9:
; ---- the index -> IBUF
        LOAD    RF, IDXN
        SEP     R4
        DW      OPENF
        LBDF    NOBIB
        LOAD    RD, KS_WDIR     ; its folder (the text's name is from there), and its entry (opened again later
        LDA     RD              ;  from IDXE, with no search)
        PHI     RA
        LDN     RD
        PLO     RA
        LOAD    RD, BDIR
        GHI     RA
        STR     RD
        INC     RD
        GLO     RA
        STR     RD
        LOAD    RD, IDXE
        SEP     R4
        DW      SAVEE
        LOAD    RD, LP          ; LP = where the next byte goes
        LDI     HIGH(IBUF)
        STR     RD
        INC     RD
        LDI     LOW(IBUF)
        STR     RD
LI1:    SEP     R4
        DW      KS_FREAD        ; RC = its bytes in DATBUF
        LBDF    LI9
        LOAD    RD, LP
        LDA     RD
        PHI     RA
        LDN     RD
        PLO     RA
        LOAD    RF, KS_DATBUF
LI2:    GHI     RC
        LBNZ    LI3
        GLO     RC
        LBNZ    LI3
        LOAD    RD, LP
        GHI     RA
        STR     RD
        INC     RD
        GLO     RA
        STR     RD
        GHI     RA              ; the head all in (RA - IBUF >= its length at IBUF+5)? then no more
        SMI     HIGH(IBUF)
        PLO     R9
        LOAD    RD, IBUF+6
        SEX     RD
        GLO     RA
        SM
        DEC     RD
        GLO     R9
        SMB
        SEX     R2
        LBDF    LI9
        LBR     LI1
LI3:    DEC     RC
        GHI     RA              ; full: not an index
        XRI     HIGH(IBUF + ISIZE)
        LBZ     BADIDX
        LDA     RF
        STR     RA
        INC     RA
        LBR     LI2
LI9:    LOAD    RF, IBUF        ; 'BIDX'?
        LDA     RF
        XRI     'B'
        LBNZ    BADIDX
        LDA     RF
        XRI     'I'
        LBNZ    BADIDX
        LDA     RF
        XRI     'D'
        LBNZ    BADIDX
        LDA     RF
        XRI     'X'
        LBNZ    BADIDX
        LDA     RF              ; the books
        PLO     R9
        LOAD    RD, NBOOK
        GLO     R9
        STR     RD
        INC     RF              ; (the head's length)
        INC     RF
        LOAD    RD, VTOFF       ; where the verse table is
        LDA     RF
        STR     RD
        INC     RD
        LDA     RF
        STR     RD
        INC     RD
        LDA     RF
        STR     RD
        SEP     R4              ; past the title
        DW      SKIPZ
        LOAD    RD, TXTN        ; the text's name
        GHI     RF
        STR     RD
        INC     RD
        GLO     RF
        STR     RD
        SEP     R4
        DW      SKIPZ
        LOAD    RD, BOOK1       ; the first book
        GHI     RF
        STR     RD
        INC     RD
        GLO     RF
        STR     RD
; ---- the arguments: the book's name (its words, upper case, run together) -> BK
        SEP     R4
        DW      ARGRF
        SEP     R4
        DW      K_SKIPSP
        LDN     RF
        LBZ     USAGE
        XRI     0DH
        LBZ     USAGE
        LDN     RF
        XRI     '-'
        LBZ     OPTION
        LOAD    RA, BK
        LDI     20              ; R9.0 = room left
        PLO     R9
BW1:    LDN     RF              ; a word
        LBZ     BW3
        XRI     ' '
        LBZ     BW3
        LDN     RF
        XRI     0DH
        LBZ     BW3
        LDA     RF
        SEP     R4
        DW      UPPER
        PLO     R8
        GLO     R9
        LBZ     BW1             ; (too long: the rest left out - it will not match)
        DEC     R9
        GLO     R8
        STR     RA
        INC     RA
        LBR     BW1
BW3:    SEP     R4              ; another word, if it starts with a letter
        DW      K_SKIPSP
        LDN     RF
        SEP     R4
        DW      UPPER
        SMI     'A'
        LBNF    BW4
        SMI     26
        LBNF    BW1
BW4:    LDI     0
        STR     RA
        LOAD    RD, ARGS        ; RF: the reference, if any
        GHI     RF
        STR     RD
        INC     RD
        GLO     RF
        STR     RD
; ---- which book: one whose name or other name is BK; else the one name BK starts
        LOAD    RD, NPRE
        LDI     0
        STR     RD
        LDI     0               ; not printing them
        SEP     R4
        DW      WALK
        LBDF    FOUND           ; RB = the book
        LOAD    RD, NPRE
        LDN     RD
        LBZ     NOBOOK
        XRI     1
        LBNZ    AMBIG
        LOAD    RD, PBOOK
        LDA     RD
        PHI     RB
        LDN     RD
        PLO     RB
FOUND:  SEP     R4              ; BNAME, NCH, TABO
        DW      BINFO
        LOAD    RD, IDXE        ; its chapter table -> CTAB (3 bytes a chapter)
        SEP     R4
        DW      REOPEN
        LOAD    RD, TABO        ; SEKS = TABO >> 9, SEKO = TABO & 511
        LDA     RD
        PHI     RA
        LDN     RD
        PLO     RA
        LOAD    RD, SEKS
        LDI     0
        STR     RD
        INC     RD
        GHI     RA
        SHR
        STR     RD
        INC     RD
        LDI     0
        SHLC
        STR     RD
        INC     RD
        GLO     RA
        STR     RD
        SEP     R4
        DW      SEEK
        LBDF    BADIDX
        LOAD    RD, NCH         ; R9 = 3 x NCH bytes: NCH x 2 + NCH
        LDN     RD
        PLO     R9
        LDI     0
        PHI     R9
        GLO     R9
        SHL
        PLO     R9
        GHI     R9
        SHLC
        PHI     R9
        LDN     RD
        STR     R2
        GLO     R9
        ADD
        PLO     R9
        GHI     R9
        ADCI    0
        PHI     R9
        LOAD    RD, LP
        LDI     HIGH(CTAB)
        STR     RD
        INC     RD
        LDI     LOW(CTAB)
        STR     RD
FT1:    LOAD    RD, SKIPW
        GHI     R9
        STR     RD
        INC     RD
        GLO     R9
        STR     RD
        SEP     R4
        DW      GETB
        LBDF    BADIDX
        PLO     R8
        LOAD    RD, LP
        LDA     RD
        PHI     RA
        LDN     RD
        PLO     RA
        GLO     R8
        STR     RA
        INC     RA
        GLO     RA
        STR     RD
        DEC     RD
        GHI     RA
        STR     RD
        LOAD    RD, SKIPW
        LDA     RD
        PHI     R9
        LDN     RD
        PLO     R9
        DEC     R9
        GLO     R9
        LBNZ    FT1
        GHI     R9
        LBNZ    FT1
        LOAD    RD, CHT
        LDI     HIGH(CTAB)
        STR     RD
        INC     RD
        LDI     LOW(CTAB)
        STR     RD
; ---- the reference
        SEP     R4
        DW      ARGRF
        LOAD    RD, COLON
        LDI     0
        STR     RD
        PLO     R7
        LOAD    RD, V1          ; V1 = V2 = 0: whole chapters
        GLO     R7
        STR     RD
        PLO     R7
        LOAD    RD, V2
        GLO     R7
        STR     RD
        LDN     RF
        LBZ     NOREF
        XRI     0DH
        LBZ     NOREF
        SEP     R4              ; C1
        DW      NUM
        LBDF    BADREF
        LOAD    RD, C1
        GLO     RB
        STR     RD
        LOAD    RD, C2
        GLO     RB
        STR     RD
        LDN     RF
        XRI     ':'
        LBNZ    R2A
        INC     RF              ; :V1
        LOAD    RD, COLON
        LDI     1
        STR     RD
        SEP     R4
        DW      NUM
        LBDF    BADREF
        LOAD    RD, V1
        GLO     RB
        STR     RD
        PLO     R7
        LOAD    RD, V2
        GLO     R7
        STR     RD
R2A:    LDN     RF
        XRI     '-'
        LBNZ    R2E
        INC     RF              ; -n
        SEP     R4
        DW      NUM
        LBDF    BADREF
        LDN     RF
        XRI     ':'
        LBZ     R2C
        LOAD    RD, V1          ; c:v-w: w a verse; c-d: d a chapter
        LDN     RD
        LBZ     R2B
        LOAD    RD, V2
        GLO     RB
        STR     RD
        LBR     R2E
R2B:    LOAD    RD, C2
        GLO     RB
        STR     RD
        LBR     R2E
R2C:    INC     RF              ; c:v-d:w
        LOAD    RD, C2
        GLO     RB
        STR     RD
        SEP     R4
        DW      NUM
        LBDF    BADREF
        LOAD    RD, V2
        GLO     RB
        STR     RD
        LOAD    RD, V1          ; (c-d:w: from verse 1)
        LDN     RD
        LBNZ    R2E
        LDI     1
        STR     RD
R2E:    SEP     R4              ; nothing else after it
        DW      K_SKIPSP
        LDN     RF
        LBZ     R3A
        XRI     0DH
        LBNZ    BADREF
R3A:    LOAD    RD, NCH         ; a one-chapter book, no colon: the numbers are verses
        LDN     RD
        XRI     1
        LBNZ    CHECK
        LOAD    RD, COLON
        LDN     RD
        LBNZ    CHECK
        LOAD    RD, C1          ; V1 = C1, V2 = C2 (or C1), C1 = C2 = 1
        LDN     RD
        PLO     R7
        LOAD    RD, V1
        GLO     R7
        STR     RD
        LOAD    RD, C2
        LDN     RD
        PLO     R7
        LOAD    RD, V2
        GLO     R7
        STR     RD
        LDI     1
        PLO     R7
        LOAD    RD, C1
        GLO     R7
        STR     RD
        PLO     R7
        LOAD    RD, C2
        GLO     R7
        STR     RD
        PLO     R7
        LOAD    RD, COLON
        GLO     R7
        STR     RD
        LBR     CHECK
NOREF:  LOAD    RD, NCH         ; the book alone: one chapter - all of it; else how many
        LDN     RD
        XRI     1
        LBNZ    CHAPS
        LDI     1
        PLO     R7
        LOAD    RD, C1
        GLO     R7
        STR     RD
        PLO     R7
        LOAD    RD, C2
        GLO     R7
        STR     RD
; ---- check it: chapters 1..NCH, C1 <= C2, V1 in C1, V2 (0: its last) clipped to C2's
CHECK:  LOAD    RD, C1
        LDN     RD
        LBZ     BADREF
        PLO     R9
        LOAD    RD, NCH
        SEX     RD
        GLO     R9
        SD                      ; NCH - C1
        SEX     R2
        LBNF    NOCHAP
        LOAD    RD, C2
        LDN     RD
        PLO     R9
        LOAD    RD, NCH
        SEX     RD
        GLO     R9
        SD
        SEX     R2
        LBNF    NOCHAP
        LOAD    RD, C1          ; C2 - C1
        SEX     RD
        LOAD    RA, C2
        LDN     RA
        SM
        SEX     R2
        LBNF    BADREF
        LOAD    RD, V1          ; V1: 0 -> 1
        LDN     RD
        LBNZ    CK1
        LDI     1
        STR     RD
CK1:    LOAD    RD, C1          ; V1 <= C1's verses
        LDN     RD
        SEP     R4
        DW      VCNT            ; D = the verses
        PLO     R9
        LOAD    RD, V1
        LDN     RD
        STR     R2
        GLO     R9
        SM
        LBNF    NOVERS
        LOAD    RD, C2          ; V2: 0, or more than C2 has -> C2's last
        LDN     RD
        SEP     R4
        DW      VCNT
        PLO     R9
        LOAD    RD, V2
        LDN     RD
        LBZ     CK2
        STR     R2
        GLO     R9
        SM
        LBDF    CK3
CK2:    GLO     R9
        STR     RD
CK3:    LOAD    RD, C1          ; one chapter: V1 <= V2
        LDN     RD
        STR     R2
        LOAD    RD, C2
        LDN     RD
        XOR
        LBNZ    COUNT
        LOAD    RD, V1
        LDN     RD
        STR     R2
        LOAD    RD, V2
        LDN     RD
        SM
        LBNF    BADREF
; ---- N = the verses to show: C1..C2's, less V1 - 1, less C2's after V2
COUNT:  LOAD    RD, C1
        LDN     RD
        PLO     R9              ; R9.0 = the chapter
        LOAD    RB, 0           ; RB = the sum
CN1:    GLO     R9
        SEP     R4
        DW      VCNT
        STR     R2
        GLO     RB
        ADD
        PLO     RB
        GHI     RB
        ADCI    0
        PHI     RB
        LOAD    RD, C2
        LDN     RD
        STR     R2
        GLO     R9
        XOR
        LBZ     CN2
        INC     R9
        LBR     CN1
CN2:    LOAD    RD, V1          ; - (V1 - 1)
        LDN     RD
        SMI     1
        STR     R2
        GLO     RB
        SM
        PLO     RB
        GHI     RB
        SMBI    0
        PHI     RB
        LOAD    RD, C2          ; - (C2's verses - V2)
        LDN     RD
        SEP     R4
        DW      VCNT
        STR     R2
        LOAD    RD, V2
        LDN     RD
        SD                      ; its verses - V2
        STR     R2
        GLO     RB
        SM
        PLO     RB
        GHI     RB
        SMBI    0
        PHI     RB
        LOAD    RD, NLEFT
        GHI     RB
        STR     RD
        INC     RD
        GLO     RB
        STR     RD
        LOAD    RD, ONE         ; one verse, asked as c:v: shown as the file has it
        LDI     0
        STR     RD
        GHI     RB
        LBNZ    SEEKC
        GLO     RB
        XRI     1
        LBNZ    SEEKC
        LOAD    RA, COLON
        LDN     RA
        STR     RD
; ---- verse C1:V1: its number G = the chapter's first + V1 - 1; its place in the text from the verse table (at
; VTOFF + 3 G in the index); then the text there - first where it would be if the file is in one piece on the card
; (its first cluster + the clusters before it), and checked: the line there must start "Book C1:V1 ". Else the
; chain is followed (FATSEC) and it is checked again.
SEEKC:  LOAD    RD, C1
        LDN     RD
        SEP     R4
        DW      CHENT           ; RD -> its first verse's number
        LDA     RD              ; RA = it + V1 - 1
        PHI     RA
        LDN     RD
        PLO     RA
        LOAD    RD, V1
        LDN     RD
        SMI     1
        STR     R2
        GLO     RA
        ADD
        PLO     RA
        GHI     RA
        ADCI    0
        PHI     RA
        LOAD    RD, T3          ; T3 (3 bytes) = RA x 3 = RA + RA x 2
        LDI     0
        STR     RD
        GLO     RA
        SHL
        PLO     R8
        GHI     RA
        SHLC
        PHI     R8
        LDI     0
        SHLC
        STR     RD              ; (the top byte)
        GLO     RA
        STR     R2
        GLO     R8
        ADD
        PLO     R8
        GHI     RA
        STR     R2
        GHI     R8
        ADC
        PHI     R8
        LDN     RD
        ADCI    0
        STR     RD
        LOAD    RD, VTOFF+2     ; + VTOFF -> R9.0:R8 = its place in the index
        SEX     RD
        GLO     R8
        ADD
        PLO     R8
        DEC     RD
        GHI     R8
        ADC
        PHI     R8
        DEC     RD
        LOAD    RA, T3
        LDN     RA
        ADC
        PLO     R9
        SEX     R2
        SEP     R4              ; -> SEKS, SEKO
        DW      PLACE
        LOAD    RD, IDXE
        SEP     R4
        DW      REOPEN
        LOAD    RD, FAST
        LDI     0
        STR     RD
        SEP     R4
        DW      SEEK
        LBDF    BADIDX
        SEP     R4              ; its 3 bytes -> TOFF
        DW      GETB
        LBDF    BADIDX
        PLO     R7
        LOAD    RD, TOFF
        GLO     R7
        STR     RD
        SEP     R4
        DW      GETB
        LBDF    BADIDX
        PLO     R7
        LOAD    RD, TOFF+1
        GLO     R7
        STR     RD
        SEP     R4
        DW      GETB
        LBDF    BADIDX
        PLO     R7
        LOAD    RD, TOFF+2
        GLO     R7
        STR     RD
        LOAD    RD, FAST        ; the text: first the guess
        LDI     1
        STR     RD
TX1:    LOAD    RD, TOFF
        LDA     RD
        PLO     R9
        LDA     RD
        PHI     R8
        LDN     RD
        PLO     R8
        SEP     R4
        DW      PLACE
        LOAD    RD, FAST        ; the second time: as found the first
        LDN     RD
        LBNZ    TX1A
        LOAD    RD, TXTE
        SEP     R4
        DW      REOPEN
        LBR     TX1B
TX1A:   LOAD    RD, TXTN        ; the text: a name in the index's folder (or a path from the root)
        LDA     RD
        PHI     RF
        LDN     RD
        PLO     RF
        SEP     R4
        DW      OPENT
        LBDF    NOBIB
        LOAD    RD, TXTE
        SEP     R4
        DW      SAVEE
TX1B:   SEP     R4
        DW      SEEK
        LBDF    TX2
        SEP     R4
        DW      GETLN
        LBDF    TX2
        SEP     R4
        DW      ISREF
        LBNF    TX3
TX2:    LOAD    RD, FAST        ; not there: by the chain (once)
        LDN     RD
        LBZ     BROKEN
        LDI     0
        STR     RD
        LBR     TX1
TX3:    LOAD    RD, HAVE        ; LBUF has the first verse
        LDI     1
        STR     RD
; ---- show NLEFT verses
SHOWN:  SEP     R4              ; the output from here on: where the line said (hold.inc)
        DW      GOUTO
        LOAD    RD, FIRST
        LDI     1
        STR     RD
SH1:    LOAD    RD, NLEFT
        LDA     RD
        STR     R2
        LDN     RD
        OR
        LBZ     DONE
        LDN     RD              ; NLEFT - 1
        SMI     1
        STR     RD
        DEC     RD
        LDN     RD
        SMBI    0
        STR     RD
        LOAD    RD, HAVE        ; the next line (the first is in LBUF already)
        LDN     RD
        LBZ     SH1A
        LDI     0
        STR     RD
        LBR     SH1B
SH1A:   SEP     R4
        DW      GETLN
        LBDF    BROKEN
SH1B:   LOAD    RD, ONE
        LDN     RD
        LBZ     SH2
        LOAD    RF, LBUF        ; c:v: the line as it is
        LDI     0
        SEP     R4
        DW      SHOW
        LBR     SH1
SH2:    LOAD    RF, LBUF        ; a range: past "Book c:" - RA -> the chapter, RF -> the verse
SH3:    LDA     RF
        LBZ     SH1             ; (no colon: not a verse line)
        XRI     ':'
        LBNZ    SH3
        GHI     RF
        PHI     RA
        GLO     RF
        PLO     RA
        DEC     RA              ; the colon
SH4:    DEC     RA              ; back to the space before the chapter
        LDN     RA
        XRI     ' '
        LBNZ    SH4
        INC     RA
        LOAD    RD, CPTR
        GHI     RA
        STR     RD
        INC     RD
        GLO     RA
        STR     RD
        LOAD    RD, VPTR
        GHI     RF
        STR     RD
        INC     RD
        GLO     RF
        STR     RD
        LOAD    RD, FIRST       ; a heading: the first one shown, or verse 1
        LDN     RD
        LBNZ    SH5
        LDA     RF
        XRI     '1'
        LBNZ    SH7
        LDN     RF
        XRI     ' '
        LBNZ    SH7
        SEP     R4              ; a line between chapters
        DW      NL
SH5:    LOAD    RD, BNAME       ; "John 3"
        LDA     RD
        PHI     RF
        LDN     RD
        PLO     RF
        SEP     R4
        DW      PSTR
        LDI     ' '
        SEP     R4
        DW      F_TYPE
        LOAD    RD, CPTR
        LDA     RD
        PHI     RF
        LDN     RD
        PLO     RF
SH6:    LDA     RF
        XRI     ':'
        LBZ     SH6A
        XRI     ':'
        SEP     R4
        DW      F_TYPE
        LBR     SH6
SH6A:   SEP     R4
        DW      NL
SH7:    LOAD    RD, FIRST
        LDI     0
        STR     RD
        LOAD    RD, VPTR        ; "16 For God ..."
        LDA     RD
        PHI     RF
        LDN     RD
        PLO     RF
        LDI     IND
        SEP     R4
        DW      SHOW
        LBR     SH1
DONE:   SEP     R5

; ---- the book's chapters
CHAPS:  SEP     R4              ; the output from here on: where the line said (hold.inc)
        DW      GOUTO
        LOAD    RD, BNAME
        LDA     RD
        PHI     RF
        LDN     RD
        PLO     RF
        SEP     R4
        DW      PSTR
        SEP     R4
        DW      K_PIN
        DB      ': ',0
        LOAD    RD, NCH
        LDN     RD
        PLO     RD
        LDI     0
        PHI     RD
        SEP     R4
        DW      K_PDEC
        SEP     R4
        DW      K_PIN
        DB      ' chapters (VERSE book 3 shows chapter 3)',0DH,0AH,0
        SEP     R5

; ---- options: -l the books
OPTION: INC     RF
        LDA     RF
        SEP     R4
        DW      UPPER
        XRI     'L'
        LBNZ    USAGE
        SEP     R4              ; the output from here on: where the line said (hold.inc)
        DW      GOUTO
        LOAD    RD, BOOK1
        LDA     RD
        PHI     RB
        LDN     RD
        PLO     RB
        LOAD    RD, NBOOK
        LDN     RD
        PLO     R9
        LOAD    RD, COL
        LDI     0
        STR     RD
OL1:    LOAD    RD, BLEFT2
        GLO     R9
        STR     RD
        SEP     R4
        DW      BINFO           ; (RB -> the next)
        LOAD    RD, NXT
        GHI     RB
        STR     RD
        INC     RD
        GLO     RB
        STR     RD
        LOAD    RD, BNAME       ; "Genesis 50", in a column 19 wide
        LDA     RD
        PHI     RF
        LDN     RD
        PLO     RF
        SEP     R4
        DW      PSTR            ; R9.0 = its length
        LOAD    RD, NCH
        LDN     RD
        PLO     RA
        GLO     R9
        ADI     2               ; + the space + 1 digit
        PLO     R9
        GLO     RA
        SMI     10
        LBNF    OL2
        INC     R9
        GLO     RA
        SMI     100
        LBNF    OL2
        INC     R9
OL2:    LDI     ' '
        SEP     R4
        DW      F_TYPE
        LOAD    RD, NCH
        LDN     RD
        PLO     RD
        LDI     0
        PHI     RD
        SEP     R4
        DW      K_PDEC
        LOAD    RD, COL         ; 4 to a line
        LDN     RD
        ADI     1
        STR     RD
        XRI     4
        LBNZ    OL3
        STR     RD
        SEP     R4
        DW      NL
        LBR     OL5
OL3:    GLO     R9              ; spaces to 19
        SMI     19
        LBDF    OL5
OL4:    LDI     ' '
        SEP     R4
        DW      F_TYPE
        INC     R9
        GLO     R9
        XRI     19
        LBNZ    OL4
OL5:    LOAD    RD, NXT
        LDA     RD
        PHI     RB
        LDN     RD
        PLO     RB
        LOAD    RD, BLEFT2
        LDN     RD
        PLO     R9
        DEC     R9
        GLO     R9
        LBNZ    OL1
        LOAD    RD, COL
        LDN     RD
        LBZ     OL6
        SEP     R4
        DW      NL
OL6:    SEP     R5

; ---- the messages
USAGE:  SEP     R4
        DW      K_PIN
        DB      'VERSE book chapter[:verse[-verse]] - the Bible (KJV), from /BIBLE/KJV.TXT',0DH,0AH
        DB      '  VERSE JOHN 3:16     VERSE PS 23     VERSE 1 COR 13:4-8     VERSE ROM 8:28-9:5',0DH,0AH
        DB      '  VERSE -l            the books, with their chapters',0DH,0AH
        DB      '  VERSE -b IRISH ...  another Bible: /BIBLE/IRISH.IDX and its text',0DH,0AH,0
        SEP     R5
NOBIB:  SEP     R4
        DW      K_PIN
        DB      'The Bible is not on this card: VERSE needs ',0
        LOAD    RF, IDXN
        SEP     R4
        DW      PSTR
        SEP     R4
        DW      K_PIN
        DB      ' and its text.',0DH,0AH,0
        LBR     FAIL
BADIDX: LOAD    RF, IDXN
        SEP     R4
        DW      PSTR
        SEP     R4
        DW      K_PIN
        DB      ' is not VERSE',27H,'s index.',0DH,0AH,0
        LBR     FAIL
BROKEN: SEP     R4
        DW      K_PIN
        DB      'The Bible',27H,'s text could not be read there - is it the one ',0
        LOAD    RF, IDXN
        SEP     R4
        DW      PSTR
        SEP     R4
        DW      K_PIN
        DB      ' was made for?',0DH,0AH,0
        LBR     FAIL
NOBOOK: SEP     R4
        DW      K_PIN
        DB      'No book called ',0
        LOAD    RF, BK
        SEP     R4
        DW      PSTR
        SEP     R4
        DW      K_PIN
        DB      ' - VERSE -l lists them.',0DH,0AH,0
        LBR     FAIL
AMBIG:  LOAD    RF, BK
        SEP     R4
        DW      PSTR
        SEP     R4
        DW      K_PIN
        DB      ' could be',0
        LOAD    RD, NPRE
        LDI     0
        STR     RD
        LDI     1               ; the names it starts, printed
        SEP     R4
        DW      WALK
        SEP     R4
        DW      K_PCRLF
        LBR     FAIL
BADREF: SEP     R4
        DW      K_PIN
        DB      'Not a verse: give a chapter, a chapter:verse or a range, as JOHN 3:16 or ROM 8:28-39.',0DH,0AH,0
        LBR     FAIL
NOCHAP: SEP     R4
        DW      BNMOUT
        SEP     R4
        DW      K_PIN
        DB      ' has ',0
        LOAD    RD, NCH
        LDN     RD
        PLO     RD
        LDI     0
        PHI     RD
        SEP     R4
        DW      K_PDEC
        LOAD    RD, NCH
        LDN     RD
        XRI     1
        LBNZ    NC1
        SEP     R4
        DW      K_PIN
        DB      ' chapter.',0DH,0AH,0
        LBR     FAIL
NC1:    SEP     R4
        DW      K_PIN
        DB      ' chapters.',0DH,0AH,0
        LBR     FAIL
NOVERS: SEP     R4
        DW      BNMOUT
        LDI     ' '
        SEP     R4
        DW      F_TYPE
        LOAD    RD, C1
        LDN     RD
        PLO     RD
        LDI     0
        PHI     RD
        SEP     R4
        DW      K_PDEC
        SEP     R4
        DW      K_PIN
        DB      ' has ',0
        LOAD    RD, C1
        LDN     RD
        SEP     R4
        DW      VCNT
        PLO     RD
        LDI     0
        PHI     RD
        SEP     R4
        DW      K_PDEC
        SEP     R4
        DW      K_PIN
        DB      ' verses.',0DH,0AH,0
FAIL:   LOAD    RD, K_STAT
        LDI     1
        STR     RD
        SEP     R5
OLD:    SEP     R4
        DW      K_PIN
        DB      'Not for this kernel - install LTOS again.',0DH,0AH,0
        SEP     R5
BNMOUT: LOAD    RD, BNAME
        LDA     RD
        PHI     RF
        LDN     RD
        PLO     RF
        LBR     PSTR

; ==== routines
; ARGRF: RF = ARGS
ARGRF:  LOAD    RD, ARGS
        LDA     RD
        PHI     RF
        LDN     RD
        PLO     RF
        SEP     R5
; OPENF: RF -> a path: found (hidden ones too) and opened for reading; DF = 1 if it is not there or is a folder
OPENF:  LOAD    RD, KS_FNAME
        SEP     R4
        DW      KS_PARSE
        LBDF    OP9
OP2:    LOAD    RD, KS_FNAME
        SEP     R4
        DW      KS_FINDN
        LBDF    OP9
        LOAD    RD, KS_DATTR
        LDN     RD
        ANI     10H
        LBNZ    OP9
        SEP     R4
        DW      KS_FOPEN
        LDI     0
        SHR
        SEP     R5
OP9:    LDI     1
        SHR
        SEP     R5
; OPENT: OPENF, but a name with no / at its start is looked for in BDIR (the index's folder)
OPENT:  LDN     RF
        XRI     '/'
        LBZ     OPENF
        LOAD    RD, KS_FNAME
        SEP     R4
        DW      KS_PARSE
        LBDF    OP9
        LOAD    RD, BDIR
        LDA     RD
        PHI     RA
        LDN     RD
        PLO     RA
        LOAD    RD, KS_WDIR
        GHI     RA
        STR     RD
        INC     RD
        GLO     RA
        STR     RD
        LBR     OP2
; SAVEE: the file just found (DCLUS, DSIZE: 6 bytes) -> RD.   REOPEN: from RD back, and opened again
SAVEE:  LOAD    RF, KS_DCLUS
        LBR     CP6
REOPEN: GHI     RD
        PHI     RF
        GLO     RD
        PLO     RF
        LOAD    RD, KS_DCLUS
        SEP     R4
        DW      CP6
        LBR     KS_FOPEN
CP6:    LDI     6               ; 6 bytes RF -> RD
        PLO     R9
CP1:    LDA     RF
        STR     RD
        INC     RD
        DEC     R9
        GLO     R9
        LBNZ    CP1
        SEP     R5
; SKIPZ: RF past the next 0
SKIPZ:  LDA     RF
        LBNZ    SKIPZ
        SEP     R5
; UPPER: D in upper case
UPPER:  PLO     R8
        SMI     'a'
        LBNF    UP9
        SMI     26
        LBDF    UP9
        GLO     R8
        SMI     20H
        SEP     R5
UP9:    GLO     R8
        SEP     R5
; BNAMEC: RF -> " NAME" (after -b): its letters and digits, 1 to 8, upper case -> NAMEB (0 after); RF past it and
; the spaces after. DF = 1 if there is no name, it is longer, or something else ends it
BNAMEC: SEP     R4
        DW      K_SKIPSP
        LOAD    RA, NAMEB
        LDI     8
        PLO     R9
BC1:    LDN     RF
        SEP     R4
        DW      UPPER
        PLO     R7
        SMI     '0'
        LBNF    BC3
        SMI     10
        LBNF    BC2
        GLO     R7
        SMI     'A'
        LBNF    BC3
        SMI     26
        LBDF    BC3
BC2:    GLO     R9
        LBZ     BC8             ; too long
        DEC     R9
        GLO     R7
        STR     RA
        INC     RA
        INC     RF
        LBR     BC1
BC3:    LDI     0
        STR     RA
        GLO     R9
        XRI     8
        LBZ     BC8             ; no name
        LDN     RF              ; then a space or the end
        LBZ     BC4
        XRI     ' '
        LBZ     BC4
        LDN     RF
        XRI     0DH
        LBNZ    BC8
BC4:    SEP     R4
        DW      K_SKIPSP
        ADI     0               ; (DF = 0)
        SEP     R5
BC8:    LDI     1
        SHR
        SEP     R5
; BPATH: NAMEB, then the 4 bytes at RA's end now (".IDX", ".WRD" ...: the name's kept part) -> RA
; (RA points where the old name started; its extension is found after it and moved up)
BPATH:  GHI     RA              ; RB = the old extension (the '.')
        PHI     RB
        GLO     RA
        PLO     RB
BP1:    LDN     RB
        XRI     '.'
        LBZ     BP2
        INC     RB
        LBR     BP1
BP2:    LOAD    RD, EXTB        ; the extension -> EXTB
        LDA     RB
        STR     RD
        INC     RD
        LDA     RB
        STR     RD
        INC     RD
        LDA     RB
        STR     RD
        INC     RD
        LDN     RB
        STR     RD
        LOAD    RD, NAMEB       ; the name
BP3:    LDA     RD
        LBZ     BP4
        STR     RA
        INC     RA
        LBR     BP3
BP4:    LOAD    RD, EXTB        ; its extension, and a 0
        LDI     4
        PLO     R7
BP5:    LDA     RD
        STR     RA
        INC     RA
        DEC     R7
        GLO     R7
        LBNZ    BP5
        LDI     0
        STR     RA
        SEP     R5
; PSTR: the 0-ended text at RF out; R9.0 = its length
PSTR:   LDI     0
        PLO     R9
PS1:    LDA     RF
        LBZ     PS9
        SEP     R4
        DW      F_TYPE
        INC     R9
        LBR     PS1
PS9:    SEP     R5
; NUM: RF -> digits -> RB (RB.0: 1-255); DF = 1 if there are none, or it is over 255
NUM:    LOAD    RB, 0
        LDN     RF
        SMI     '0'
        LBNF    NU9
        SMI     10
        LBDF    NU9
NU1:    LDN     RF
        SMI     '0'
        LBNF    NU8
        SMI     10
        LBDF    NU8
        LDA     RF              ; R9.0 = the digit
        SMI     '0'
        PLO     R9
        GLO     RB              ; RB < 26 (else x 10 is over 255)
        SMI     26
        LBDF    NU9
        GLO     RB              ; RB = RB x 8 + RB x 2 + the digit
        SHL
        STR     R2
        SHL
        SHL
        ADD
        STR     R2
        GLO     R9
        ADD
        PLO     RB
        LBNF    NU1
        LBR     NU9
NU8:    LDI     0
        SHR
        SEP     R5
NU9:    LDI     1
        SHR
        SEP     R5
; WALK: every book: BK its name (spaces left out) or another name -> DF = 1, RB = the book. Else DF = 0;
; NPRE = how many names BK starts, PBOOK the first. D = 1: those names printed (", Joshua, Job ...")
WALK:   PLO     R7
        LOAD    RD, PRT
        GLO     R7
        STR     RD
        LOAD    RD, BOOK1
        LDA     RD
        PHI     RB
        LDN     RD
        PLO     RB
        LOAD    RD, NBOOK
        LDN     RD
        PLO     R7
        LOAD    RD, WLEFT
        GLO     R7
        STR     RD
WK1:    LOAD    RD, WB          ; this book
        GHI     RB
        STR     RD
        INC     RD
        GLO     RB
        STR     RD
        GHI     RB              ; its name
        PHI     RF
        GLO     RB
        PLO     RF
        SEP     R4
        DW      MATCH           ; D = 0 the same, 1 BK starts it, 2 neither
        LBZ     WKYES
        XRI     1
        LBNZ    WK3
        LOAD    RD, NPRE        ; BK starts it
        LDN     RD
        ADI     1
        STR     RD
        SMI     1
        LBNZ    WK2
        LOAD    RD, PBOOK
        LOAD    RA, WB
        LDA     RA
        STR     RD
        INC     RD
        LDN     RA
        STR     RD
WK2:    LOAD    RD, PRT
        LDN     RD
        LBZ     WK3
        LOAD    RD, NPRE        ; ", " before all but the first
        LDN     RD
        XRI     1
        LBZ     WK2A
        LDI     ','
        SEP     R4
        DW      F_TYPE
WK2A:   LDI     ' '
        SEP     R4
        DW      F_TYPE
        LOAD    RD, WB
        LDA     RD
        PHI     RF
        LDN     RD
        PLO     RF
        SEP     R4
        DW      PSTR
WK3:    LOAD    RD, WB          ; its other names
        LDA     RD
        PHI     RF
        LDN     RD
        PLO     RF
        SEP     R4
        DW      SKIPZ
WK4:    LDN     RF
        LBZ     WK5
        SEP     R4
        DW      MATCH
        LBZ     WKYES
        SEP     R4
        DW      SKIPZ
        LBR     WK4
WK5:    LOAD    RD, WB          ; the next book
        LDA     RD
        PHI     RB
        LDN     RD
        PLO     RB
        SEP     R4
        DW      BINFO
        LOAD    RD, WLEFT
        LDN     RD
        SMI     1
        STR     RD
        LBNZ    WK1
        LDI     0
        SHR
        SEP     R5
WKYES:  LOAD    RD, WB
        LDA     RD
        PHI     RB
        LDN     RD
        PLO     RB
        LDI     1
        SHR
        SEP     R5
; MATCH: BK against the name at RF (upper case, spaces left out) -> D = 0 the same, 1 BK starts it, 2 neither.
; RF is left where it is.
MATCH:  GHI     RF
        PHI     RA
        GLO     RF
        PLO     RA
        LOAD    RC, BK
MA1:    LDA     RA              ; the name's next letter, spaces skipped
        PLO     R9
        XRI     ' '
        LBZ     MA1
        GLO     R9
        SEP     R4
        DW      UPPER
        PLO     R9
        LDA     RC
        LBNZ    MA2
        GLO     R9              ; BK ended: the same if the name did too
        LBZ     MA0
        LDI     1
        SEP     R5
MA0:    LDI     0
        SEP     R5
MA2:    STR     R2
        GLO     R9
        XOR
        LBZ     MA1
        LDI     2
        SEP     R5
; BINFO: RB -> a book's entry: BNAME, NCH, TABO set; RB -> the next book
BINFO:  LOAD    RD, BNAME
        GHI     RB
        STR     RD
        INC     RD
        GLO     RB
        STR     RD
        GHI     RB
        PHI     RF
        GLO     RB
        PLO     RF
        SEP     R4              ; past the name
        DW      SKIPZ
BI1:    LDA     RF              ; past the other names and their 0
        LBZ     BI2
        SEP     R4
        DW      SKIPZ
        LBR     BI1
BI2:    LDA     RF              ; the chapters
        PLO     R9
        LOAD    RD, NCH
        GLO     R9
        STR     RD
        LOAD    RD, TABO        ; where its chapter table is in the index
        LDA     RF
        STR     RD
        INC     RD
        LDA     RF
        STR     RD
        GHI     RF
        PHI     RB
        GLO     RF
        PLO     RB
        SEP     R5
; CHENT: D = a chapter (1..) -> RD -> its 3 bytes (its first verse's number, its verses)
CHENT:  PLO     R7              ; (R7: COUNT keeps its chapter in R9)
        LOAD    RD, CHT
        LDA     RD
        PHI     RA
        LDN     RD
        PLO     RA
CE1:    DEC     R7
        GLO     R7
        LBZ     CE2
        INC     RA
        INC     RA
        INC     RA
        LBR     CE1
CE2:    GHI     RA
        PHI     RD
        GLO     RA
        PLO     RD
        SEP     R5
; VCNT: D = a chapter -> D = its verses
VCNT:   SEP     R4
        DW      CHENT
        INC     RD
        INC     RD
        LDN     RD
        SEP     R5
; PLACE: R9.0:R8 = a place in a file (24 bits) -> SEKS = it >> 9, SEKO = it & 511
PLACE:  LOAD    RD, SEKS
        GLO     R9              ; SEKS: R9.0 >> 1, then (R9.0 & 1) << 7 | R8.1 >> 1
        SHR
        STR     RD
        INC     RD
        GHI     R8
        SHRC
        STR     RD
        INC     RD
        LDI     0               ; SEKO: R8.1 & 1, R8.0
        SHLC
        STR     RD
        INC     RD
        GLO     R8
        STR     RD
        SEP     R5
; ISREF: LBUF starts "BNAME C1:V1 "? DF = 0 if it does
ISREF:  LOAD    RD, BNAME
        LDA     RD
        PHI     RA
        LDN     RD
        PLO     RA
        LOAD    RF, LBUF
IR1:    LDA     RA
        LBZ     IR2
        STR     R2
        LDA     RF
        XOR
        LBZ     IR1
        LBR     IR9
IR2:    LDA     RF
        XRI     ' '
        LBNZ    IR9
        SEP     R4
        DW      NUM
        LBDF    IR9
        LOAD    RD, C1
        LDN     RD
        STR     R2
        GLO     RB
        XOR
        LBNZ    IR9
        LDA     RF
        XRI     ':'
        LBNZ    IR9
        SEP     R4
        DW      NUM
        LBDF    IR9
        LOAD    RD, V1
        LDN     RD
        STR     R2
        GLO     RB
        XOR
        LBNZ    IR9
        LDN     RF
        XRI     ' '
        LBNZ    IR9
        SHR                     ; (D = 0: DF = 0)
        SEP     R5
IR9:    LDI     1
        SHR
        SEP     R5
; SEEK: the file just opened, from sector SEKS (2 bytes) and byte SEKO (2) on: the chain walked to that sector (or,
; FAST = 1, its cluster taken to be the first + those before it), FCLUS FSEC FREM set, and the sector read; BPTR,
; BCNT = what is left of it. DF = 1: it could not be read.
SEEK:   LOAD    RD, SEKS        ; RA = the sector; R9.0 = SPC
        LDA     RD
        PHI     RA
        LDN     RD
        PLO     RA
        LOAD    RD, KS_SPC
        LDN     RD
        PLO     R9
        SMI     1               ; FSEC = the sector & (SPC - 1)
        STR     R2
        GLO     RA
        AND
        PLO     R7
        LOAD    RD, KS_FSEC
        GLO     R7
        STR     RD
SE1:    GLO     R9              ; KCL = the sector / SPC (a power of 2): the clusters to pass
        SHR
        LBZ     SE2
        PLO     R9
        GHI     RA
        SHR
        PHI     RA
        GLO     RA
        SHRC
        PLO     RA
        LBR     SE1
SE2:    LOAD    RD, KCL
        GHI     RA
        STR     RD
        INC     RD
        GLO     RA
        STR     RD
        LOAD    RD, KS_FCLUS
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        LOAD    RD, FAST        ; FAST: the file taken to be in one piece - its cluster is FCLUS + KCL
        LDN     RD
        LBZ     SE3
        LOAD    RD, KCL+1
        SEX     RD
        GLO     RC
        ADD
        PLO     RC
        DEC     RD
        GHI     RC
        ADC
        PHI     RC
        SEX     R2
        LBDF    SE9
        LBR     SE6
; the chain: entry RC of the FAT in the kernel's FATBUF (FATSEC reads FAT sector RC.1 there when it changes), so
; each cluster passed is a few steps, not a FATNEXT call
SE3:    LOAD    RD, KCL         ; R8 = the clusters still to pass
        LDA     RD
        PHI     R8
        LDN     RD
        PLO     R8
        GLO     R8
        LBNZ    SE4
        GHI     R8
        LBZ     SE6
SE4:    GLO     RC              ; a sane cluster (2 .. $FFF6)?
        SMI     2
        GHI     RC
        SMBI    0
        LBNF    SE9
        GLO     RC
        SMI     0F7H
        GHI     RC
        SMBI    0FFH
        LBDF    SE9
        SEP     R4              ; (keeps RC)
        DW      KS_FATSEC
        LBDF    SE9
        LOAD    RD, KCL
        LDA     RD
        PHI     R8
        LDN     RD
        PLO     R8
SE5:    GLO     RC              ; RF = FATBUF + 2 x RC.0
        SHL
        PLO     RF
        LDI     HIGH(KS_FATBUF)
        ADCI    0
        PHI     RF
        GHI     RC              ; R7.0 = this FAT sector
        PLO     R7
        LDA     RF              ; RC = the next cluster
        PLO     RC
        LDN     RF
        PHI     RC
        DEC     R8
        GLO     R8
        LBNZ    SE5A
        GHI     R8
        LBZ     SE5B
SE5A:   GHI     RC              ; still in this FAT sector: on
        STR     R2
        GLO     R7
        XOR
        LBZ     SE5
SE5B:   LOAD    RD, KCL         ; another FAT sector (or the end)
        GHI     R8
        STR     RD
        INC     RD
        GLO     R8
        STR     RD
        LBR     SE3
SE6:    LOAD    RD, KS_FCLUS
        GHI     RC
        STR     RD
        INC     RD
        GLO     RC
        STR     RD
        LOAD    RD, SEKS        ; FREM - the sector x 512: the bytes are 0, s0 << 1, s1 << 1 | s0 >> 7, s1 >> 7
        LDA     RD
        PHI     R9
        LDN     RD
        PLO     R9
        LOAD    RF, T3
        GLO     R9
        SHL
        STR     RF
        INC     RF
        GHI     R9
        SHLC
        STR     RF
        INC     RF
        LDI     0
        SHLC
        STR     RF
        LOAD    RF, T3
        LOAD    RD, KS_FREM+2
        SEX     RF
        LDN     RD
        SM
        STR     RD
        DEC     RD
        INC     RF
        LDN     RD
        SMB
        STR     RD
        DEC     RD
        INC     RF
        LDN     RD
        SMB
        STR     RD
        SEX     R2
        LBNF    SE9             ; past its end
        SEP     R4
        DW      FILL
        LBDF    SE9
        LOAD    RD, SEKO        ; BPTR + SEKO, BCNT - SEKO
        LDA     RD
        PHI     RA
        LDN     RD
        PLO     RA
        LOAD    RD, BPTR+1
        SEX     RD
        GLO     RA
        ADD
        STR     RD
        DEC     RD
        GHI     RA
        ADC
        STR     RD
        LOAD    RD, BCNT+1
        GLO     RA
        SD
        STR     RD
        DEC     RD
        GHI     RA
        SDB
        STR     RD
        SEX     R2
        LBNF    SE9
        LDI     0
        SHR
        SEP     R5
SE9:    LDI     1
        SHR
        SEP     R5
; FILL: the file's next sector: BPTR = DATBUF, BCNT = its bytes; DF = 1 at the end (or it failed)
FILL:   SEP     R4
        DW      KS_FREAD
        LBDF    FI9
        LOAD    RD, BCNT
        GHI     RC
        STR     RD
        INC     RD
        GLO     RC
        STR     RD
        LOAD    RD, BPTR
        LDI     HIGH(KS_DATBUF)
        STR     RD
        INC     RD
        LDI     LOW(KS_DATBUF)
        STR     RD
        LDI     0
        SHR
        SEP     R5
FI9:    LDI     1
        SHR
        SEP     R5
; GETB: the file's next byte -> D; DF = 1 at its end
GETB:   LOAD    RD, BCNT
        LDA     RD
        STR     R2
        LDN     RD
        OR
        LBNZ    GB1
        SEP     R4
        DW      FILL
        LBDF    GB9
GB1:    LOAD    RD, BCNT+1      ; BCNT - 1
        LDN     RD
        SMI     1
        STR     RD
        DEC     RD
        LDN     RD
        SMBI    0
        STR     RD
        LOAD    RD, BPTR        ; the byte, BPTR + 1
        LDA     RD
        PHI     RF
        LDN     RD
        PLO     RF
        LDA     RF
        PLO     R8
        GLO     RF
        STR     RD
        DEC     RD
        GHI     RF
        STR     RD
        LDI     0               ; DF = 0, D = the byte
        SHR
        GLO     R8
        SEP     R5
GB9:    LDI     1
        SHR
        SEP     R5
; GETLN: the next line -> LBUF, 0-ended, CR left out; DF = 1 if the file ended first
GETLN:  LOAD    RA, LBUF
GL1:    LOAD    RD, BCNT        ; RC = BCNT, RF = BPTR
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        LOAD    RD, BPTR
        LDA     RD
        PHI     RF
        LDN     RD
        PLO     RF
GL2:    GHI     RC
        LBNZ    GL3
        GLO     RC
        LBNZ    GL3
        LOAD    RD, LP          ; empty: the next sector (RA kept)
        GHI     RA
        STR     RD
        INC     RD
        GLO     RA
        STR     RD
        SEP     R4
        DW      FILL
        LBDF    GL9
        LOAD    RD, LP
        LDA     RD
        PHI     RA
        LDN     RD
        PLO     RA
        LBR     GL1
GL3:    DEC     RC
        LDA     RF
        PLO     R9
        XRI     0AH
        LBZ     GL5
        GLO     R9
        XRI     0DH
        LBZ     GL2
        GHI     RA              ; full: the rest left out
        XRI     HIGH(LEND)
        LBZ     GL2
        GLO     R9
        STR     RA
        INC     RA
        LBR     GL2
GL5:    LDI     0
        STR     RA
        LOAD    RD, BCNT
        GHI     RC
        STR     RD
        INC     RD
        GLO     RC
        STR     RD
        LOAD    RD, BPTR
        GHI     RF
        STR     RD
        INC     RD
        GLO     RF
        STR     RD
        LDI     0
        SHR
        SEP     R5
GL9:    LDI     1
        SHR
        SEP     R5
; NL: a new line, and a pause after each 22 (not when the output goes to a file): Q, Esc or Ctrl-C stops
NL:     SEP     R4
        DW      K_PCRLF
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
        DB      0DH,'                                   ',0DH,0
        GLO     R9
        ANI     0DFH
        XRI     'Q'
        LBZ     K_MAIN
        GLO     R9
        XRI     03H
        LBZ     K_MAIN
        GLO     R9
        XRI     1BH
        LBZ     K_MAIN
NL9:    SEP     R5
; SHOW: the text at RF in lines of at most WIDTH, broken at the spaces; D = how far in the later lines go
SHOW:   PLO     R9
        LOAD    RD, INDN
        GLO     R9
        STR     RD
        LOAD    RD, WID
        LDI     WIDTH
        STR     RD
SW1:    GHI     RF              ; RA looks ahead; R8 = the last space it passed (0: none)
        PHI     RA
        GLO     RF
        PLO     RA
        LDI     0
        PHI     R8
        PLO     R8
        LOAD    RD, WID
        LDN     RD
        PLO     RB
SW2:    LDN     RA
        LBZ     SWEND           ; the rest fits
        XRI     ' '
        LBNZ    SW3
        GHI     RA
        PHI     R8
        GLO     RA
        PLO     R8
SW3:    LDA     RA              ; (a UTF-8 letter's later bytes, $80-$BF, take no column)
        ANI     0C0H
        XRI     080H
        LBZ     SW2
        DEC     RB
        GLO     RB
        LBNZ    SW2
SW3A:   LDN     RA              ; (and none is left at the start of the next line)
        ANI     0C0H
        XRI     080H
        LBNZ    SW3B
        INC     RA
        LBR     SW3A
SW3B:   LDN     RA              ; a full line, and a space or the end just after it: all of it goes
        LBZ     SWEND
        XRI     ' '
        LBZ     SW4
        GHI     R8              ; else back to the last space, if there was one
        LBZ     SW4
        PHI     RA
        GLO     R8
        PLO     RA
SW4:    SEP     R4
        DW      PRTO
        SEP     R4
        DW      NL
SW5:    LDN     RF              ; the spaces at the break go
        XRI     ' '
        LBNZ    SW6
        INC     RF
        LBR     SW5
SW6:    LOAD    RD, INDN        ; the next line: in by INDN, that much narrower
        LDN     RD
        PLO     R9
        LOAD    RD, WID
        LDI     WIDTH
        STR     RD
        GLO     R9
        STR     R2
        LDN     RD
        SM
        STR     RD
SW7:    GLO     R9
        LBZ     SW1
        LDI     ' '
        SEP     R4
        DW      F_TYPE
        DEC     R9
        LBR     SW7
SWEND:  SEP     R4
        DW      PRTO
        LBR     NL
; PRTO: RF up to RA, out (RF ends at RA)
PRTO:   GLO     RF
        STR     R2
        GLO     RA
        XOR
        LBNZ    PR1
        GHI     RF
        STR     R2
        GHI     RA
        XOR
        LBZ     PR9
PR1:    LDA     RF
        SEP     R4
        DW      F_TYPE
        LBR     PRTO
PR9:    SEP     R5
IDXN:   DB      '/BIBLE/KJV.IDX',0
        DS      6               ; (room for an 8-letter name)
        INCL    "hold.inc"
PEND:
ARGS:   DS      2
NAMEB:  DS      9
EXTB:   DS      4
TXTN:   DS      2
BOOK1:  DS      2
NBOOK:  DS      1
BK:     DS      22
NPRE:   DS      1
PBOOK:  DS      2
PRT:    DS      1
WB:     DS      2
WLEFT:  DS      1
BNAME:  DS      2
NCH:    DS      1
CHT:    DS      2
COLON:  DS      1
C1:     DS      1
C2:     DS      1
V1:     DS      1
V2:     DS      1
NLEFT:  DS      2
ONE:    DS      1
SKIPC:  DS      1
FIRST:  DS      1
VPTR:   DS      2
CPTR:   DS      2
COL:    DS      1
BLEFT2: DS      1
NXT:    DS      2
SEKS:   DS      2
SEKO:   DS      2
KCL:    DS      2
BDIR:   DS      2
IDXE:   DS      6
TXTE:   DS      6
VTOFF:  DS      3
TOFF:   DS      3
FAST:   DS      1
HAVE:   DS      1
TABO:   DS      2
SKIPW:  DS      2
T3:     DS      3
BPTR:   DS      2
BCNT:   DS      2
LP:     DS      2
LINES:  DS      1
INDN:   DS      1
WID:    DS      1
        ORG     (($ + 255) / 256) * 256
LBUF:   DS      768
LEND:   DS      256             ; (its high byte ends a line that long; never written)
IBUF:   DS      ISIZE
CTAB:   DS      512             ; one book's chapter table (Psalms: 450 bytes)
        END
