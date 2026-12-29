; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; search.asm - SEARCH.PRG: words in the Bible. SEARCH LOVE, SEARCH FAITH HOPE (verses with all of them), SEARCH
; BELIEV* (any word starting BELIEV), SEARCH -c LORD (how many verses only). Each verse is shown as the file has it
; ("John 3:16 For God so loved ..."), wrapped at the words, a pause every 22 lines (not into a file), after a line
; saying how many there are.
; /BIBLE/KJV.WRD (made by BIBLE/make_kjv.py) has every word with the verses it is in. A word is found from its
; directory (every 64th word) and then at most 64 entries; its verses are marked in a map of 31,102 bits (one a
; verse), a second word's in another map, ANDed. Each verse marked is then found as VERSE finds one: its place in the
; text from KJV.IDX's verse table, the text there (first where it would be if KJV.TXT is in one piece, checked: the
; line must have the first word in it; else by its cluster chain).
; SEARCH -b NAME ...: another Bible, /BIBLE/NAME.WRD, NAME.IDX and NAME.TXT (SEARCH -b IRISH GRADH: made by
; BIBLE/make_irish.py). Its text may be UTF-8; its words are kept with no fadas, and a letter with a fada in the
; text ($C3 then $81-$BA: A E I O U) counts as the plain letter. A letter's later bytes take no column when wrapping.
        CPU     1802
        INCL    "ltos.inc"
        INCL    "kapi.inc"
        INCL    "out/ksyms.inc"
WIDTH   EQU     76              ; columns of text
IND     EQU     4               ; a verse's later lines: this far in
MAXW    EQU     6               ; words at most
WLEN    EQU     20              ; a word's room (19 letters and its 0; the Bible's longest has 18)
MAXL    EQU     50              ; words a * may stand for, at most (5 x it < 256)
NBYTE   EQU     3888            ; the map: 31,102 verses, a bit each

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
        LOAD    RD, ARGS        ; the arguments
        GHI     RF
        STR     RD
        INC     RD
        GLO     RF
        STR     RD
        LOAD    RD, LINES       ; nothing shown yet, no words, the whole list
        LDI     0
        STR     RD
        LOAD    RD, NW
        LDI     0
        STR     RD
        LOAD    RD, CONLY
        LDI     0
        STR     RD
        LOAD    RD, FAST
        LDI     0
        STR     RD
        SEP     R4
        DW      KS_MNTCHK
; ---- the words -> WORDS (capitals), PFX (1: a * after it)
        SEP     R4
        DW      ARGRF
PA1:    SEP     R4
        DW      K_SKIPSP
        LDN     RF
        LBZ     PA9
        XRI     '-'
        LBNZ    PA2
        INC     RF              ; -c: how many only
        LDA     RF
        SEP     R4
        DW      UPPER
        XRI     'B'
        LBZ     PAB
        XRI     01H             ; ('B' XOR 'C': now D = it XOR 'C')
        LBNZ    USAGE
        LDN     RF
        LBZ     PA1C
        XRI     ' '
        LBNZ    USAGE
PA1C:   LOAD    RD, CONLY
        LDI     1
        STR     RD
        LBR     PA1
PAB:    SEP     R4              ; -b NAME: another Bible
        DW      BNAMEC
        LBDF    USAGE
        LOAD    RA, WRDN+7
        SEP     R4
        DW      BPATH
        LOAD    RA, IDXN
        SEP     R4
        DW      BPATH
        LOAD    RA, TXTN
        SEP     R4
        DW      BPATH
        LBR     PA1
PA2:    LOAD    RD, NW          ; room for another?
        LDN     RD
        XRI     MAXW
        LBZ     MANYW
        LDN     RD              ; RA = WORDS + NW x WLEN; RB = PFX + NW
        PLO     R7
        LOAD    RA, WORDS
        LOAD    RB, PFX
        GLO     R7
        STR     R2
        GLO     RB
        ADD
        PLO     RB
        GHI     RB
        ADCI    0
        PHI     RB
PA3:    GLO     R7
        LBZ     PA4
        GLO     RA
        ADI     WLEN
        PLO     RA
        GHI     RA
        ADCI    0
        PHI     RA
        DEC     R7
        LBR     PA3
PA4:    LDI     0
        STR     RB
        LDI     WLEN-1          ; R7.0 = room left
        PLO     R7
        LDI     0               ; R7.1 = letters
        PHI     R7
PA5:    LDN     RF
        LBZ     PA7
        XRI     ' '
        LBZ     PA7
        LDN     RF
        XRI     '*'
        LBNZ    PA6
        INC     RF              ; a * ends the word: then a space or the end
        LDN     RF
        LBZ     PA5A
        XRI     ' '
        LBNZ    BADW
PA5A:   LDI     1
        STR     RB
        LBR     PA7
PA6:    LDA     RF
        SEP     R4
        DW      UPPER
        PLO     R8
        SMI     'A'
        LBNF    BADW
        SMI     26
        LBDF    BADW
        GLO     R7
        LBZ     BADW            ; too long
        GLO     R8
        STR     RA
        INC     RA
        DEC     R7
        GHI     R7
        ADI     1
        PHI     R7
        LBR     PA5
PA7:    GHI     R7              ; no letters: not a word
        LBZ     BADW
        LDI     0
        STR     RA
        LOAD    RD, NW
        LDN     RD
        ADI     1
        STR     RD
        LBR     PA1
PA9:    LOAD    RD, NW
        LDN     RD
        LBZ     USAGE
; ---- the files: KJV.WRD (its head), KJV.IDX (where its verse table is), KJV.TXT (there?)
        SEP     R4              ; "Starting up..." (startup.inc)
        DW      STUP
        LOAD    RF, WRDN
        SEP     R4
        DW      OPENF
        LBDF    NOBIB
        LOAD    RD, KS_WDIR     ; its folder: the others are named from there
        LDA     RD
        PHI     RA
        LDN     RD
        PLO     RA
        LOAD    RD, BDIR
        GHI     RA
        STR     RD
        INC     RD
        GLO     RA
        STR     RD
        LOAD    RD, WRDE
        SEP     R4
        DW      SAVEE
        SEP     R4
        DW      BSTART
        LOAD    RA, HEAD        ; its first 11 bytes -> HEAD
        LDI     11
        SEP     R4
        DW      GETN
        LBDF    BADIDX
        LOAD    RF, HEAD
        LOAD    RA, MAGW
        SEP     R4
        DW      SAME4
        LBDF    BADIDX
        LOAD    RF, IDXN
        SEP     R4
        DW      OPENT
        LBDF    NOBIB
        LOAD    RD, IDXE
        SEP     R4
        DW      SAVEE
        SEP     R4
        DW      BSTART
        LOAD    RA, HEAD        ; 'BIDX', the books, the head's length, the verse table's place
        LDI     10
        SEP     R4
        DW      GETN
        LBDF    BADIDX
        LOAD    RF, HEAD
        LOAD    RA, MAGI
        SEP     R4
        DW      SAME4
        LBDF    BADIDX
        LOAD    RF, HEAD+7
        LOAD    RD, VTOFF
        LDA     RF
        STR     RD
        INC     RD
        LDA     RF
        STR     RD
        INC     RD
        LDN     RF
        STR     RD
        LOAD    RF, TXTN
        SEP     R4
        DW      OPENT
        LBDF    NOBIB
        LOAD    RD, TXTE
        SEP     R4
        DW      SAVEE
        LOAD    RF, WRDN        ; KJV.WRD's head again (HEAD was used for KJV.IDX's): its words and directory
        LOAD    RD, WRDE
        SEP     R4
        DW      REOPEN
        SEP     R4
        DW      BSTART
        LOAD    RA, HEAD
        LDI     11
        SEP     R4
        DW      GETN
        LBDF    BADIDX
; ---- each word: its verses marked (the first word's in MAPA; each other's in MAPB, then MAPA = MAPA AND MAPB)
        LOAD    RD, CUR
        LDI     0
        STR     RD
WL1:    LOAD    RD, CUR         ; WP = WORDS + CUR x WLEN; ISP = PFX[CUR]
        LDN     RD
        PLO     R7
        LOAD    RA, WORDS
        LOAD    RB, PFX
        GLO     R7
        STR     R2
        GLO     RB
        ADD
        PLO     RB
        GHI     RB
        ADCI    0
        PHI     RB
WL2:    GLO     R7
        LBZ     WL3
        GLO     RA
        ADI     WLEN
        PLO     RA
        GHI     RA
        ADCI    0
        PHI     RA
        DEC     R7
        LBR     WL2
WL3:    LDN     RB
        PLO     R7
        LOAD    RD, ISP
        GLO     R7
        STR     RD
        LOAD    RD, WP
        GHI     RA
        STR     RD
        INC     RD
        GLO     RA
        STR     RD
        LOAD    RD, CUR         ; TGT = MAPA for the first, else MAPB
        LDN     RD
        LBNZ    WL4
        LOAD    RA, MAPA
        LBR     WL5
WL4:    LOAD    RA, MAPB
WL5:    LOAD    RD, TGT
        GHI     RA
        STR     RD
        INC     RD
        GLO     RA
        STR     RD
        SEP     R4              ; the map cleared
        DW      CLEAR
        SEP     R4              ; its entries -> LST, NLST
        DW      FINDW
        LOAD    RD, NLST
        LDN     RD
        LBZ     NOWORD
        LOAD    RD, LI          ; each: its verses marked
        LDI     0
        STR     RD
WL6:    SEP     R4
        DW      MARK
        LOAD    RD, LI
        LDN     RD
        ADI     1
        STR     RD
        STR     R2
        LOAD    RD, NLST
        LDN     RD
        XOR
        LBNZ    WL6
        LOAD    RD, CUR
        LDN     RD
        LBZ     WL7
        SEP     R4
        DW      ANDMAP
WL7:    LOAD    RD, CUR
        LDN     RD
        ADI     1
        STR     RD
        STR     R2
        LOAD    RD, NW
        LDN     RD
        XOR
        LBNZ    WL1
; ---- how many: "n verses"
        SEP     R4
        DW      POPCNT          ; -> RD
        GLO     RD
        LBNZ    CT1
        GHI     RD
        LBZ     NONE
CT1:    SEP     R4              ; ("Starting up..." rubbed out)
        DW      STUPE
        SEP     R4              ; the output from here on: where the line said (hold.inc)
        DW      GOUTO
        LOAD    RA, TOTAL
        GHI     RD
        STR     RA
        INC     RA
        GLO     RD
        STR     RA
        SEP     R4
        DW      K_PDEC
        SEP     R4
        DW      K_PIN
        DB      ' verse',0
        LOAD    RA, TOTAL
        LDA     RA
        LBNZ    CT2
        LDN     RA
        XRI     1
        LBZ     CT3
CT2:    LDI     's'
        SEP     R4
        DW      F_TYPE
CT3:    SEP     R4
        DW      NL
        LOAD    RD, CONLY
        LDN     RD
        LBNZ    DONE
; ---- each verse marked, in order
        LOAD    RD, SCANP
        LDI     HIGH(MAPA)
        STR     RD
        INC     RD
        LDI     LOW(MAPA)
        STR     RD
OL1:    LOAD    RD, SCANP       ; RA = SCANP; at the map's end: done
        LDA     RD
        PHI     RA
        LDN     RD
        PLO     RA
        GLO     RA
        XRI     LOW(MAPA + NBYTE)
        LBNZ    OL2
        GHI     RA
        XRI     HIGH(MAPA + NBYTE)
        LBZ     DONE
OL2:    LDN     RA
        LBNZ    OL3
        INC     RA              ; (a run of 0 bytes, quickly)
        GLO     RA
        XRI     LOW(MAPA + NBYTE)
        LBNZ    OL2
        GHI     RA
        XRI     HIGH(MAPA + NBYTE)
        LBNZ    OL2
        LBR     DONE
OL3:    PLO     R7              ; BYTEV = it; K = 0
        LOAD    RD, SCANP
        GHI     RA
        STR     RD
        INC     RD
        GLO     RA
        STR     RD
        LOAD    RD, BYTEV
        GLO     R7
        STR     RD
        LOAD    RD, KBIT
        LDI     0
        STR     RD
OL4:    LOAD    RD, BYTEV
        LDN     RD
        LBZ     OL6
        SHR
        STR     RD
        LBNF    OL5
        SEP     R4              ; verse SCANP - MAPA) x 8 + K
        DW      SHOWV
OL5:    LOAD    RD, KBIT
        LDN     RD
        ADI     1
        STR     RD
        LBR     OL4
OL6:    LOAD    RD, SCANP+1
        LDN     RD
        ADI     1
        STR     RD
        DEC     RD
        LDN     RD
        ADCI    0
        STR     RD
        LBR     OL1
DONE:   SEP     R5

; ---- messages
USAGE:  SEP     R4
        DW      K_PIN
        DB      'SEARCH word [word ...] - the verses of the Bible (KJV) with all those words',0DH,0AH
        DB      '  SEARCH LOVE     SEARCH FAITH HOPE CHARITY     SEARCH BELIEV*  (any word starting BELIEV)',0DH,0AH
        DB      '  SEARCH -c LORD  how many verses only',0DH,0AH
        DB      '  SEARCH -b IRISH GRADH   another Bible: /BIBLE/IRISH.WRD, IRISH.IDX and IRISH.TXT',0DH,0AH,0
        SEP     R5
NOBIB:  SEP     R4
        DW      STUPE
        SEP     R4
        DW      K_PIN
        DB      'The Bible is not on this card: SEARCH needs ',0
        SEP     R4
        DW      FNAMES
        SEP     R4
        DW      K_PIN
        DB      '.',0DH,0AH,0
        LBR     FAIL
BADIDX: SEP     R4
        DW      STUPE
        SEP     R4
        DW      FNAMES
        SEP     R4
        DW      K_PIN
        DB      ': one is not right - make them again (BIBLE/make_kjv.py).',0DH,0AH,0
        LBR     FAIL
; FNAMES: "/BIBLE/KJV.TXT, KJV.IDX and KJV.WRD" (or the -b name's)
FNAMES: SEP     R4
        DW      K_PIN
        DB      '/BIBLE/',0
        LOAD    RF, TXTN
        SEP     R4
        DW      PSTR
        SEP     R4
        DW      K_PIN
        DB      ', ',0
        LOAD    RF, IDXN
        SEP     R4
        DW      PSTR
        SEP     R4
        DW      K_PIN
        DB      ' and ',0
        LOAD    RF, WRDN+7
        SEP     R4
        DW      PSTR
        SEP     R5
BROKEN: SEP     R4
        DW      K_PIN
        DB      'A verse could not be read: /BIBLE/',0
        LOAD    RF, TXTN
        SEP     R4
        DW      PSTR
        SEP     R4
        DW      K_PIN
        DB      ' is not as ',0
        LOAD    RF, IDXN
        SEP     R4
        DW      PSTR
        SEP     R4
        DW      K_PIN
        DB      ' says.',0DH,0AH,0
        LBR     FAIL
BADW:   SEP     R4
        DW      K_PIN
        DB      'Words are letters, with a * at the end for any ending (SEARCH BELIEV*).',0DH,0AH,0
        LBR     FAIL
MANYW:  SEP     R4
        DW      K_PIN
        DB      'At most 6 words.',0DH,0AH,0
        LBR     FAIL
MANYL:  SEP     R4
        DW      K_PIN
        DB      'Too many words start with ',0
        SEP     R4
        DW      WPOUT
        SEP     R4
        DW      K_PIN
        DB      ' - give more letters.',0DH,0AH,0
        LBR     FAIL
NOWORD: SEP     R4
        DW      STUPE
        SEP     R4              ; an answer, not a failure: the file emptied (GOUTO), this on the screen
        DW      GOUTO
        SEP     R4
        DW      K_TTYON
        LOAD    RD, ISP
        LDN     RD
        LBNZ    NW2
        SEP     R4
        DW      K_PIN
        DB      'No verse has ',0
        SEP     R4
        DW      WPOUT
        LBR     NW3
NW2:    SEP     R4
        DW      K_PIN
        DB      'No word starts with ',0
        SEP     R4
        DW      WPOUT
NW3:    SEP     R4
        DW      K_PIN
        DB      '.',0DH,0AH,0
        LBR     FAIL
NONE:   SEP     R4
        DW      STUPE
        SEP     R4              ; an answer, not a failure: the file emptied (GOUTO), this on the screen
        DW      GOUTO
        SEP     R4
        DW      K_TTYON
        SEP     R4
        DW      K_PIN
        DB      'No verse has them all.',0DH,0AH,0
FAIL:   LOAD    RD, K_STAT      ; (from any depth: back to the prompt, $? = 1)
        LDI     1
        STR     RD
        LBR     K_MAIN
OLD:    SEP     R4
        DW      K_PIN
        DB      'Not for this kernel - install LTOS again.',0DH,0AH,0
        SEP     R5
; WPOUT: the word at WP out
WPOUT:  LOAD    RD, WP
        LDA     RD
        PHI     RF
        LDN     RD
        PLO     RF
        LBR     PSTR

; ==== SEARCH's routines
; BSTART: the file just opened is read from its start (GETB fills from it)
BSTART: LOAD    RD, BCNT
        LDI     0
        STR     RD
        INC     RD
        STR     RD
        SEP     R5
; GETN: D bytes of the file -> RA on; DF = 1 if it ended first. (FREAD may change any register: the count and
; the place are kept in memory.)
GETN:   PLO     R7
        LOAD    RD, GNC
        GLO     R7
        STR     RD
        LOAD    RD, GNP
        GHI     RA
        STR     RD
        INC     RD
        GLO     RA
        STR     RD
GN1:    SEP     R4
        DW      GETB
        LBDF    GN9
        PLO     R7
        LOAD    RD, GNP
        LDA     RD
        PHI     RA
        LDN     RD
        PLO     RA
        GLO     R7
        STR     RA
        INC     RA
        GLO     RA
        STR     RD
        DEC     RD
        GHI     RA
        STR     RD
        LOAD    RD, GNC
        LDN     RD
        SMI     1
        STR     RD
        LBNZ    GN1
        SHR                     ; (D = 0: DF = 0)
GN9:    SEP     R5
; GETZ: the file's bytes -> RA on, to and with a 0 (24 at most); DF = 1 if it ended first or there was no 0
GETZ:   LDI     24
        SEP     R4
        DW      GZ0
        SEP     R5
GZ0:    PLO     R7              ; as GETN, but it stops after a 0
        LOAD    RD, GNC
        GLO     R7
        STR     RD
        LOAD    RD, GNP
        GHI     RA
        STR     RD
        INC     RD
        GLO     RA
        STR     RD
GZ1:    SEP     R4
        DW      GETB
        LBDF    GZ9
        PLO     R7
        LOAD    RD, GNP
        LDA     RD
        PHI     RA
        LDN     RD
        PLO     RA
        GLO     R7
        STR     RA
        INC     RA
        GLO     RA
        STR     RD
        DEC     RD
        GHI     RA
        STR     RD
        GLO     R7
        LBZ     GZ8
        LOAD    RD, GNC
        LDN     RD
        SMI     1
        STR     RD
        LBNZ    GZ1
        LDI     1
        SHR
        SEP     R5
GZ8:    SHR
GZ9:    SEP     R5
; SAME4: 4 bytes at RF the same as at RA? DF = 0 if so
SAME4:  LDI     4
        PLO     R7
SM1:    LDA     RA
        STR     R2
        LDA     RF
        XOR
        LBNZ    SM9
        DEC     R7
        GLO     R7
        LBNZ    SM1
        SHR
        SEP     R5
SM9:    LDI     1
        SHR
        SEP     R5
; CLEAR: the map at TGT to 0
CLEAR:  LOAD    RD, TGT
        LDA     RD
        PHI     RA
        LDN     RD
        PLO     RA
        LOAD    RC, NBYTE
CL1:    LDI     0
        STR     RA
        INC     RA
        DEC     RC
        GLO     RC
        LBNZ    CL1
        GHI     RC
        LBNZ    CL1
        SEP     R5
; ANDMAP: MAPA = MAPA AND MAPB
ANDMAP: LOAD    RA, MAPA
        LOAD    RB, MAPB
        LOAD    RC, NBYTE
AM1:    LDA     RB
        STR     R2
        LDN     RA
        AND
        STR     RA
        INC     RA
        DEC     RC
        GLO     RC
        LBNZ    AM1
        GHI     RC
        LBNZ    AM1
        SEP     R5
; POPCNT: the bits set in MAPA -> RD
POPCNT: LOAD    RA, MAPA
        LOAD    RC, NBYTE
        LDI     0
        PHI     RD
        PLO     RD
PC1:    LDA     RA
PC2:    LBZ     PC3
        PLO     R7              ; x AND (x - 1): its lowest bit off
        SMI     1
        STR     R2
        GLO     R7
        AND
        INC     RD
        LBR     PC2
PC3:    DEC     RC
        GLO     RC
        LBNZ    PC1
        GHI     RC
        LBNZ    PC1
        SEP     R5
; FINDW: the word at WP (ISP: or every word starting so) in KJV.WRD -> LST (each: its list's place, 3 bytes; its
; verses, 2), NLST. The file is read here with RF and RC in registers (the byte reader inline, REFIL at a sector's
; end): a call for every byte would take seconds.
FINDW:  LOAD    RD, NLST
        LDI     0
        STR     RD
        LOAD    RD, WP          ; QB = its first 12 letters, 0s after
        LDA     RD
        PHI     RF
        LDN     RD
        PLO     RF
        LOAD    RA, QB
        LDI     12
        PLO     R7
FW1:    LDN     RF
        STR     RA
        INC     RA
        LBZ     FW2
        INC     RF
FW2:    DEC     R7
        GLO     R7
        LBNZ    FW1
        LOAD    RD, WRDE        ; the directory, from byte 16
        SEP     R4
        DW      REOPEN
        LOAD    RD, SEKS
        LDI     0
        STR     RD
        INC     RD
        STR     RD
        INC     RD
        STR     RD
        INC     RD
        LDI     16
        STR     RD
        LOAD    RD, FAST
        LDI     0
        STR     RD
        SEP     R4
        DW      SEEK
        LBDF    BADIDX
        SEP     R4
        DW      RDREG
        LDI     0               ; R9 = the entries read
        PHI     R9
        PLO     R9
FW3:    LOAD    RA, QB          ; its 12 letters against QB: R8.0 = 0 the same so far, 1 more, 2 less
        LDI     12
        PHI     R8
        LDI     0
        PLO     R8
FW4:    GHI     RC              ; (the next byte -> D: RF in the sector, RC left in it; REFIL for another)
        LBNZ    $+10
        GLO     RC
        LBNZ    $+6
        SEP     R4
        DW      REFIL
        DEC     RC
        LDA     RF
        PLO     R7
        GLO     R8
        LBNZ    FW4B            ; decided already
        LDN     RA
        STR     R2
        GLO     R7
        SM
        LBZ     FW4B
        LDI     1
        LBDF    FW4A
        LDI     2
FW4A:   PLO     R8
FW4B:   INC     RA
        GHI     R8
        SMI     1
        PHI     R8
        LBNZ    FW4
        LOAD    RD, PL          ; its place -> PL
        GHI     RC              ; (the next byte -> D: RF in the sector, RC left in it; REFIL for another)
        LBNZ    $+10
        GLO     RC
        LBNZ    $+6
        SEP     R4
        DW      REFIL
        DEC     RC
        LDA     RF
        STR     RD
        INC     RD
        GHI     RC              ; (the next byte -> D: RF in the sector, RC left in it; REFIL for another)
        LBNZ    $+10
        GLO     RC
        LBNZ    $+6
        SEP     R4
        DW      REFIL
        DEC     RC
        LDA     RF
        STR     RD
        INC     RD
        GHI     RC              ; (the next byte -> D: RF in the sector, RC left in it; REFIL for another)
        LBNZ    $+10
        GLO     RC
        LBNZ    $+6
        SEP     R4
        DW      REFIL
        DEC     RC
        LDA     RF
        STR     RD
        GLO     R9              ; the first: taken; else its letters >= the word's: the word is in the block before
        LBNZ    FW5
        GHI     R9
        LBZ     FW6
FW5:    GLO     R8
        XRI     2
        LBNZ    FW8
FW6:    LOAD    RA, PL          ; PREV = PL
        LOAD    RD, PREV
        LDA     RA
        STR     RD
        INC     RD
        LDA     RA
        STR     RD
        INC     RD
        LDN     RA
        STR     RD
        INC     R9              ; all read? (HEAD+6: the directory's entries)
        LOAD    RD, HEAD+7
        LDN     RD
        STR     R2
        GLO     R9
        XOR
        LBNZ    FW3
        LOAD    RD, HEAD+6
        LDN     RD
        STR     R2
        GHI     R9
        XOR
        LBNZ    FW3
FW8:    DEC     R9              ; REM = the words - (entries read - 1) x 64: the entries from that block on
        LDI     6
        PLO     R7
FW9:    GLO     R9
        SHL
        PLO     R9
        GHI     R9
        SHLC
        PHI     R9
        DEC     R7
        GLO     R7
        LBNZ    FW9
        LOAD    RD, HEAD+5
        SEX     RD
        GLO     R9
        SD
        PLO     R9
        DEC     RD
        GHI     R9
        SDB
        PHI     R9
        SEX     R2
        LOAD    RD, REM
        GHI     R9
        STR     RD
        INC     RD
        GLO     R9
        STR     RD
        LOAD    RD, PREV        ; to that entry
        LDA     RD
        PLO     R9
        LDA     RD
        PHI     R8
        LDN     RD
        PLO     R8
        SEP     R4
        DW      PLACE
        LOAD    RD, WRDE        ; (SEEK goes from the file's first cluster)
        SEP     R4
        DW      REOPEN
        SEP     R4
        DW      SEEK
        LBDF    BADIDX
        SEP     R4
        DW      RDREG
        LOAD    RD, REM         ; R9 = REM
        LDA     RD
        PHI     R9
        LDN     RD
        PLO     R9
FE1:    GLO     R9              ; none left: done
        LBNZ    FE1A
        GHI     R9
        LBZ     FE9
FE1A:   DEC     R9
        LOAD    RA, EW          ; the word -> EW (0-ended)
FE2:
        GHI     RC              ; (the next byte -> D: RF in the sector, RC left in it; REFIL for another)
        LBNZ    $+10
        GLO     RC
        LBNZ    $+6
        SEP     R4
        DW      REFIL
        DEC     RC
        LDA     RF
        STR     RA
        INC     RA
        LBZ     FE3
        GLO     RA
        XRI     LOW(EW + 24)
        LBNZ    FE2
        LBR     BADIDX
FE3:    LOAD    RD, EC          ; its verses and its list's place -> EC
        GHI     RC              ; (the next byte -> D: RF in the sector, RC left in it; REFIL for another)
        LBNZ    $+10
        GLO     RC
        LBNZ    $+6
        SEP     R4
        DW      REFIL
        DEC     RC
        LDA     RF
        STR     RD
        INC     RD
        GHI     RC              ; (the next byte -> D: RF in the sector, RC left in it; REFIL for another)
        LBNZ    $+10
        GLO     RC
        LBNZ    $+6
        SEP     R4
        DW      REFIL
        DEC     RC
        LDA     RF
        STR     RD
        INC     RD
        GHI     RC              ; (the next byte -> D: RF in the sector, RC left in it; REFIL for another)
        LBNZ    $+10
        GLO     RC
        LBNZ    $+6
        SEP     R4
        DW      REFIL
        DEC     RC
        LDA     RF
        STR     RD
        INC     RD
        GHI     RC              ; (the next byte -> D: RF in the sector, RC left in it; REFIL for another)
        LBNZ    $+10
        GLO     RC
        LBNZ    $+6
        SEP     R4
        DW      REFIL
        DEC     RC
        LDA     RF
        STR     RD
        INC     RD
        GHI     RC              ; (the next byte -> D: RF in the sector, RC left in it; REFIL for another)
        LBNZ    $+10
        GLO     RC
        LBNZ    $+6
        SEP     R4
        DW      REFIL
        DEC     RC
        LDA     RF
        STR     RD
        LOAD    RD, WP          ; RB = the word asked for, RA = this one
        LDA     RD
        PHI     RB
        LDN     RD
        PLO     RB
        LOAD    RA, EW
        LOAD    RD, ISP
        LDN     RD
        LBZ     FE6
FE5:    LDA     RB              ; a *: does this one start so?
        LBZ     FE7             ; yes
        STR     R2
        LDA     RA
        SM
        LBZ     FE5
        LBDF    FE9             ; past them: done
        LBR     FE1             ; before them: on
FE6:    LDA     RB              ; the word itself?
        STR     R2
        LDA     RA
        SM
        LBNZ    FE6A
        LDN     R2
        LBNZ    FE6
        LBR     FE7             ; the same
FE6A:   LBDF    FE9             ; past it: not there
        LBR     FE1
FE7:    LOAD    RD, NLST        ; it: into LST
        LDN     RD
        XRI     MAXL
        LBZ     MANYL
        LDN     RD
        PLO     R7
        ADI     1
        STR     RD
        GLO     R7              ; RA = LST + 5 x it
        SHL
        SHL
        STR     R2
        GLO     R7
        ADD
        ADI     LOW(LST)
        PLO     RA
        LDI     HIGH(LST)
        ADCI    0
        PHI     RA
        LOAD    RD, EC+2        ; place, then verses
        LDA     RD
        STR     RA
        INC     RA
        LDA     RD
        STR     RA
        INC     RA
        LDA     RD
        STR     RA
        INC     RA
        LOAD    RD, EC
        LDA     RD
        STR     RA
        INC     RA
        LDN     RD
        STR     RA
        LOAD    RD, ISP         ; a * goes on; one word is found
        LDN     RD
        LBNZ    FE1
FE9:    SEP     R5
; MARK: LST entry LI: its verses marked in the map at TGT. Inline reading as FINDW's; RA = the verse, RB = the
; verses left, R9 = the map.
MARK:   LOAD    RD, LI          ; RA = LST + 5 x LI
        LDN     RD
        PLO     R7
        SHL
        SHL
        STR     R2
        GLO     R7
        ADD
        ADI     LOW(LST)
        PLO     RA
        LDI     HIGH(LST)
        ADCI    0
        PHI     RA
        LDA     RA              ; its place
        PLO     R9
        LDA     RA
        PHI     R8
        LDA     RA
        PLO     R8
        LOAD    RD, PCNT        ; its verses
        LDA     RA
        STR     RD
        INC     RD
        LDN     RA
        STR     RD
        SEP     R4
        DW      PLACE
        LOAD    RD, WRDE
        SEP     R4
        DW      REOPEN
        SEP     R4
        DW      SEEK
        LBDF    BADIDX
        SEP     R4
        DW      RDREG
        LOAD    RD, PCNT        ; RB = the verses
        LDA     RD
        PHI     RB
        LDN     RD
        PLO     RB
        LOAD    RD, TGT         ; R9 = the map
        LDA     RD
        PHI     R9
        LDN     RD
        PLO     R9
        LDI     0FFH            ; RA = the verse before the first: -1
        PHI     RA
        PLO     RA
MK1:    GLO     RB              ; none left: done
        LBNZ    MK1A
        GHI     RB
        LBZ     MK9
MK1A:   DEC     RB
        GHI     RC              ; (the next byte -> D: RF in the sector, RC left in it; REFIL for another)
        LBNZ    $+10
        GLO     RC
        LBNZ    $+6
        SEP     R4
        DW      REFIL
        DEC     RC
        LDA     RF
        PLO     R7              ; the step: 1 byte, or $80 + 7 bits and 8
        ANI     80H
        LBZ     MK2
        GLO     R7
        ANI     7FH
        PHI     R7
        GHI     RC              ; (the next byte -> D: RF in the sector, RC left in it; REFIL for another)
        LBNZ    $+10
        GLO     RC
        LBNZ    $+6
        SEP     R4
        DW      REFIL
        DEC     RC
        LDA     RF
        PLO     R7
        LBR     MK3
MK2:    PHI     R7              ; (D = 0)
MK3:    GLO     R7              ; RA + the step
        STR     R2
        GLO     RA
        ADD
        PLO     RA
        GHI     R7
        STR     R2
        GHI     RA
        ADC
        PHI     RA
        GLO     RA              ; its bit's mask -> R8.0: BITS + (RA AND 7)
        ANI     7
        ADI     LOW(BITS)
        PLO     RD
        LDI     HIGH(BITS)
        ADCI    0
        PHI     RD
        LDN     RD
        PLO     R8
        GHI     RA              ; RD = R9 + RA / 8
        SHR
        PHI     RD
        GLO     RA
        SHRC
        PLO     RD
        GHI     RD
        SHR
        PHI     RD
        GLO     RD
        SHRC
        PLO     RD
        GHI     RD
        SHR
        PHI     RD
        GLO     RD
        SHRC
        STR     R2
        GLO     R9
        ADD
        PLO     RD
        GHI     RD
        STR     R2
        GHI     R9
        ADC
        PHI     RD
        GLO     R8
        STR     R2
        LDN     RD
        OR
        STR     RD
        LBR     MK1
MK9:    SEP     R5
; RDREG: RF = BPTR, RC = BCNT (the inline reader's registers, after SEEK)
RDREG:  LOAD    RD, BPTR
        LDA     RD
        PHI     RF
        LDN     RD
        PLO     RF
        LOAD    RD, BCNT
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        SEP     R5
; REFIL: the inline reader's next sector: RF = it, RC = its bytes. RA RB R7 R8 R9 RD kept (FREAD may change any).
; At the file's end: the index is not right.
REFIL:  LOAD    RF, SAVR
        GHI     RA
        STR     RF
        INC     RF
        GLO     RA
        STR     RF
        INC     RF
        GHI     RB
        STR     RF
        INC     RF
        GLO     RB
        STR     RF
        INC     RF
        GHI     R7
        STR     RF
        INC     RF
        GLO     R7
        STR     RF
        INC     RF
        GHI     R8
        STR     RF
        INC     RF
        GLO     R8
        STR     RF
        INC     RF
        GHI     R9
        STR     RF
        INC     RF
        GLO     R9
        STR     RF
        INC     RF
        GHI     RD
        STR     RF
        INC     RF
        GLO     RD
        STR     RF
        SEP     R4
        DW      FILL
        LBDF    BADIDX
        LOAD    RF, SAVR
        LDA     RF
        PHI     RA
        LDA     RF
        PLO     RA
        LDA     RF
        PHI     RB
        LDA     RF
        PLO     RB
        LDA     RF
        PHI     R7
        LDA     RF
        PLO     R7
        LDA     RF
        PHI     R8
        LDA     RF
        PLO     R8
        LDA     RF
        PHI     R9
        LDA     RF
        PLO     R9
        LDA     RF
        PHI     RD
        LDN     RF
        PLO     RD
        LBR     RDREG
BITS:   DB      01H, 02H, 04H, 08H, 10H, 20H, 40H, 80H
; SHOWV: verse (SCANP - MAPA) x 8 + KBIT: its place from KJV.IDX's verse table, its line from KJV.TXT, shown
SHOWV:  LOAD    RD, SCANP       ; RA = (SCANP - MAPA) x 8 + KBIT
        LDA     RD
        PHI     RA
        LDN     RD
        SMI     LOW(MAPA)
        PLO     RA
        GHI     RA
        SMBI    HIGH(MAPA)
        PHI     RA
        LDI     3
        PLO     R7
SV0:    GLO     RA
        SHL
        PLO     RA
        GHI     RA
        SHLC
        PHI     RA
        DEC     R7
        GLO     R7
        LBNZ    SV0
        LOAD    RD, KBIT
        LDN     RD
        STR     R2
        GLO     RA
        ADD
        PLO     RA
        LOAD    RD, T3          ; T3 = RA x 3 = RA + RA x 2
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
        STR     RD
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
        LOAD    RD, VTOFF+2     ; + VTOFF -> R9.0:R8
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
        SEP     R4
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
SV1:    LOAD    RD, TOFF
        LDA     RD
        PLO     R9
        LDA     RD
        PHI     R8
        LDN     RD
        PLO     R8
        SEP     R4
        DW      PLACE
        LOAD    RD, TXTE
        SEP     R4
        DW      REOPEN
        SEP     R4
        DW      SEEK
        LBDF    SV2
        SEP     R4
        DW      GETLN
        LBDF    SV2
        SEP     R4
        DW      HASW
        LBNF    SV3
SV2:    LOAD    RD, FAST        ; not there: by the chain (once)
        LDN     RD
        LBZ     BROKEN
        LDI     0
        STR     RD
        LBR     SV1
SV3:    LOAD    RF, LBUF
        LDI     IND
        LBR     SHOW
; HASW: does LBUF have the first word (any case) in it? DF = 0 if so
HASW:   LOAD    RA, LBUF
HW1:    LDN     RA
        LBZ     HW9
        GHI     RA
        PHI     RB
        GLO     RA
        PLO     RB
        LOAD    RF, WORDS
HW2:    LDA     RF
        LBZ     HW8
        PLO     R7
        LDA     RB
        XRI     0C3H
        LBNZ    HW3
        LDA     RB              ; a UTF-8 letter with a fada ($C3 $81-$BA): its plain letter
        ANI     0DFH
        PLO     R8
        XRI     081H
        LBZ     HWA
        GLO     R8
        XRI     089H
        LBZ     HWE
        GLO     R8
        XRI     08DH
        LBZ     HWI
        GLO     R8
        XRI     093H
        LBZ     HWO
        GLO     R8
        XRI     09AH
        LBZ     HWU
        LDI     '?'
        LBR     HW4
HWA:    LDI     'A'
        LBR     HW4
HWE:    LDI     'E'
        LBR     HW4
HWI:    LDI     'I'
        LBR     HW4
HWO:    LDI     'O'
        LBR     HW4
HWU:    LDI     'U'
        LBR     HW4
HW3:    XRI     0C3H
        SEP     R4
        DW      UPPER
HW4:    STR     R2
        GLO     R7
        XOR
        LBZ     HW2
        INC     RA
        LBR     HW1
HW8:    SHR                     ; (D = 0: DF = 0)
        SEP     R5
HW9:    LDI     1
        SHR
        SEP     R5

; ==== from VERSE (verse.asm), the same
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
WRDN:   DB      '/BIBLE/KJV.WRD',0
        DS      6               ; (room for an 8-letter name)
IDXN:   DB      'KJV.IDX',0
        DS      6
TXTN:   DB      'KJV.TXT',0
        DS      6
MAGW:   DB      'BWRD'
MAGI:   DB      'BIDX'
        INCL    "hold.inc"
        INCL    "startup.inc"
PEND:
ARGS:   DS      2
NAMEB:  DS      9
EXTB:   DS      4
NW:     DS      1
CONLY:  DS      1
CUR:    DS      1
ISP:    DS      1
WP:     DS      2
TGT:    DS      2
NLST:   DS      1
LI:     DS      1
DJ:     DS      2
REM:    DS      2
PREV:   DS      3
PL:     DS      3
SAVR:   DS      12
PCNT:   DS      2
VCUR:   DS      2
STEPH:  DS      1
TOTAL:  DS      2
SCANP:  DS      2
BYTEV:  DS      1
KBIT:   DS      1
GNC:    DS      1
GNP:    DS      2
HEAD:   DS      11
QB:     DS      12
KEYB:   DS      15
EW:     DS      24
EC:     DS      5
WORDS:  DS      MAXW * WLEN
PFX:    DS      MAXW
LST:    DS      MAXL * 5
SEKS:   DS      2
SEKO:   DS      2
KCL:    DS      2
BDIR:   DS      2
WRDE:   DS      6
IDXE:   DS      6
TXTE:   DS      6
VTOFF:  DS      3
TOFF:   DS      3
FAST:   DS      1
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
MAPA:   DS      NBYTE           ; the verses found
MAPB:   DS      NBYTE           ; the next word's
MEND:
        END
