; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; diff.asm - DIFF.PRG: DIFF [-b] name1 name2 - how two files differ.
;
; Text (the default): the lines that differ, as Unix diff's normal output:
;   3c3         line 3 of the first file changed into line 3 of the second
;   < old       (the first file's lines)
;   ---
;   > new       (the second file's)
;   5a6,7       lines 6-7 of the second file added after line 5 of the first;  8d7: line 8 deleted
; Nothing is printed when the files have the same lines. $? = 0 the same, 1 different, 2 trouble.
; Both files are read a sector at a time, side by side, so they can be any size: the kernel's reading state
; (FCLUS, FSEC, FREM - 7 bytes) is swapped between them, and each keeps its own copy of its sector. Each keeps a
; window of the lines read ahead (MAXL lines at most, and its share of the heap). Where the lines stop matching,
; the nearest pair that matches again (the fewest lines left out of both) is looked for, lines a of the first
; file and b of the second for a + b = 1, 2, 3 ... (more of the first file's first: as Unix diff prefers a
; delete before an add); the lines before it are the change. No match within the windows: all of both windows
; are the change, and it goes on from there. Lines: CR dropped, 255 characters kept (as UNIQ).
;
; -b: byte by byte, 16 bytes a row; a row that differs is shown from both files, the second with .. for each
; byte that is the same, then the count:
;   000010 < 48 65 6C 6C 6F 20 77 6F 72 6C 64 0A 41 42 43 44  Hello world.ABCD
;          > .. 61 .. .. .. .. .. .. .. .. .. .. .. .. .. ..  Hallo world.ABCD
;   1 byte differs.
; A screen (22 lines) at a time, as HEX: the space bar goes on, Enter one line, Q (Ctrl-C, Esc) stops.
        CPU     1802
        INCL    "ltos.inc"
        INCL    "kapi.inc"
        INCL    "out/ksyms.inc"
MAXL    EQU     100             ; lines in a file's window, at most
PAGE    EQU     22              ; lines a screen
FSZ     EQU     26              ; a file's state (CUR's layout)
O_NW    EQU     12              ;  its lines in the window
O_WEOF  EQU     13              ;  1: every line read (the end follows the window)
O_LNO   EQU     14              ;  lines before the window (2)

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
        DW      KS_MNTCHK
        LOAD    RD, K_STAT      ; 2 until it is done (trouble)
        LDI     2
        STR     RD
OPT1:   SEP     R4              ; the option: -b
        DW      K_SKIPSP
        LDN     RF
        XRI     '-'
        LBNZ    OPT9
        INC     RF
OPT2:   LDN     RF
        LBZ     USE
        XRI     ' '
        LBZ     OPT1
        LDA     RF
        ORI     20H
        XRI     'b'
        LBNZ    USE
        LOAD    RD, OPTB
        LDI     1
        STR     RD
        LBR     OPT2
OPT9:   LDN     RF
        LBZ     USE
        SEP     R4              ; the first file (not there, a folder ...: the kernel says so, back to the prompt)
        DW      KS_NAMEARG
        LOAD    RD, NAMEA
        SEP     R4
        DW      GRAB
        LOAD    RD, FSA
        SEP     R4
        DW      KS_FOPEN
        LOAD    RD, FSA
        SEP     R4
        DW      KSAVE
        LOAD    RD, KS_ARGP     ; the second
        LDA     RD
        PHI     RF
        LDN     RD
        PLO     RF
        SEP     R4
        DW      K_SKIPSP
        LDN     RF
        LBZ     USE
        SEP     R4
        DW      KS_NAMEARG
        LOAD    RD, NAMEB
        SEP     R4
        DW      GRAB
        SEP     R4
        DW      KS_FOPEN
        LOAD    RD, FSB
        SEP     R4
        DW      KSAVE
        SEP     R4              ; the output from here on: where the line said (hold.inc)
        DW      GOUTO
        LOAD    RD, OPTB
        LDN     RD
        LBNZ    BIN

; ---- text: line by line
MLOOP:  LDI     0               ; both windows' first lines
        SEP     R4
        DW      GETAB
        LOAD    RD, GRA         ; both at their end: done
        LDN     RD
        XRI     1
        LBNZ    ML1
        LOAD    RD, GRB
        LDN     RD
        XRI     1
        LBZ     DONE
ML1:    LOAD    RD, AA          ; the same line? both go
        LDI     0
        STR     RD
        INC     RD
        STR     RD
        SEP     R4
        DW      MATCH
        LBNF    ML2
        LDI     1
        SEP     R4
        DW      EAT2
        LBR     MLOOP
ML2:    LOAD    RD, KK          ; they differ: the nearest pair that matches, k = a + b = 1, 2 ...
        LDI     1
        STR     RD
KL1:    LOAD    RD, KK
        LDN     RD
        SEP     R4
        DW      GETAB           ; line k of each read, if there is room (AMAX, BMAX: the last there)
        LOAD    RD, AMAX        ; k > AMAX + BMAX: no pair left
        LDN     RD
        STR     R2
        LOAD    RD, BMAX
        LDN     RD
        ADD
        STR     R2
        LOAD    RD, KK
        LDN     RD
        SD
        LBNF    NOSYNC
        LOAD    RD, KK          ; a = the lower of k and AMAX
        LDN     RD
        STR     R2
        LOAD    RD, AMAX
        LDN     RD
        SM
        LBDF    KA1
        LOAD    RD, AMAX
        LDN     RD
        LBR     KA2
KA1:    LOAD    RD, KK
        LDN     RD
KA2:    PLO     R7
        LOAD    RD, AA
        GLO     R7
        STR     RD
KL2:    LOAD    RD, AA          ; b = k - a; past BMAX: the next k
        LDN     RD
        STR     R2
        LOAD    RD, KK
        LDN     RD
        SM
        PLO     R7
        LOAD    RD, BB
        GLO     R7
        STR     RD
        LOAD    RD, BMAX
        LDN     RD
        STR     R2
        GLO     R7
        SD
        LBNF    KL4
        SEP     R4
        DW      MATCH
        LBDF    FOUND
        LOAD    RD, AA          ; a - 1 (down to 0)
        LDN     RD
        LBZ     KL4
        SMI     1
        STR     RD
        LBR     KL2
KL4:    LOAD    RD, KK
        LDN     RD
        ADI     1
        STR     RD
        LBR     KL1
FOUND:  LOAD    RD, AA          ; lines a and b match: the a and b before them are the change
        LDN     RD
        PLO     R7
        LOAD    RD, EA
        GLO     R7
        STR     RD
        LOAD    RD, BB
        LDN     RD
        PLO     R7
        LOAD    RD, EB
        GLO     R7
        STR     RD
        LBR     EMEAT
NOSYNC: LOAD    RD, NWA         ; no match in the windows: all of both is the change
        LDN     RD
        PLO     R7
        LOAD    RD, EA
        GLO     R7
        STR     RD
        LOAD    RD, NWB
        LDN     RD
        PLO     R7
        LOAD    RD, EB
        GLO     R7
        STR     RD
EMEAT:  SEP     R4
        DW      EMIT
        SEP     R4
        DW      EATE
        LBR     MLOOP

DONE:   LOAD    RD, BROKE
        LDN     RD
        LBZ     DN1
        SEP     R4
        DW      K_PIN
        DB      '** a file could not be read to its end **',0DH,0AH,0
        LOAD    RD, K_STAT
        LDI     2
        STR     RD
        SEP     R5
DN1:    LOAD    RD, CHG         ; $? = 1 if anything differed
        LDN     RD
        PLO     R7
        LOAD    RD, K_STAT
        GLO     R7
        STR     RD
        SEP     R5

USE:    SEP     R4
        DW      K_PIN
        DB      'DIFF [-b] name1 name2 - how two files differ (-b: byte by byte, in hex)',0DH,0AH,0
        LOAD    RD, K_STAT
        LDI     2
        STR     RD
        SEP     R5
OLD:    SEP     R4
        DW      K_PIN
        DB      'Not for this kernel - install LTOS again.',0DH,0AH,0
        SEP     R5

; GRAB: the file NAMEARG just found: FNAME (11) and DSIZE (4) to RD
GRAB:   LOAD    R9, KS_FNAME
        LDI     11
        PLO     RB
        SEP     R4
        DW      COPY
        LOAD    R9, KS_DSIZE
        LDI     4
        PLO     RB
        SEP     R4
        DW      COPY
        SEP     R5
; KSAVE: the kernel's reading state (FCLUS, FSEC, FREM) to RD
KSAVE:  LOAD    R9, KS_FCLUS
        LDI     7
        PLO     RB
; COPY: RB.0 bytes (1-255) from R9 to RD. Uses only those.
COPY:   LDA     R9
        STR     RD
        INC     RD
        DEC     RB
        GLO     RB
        LBNZ    COPY
        SEP     R5

; STOR: D = 0 / 1 -> RD = FSA / FSB (that file's state while the other is in CUR)
STOR:   LBZ     STO1
        LOAD    RD, FSB
        SEP     R5
STO1:   LOAD    RD, FSA
        SEP     R5
; SEL: D = 0 / 1: that file's state into CUR (the one there put back first). Uses R7 R9 RB RD.
SEL:    PLO     R7
        LOAD    RD, CURID
        LDN     RD
        STR     R2
        GLO     R7
        XOR
        LBZ     SL9
        LDN     RD
        XRI     0FFH
        LBZ     SL2
        LDN     RD
        SEP     R4
        DW      STOR
        LOAD    R9, CUR
        LDI     FSZ
        PLO     RB
        SEP     R4
        DW      COPY
SL2:    GLO     R7
        SEP     R4
        DW      STOR
        GHI     RD
        PHI     R9
        GLO     RD
        PLO     R9
        LOAD    RD, CUR
        LDI     FSZ
        PLO     RB
        SEP     R4
        DW      COPY
        LOAD    RD, CURID
        GLO     R7
        STR     RD
SL9:    SEP     R5
; FLUSH: CUR copied back to its file's state (it stays in CUR too): FSA and FSB are both up to date
FLUSH:  LOAD    RD, CURID
        LDN     RD
        XRI     0FFH
        LBZ     FL9
        LDN     RD
        SEP     R4
        DW      STOR
        LOAD    R9, CUR
        LDI     FSZ
        PLO     RB
        SEP     R4
        DW      COPY
FL9:    SEP     R5

; REFILL: CUR's file's next sector into its own buffer (CSBUF; CSPTR, CSREM set); at the end CFEOF = 1 (and
; BROKE = 1 if its chain was broken). Keeps R9 RA RB.
REFILL: GHI     R9
        STXD
        GLO     R9
        STXD
        GHI     RA
        STXD
        GLO     RA
        STXD
        GHI     RB
        STXD
        GLO     RB
        STXD
        LOAD    R9, CKST        ; its reading state to the kernel
        LOAD    RD, KS_FCLUS
        LDI     7
        PLO     RB
        SEP     R4
        DW      COPY
        SEP     R4
        DW      KS_FREAD        ; RC = the bytes; DF = 1: the end (D = 2: the chain is broken)
        PLO     R7
        LDI     0
        SHLC
        PHI     R7              ; R7.1 = DF
        LOAD    R9, KS_FCLUS    ; and back
        LOAD    RD, CKST
        LDI     7
        PLO     RB
        SEP     R4
        DW      COPY
        GHI     R7
        LBZ     RF2
        LOAD    RD, CFEOF
        LDI     1
        STR     RD
        GLO     R7
        XRI     2
        LBNZ    RF9
        LOAD    RD, BROKE
        LDI     1
        STR     RD
        LBR     RF9
RF2:    LOAD    RD, CSBUF       ; RA = its buffer
        LDA     RD
        PHI     RA
        LDN     RD
        PLO     RA
        LOAD    RD, CSPTR
        GHI     RA
        STR     RD
        INC     RD
        GLO     RA
        STR     RD
        LOAD    RD, CSREM
        GHI     RC
        STR     RD
        INC     RD
        GLO     RC
        STR     RD
        LOAD    R9, KS_DATBUF
RF3:    GHI     RC
        LBNZ    RF4
        GLO     RC
        LBZ     RF9
RF4:    LDA     R9
        STR     RA
        INC     RA
        DEC     RC
        LBR     RF3
RF9:    IRX
        LDXA
        PLO     RB
        LDXA
        PHI     RB
        LDXA
        PLO     RA
        LDXA
        PHI     RA
        LDXA
        PLO     R9
        LDX
        PHI     R9
        SEP     R5

; RDBYTE: CUR's file's next byte in D, DF = 0; DF = 1 at its end. Keeps R8 R9 RA RB (a new sector: R8 not kept).
RDBYTE: LOAD    RD, CSREM
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        GHI     RC
        LBNZ    RY2
        GLO     RC
        LBNZ    RY2
        LOAD    RD, CFEOF
        LDN     RD
        LBNZ    RYE
        SEP     R4
        DW      REFILL
        LBR     RDBYTE
RYE:    LDI     1
        SHR
        SEP     R5
RY2:    DEC     RC
        LOAD    RD, CSREM
        GHI     RC
        STR     RD
        INC     RD
        GLO     RC
        STR     RD
        LOAD    RD, CSPTR
        LDA     RD
        PHI     RF
        LDN     RD
        PLO     RF
        LDA     RF
        PLO     R7
        GLO     RF
        STR     RD
        DEC     RD
        GHI     RF
        STR     RD
        LDI     0
        SHR
        GLO     R7
        SEP     R5

; GETLINE: CUR's file's next line onto its heap and into its window (text at CHTOP, the entry: where, length,
; a hash); none left: CWEOF = 1. (GET has checked there is room: a line slot and 256 bytes.)
GETLINE: LOAD   RD, CHTOP       ; RA = where the text goes
        LDA     RD
        PHI     RA
        LDN     RD
        PLO     RA
        LDI     0
        PLO     RB              ; RB.0 = its length
        PHI     RB              ; RB.1 = 1 once anything was read
        PHI     R9              ; R9 = the hash
        PLO     R9
GL1:    SEP     R4
        DW      RDBYTE
        LBDF    GLEND
        PLO     R8
        LDI     1
        PHI     RB
        GLO     R8
        XRI     0DH
        LBZ     GL1             ; CR: dropped
        XRI     0DH XOR 0AH
        LBZ     GLDONE
        GLO     RB
        XRI     0FFH
        LBZ     GL1             ; 255 kept: the rest dropped
        GLO     R8
        STR     RA
        INC     RA
        GLO     RB
        ADI     1
        PLO     RB
        GLO     R9              ; hash = hash rotated left + the character
        SHL
        PLO     R9
        GHI     R9
        SHLC
        PHI     R9
        GLO     R9
        ADCI    0
        PLO     R9
        GLO     R8
        STR     R2
        GLO     R9
        ADD
        PLO     R9
        GHI     R9
        ADCI    0
        PHI     R9
        LBR     GL1
GLEND:  GHI     RB              ; the end: a last line with no LF still counts
        LBNZ    GLDONE
        LOAD    RD, CWEOF
        LDI     1
        STR     RD
        SEP     R5
GLDONE: LOAD    RD, CIDX        ; the entry: CIDX + 5 x CNW
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        LOAD    RD, CNW
        LDN     RD
        SEP     R4
        DW      ENT
        LOAD    RF, CHTOP
        LDA     RF
        STR     RD
        INC     RD
        LDN     RF
        STR     RD
        INC     RD
        GLO     RB
        STR     RD
        INC     RD
        GHI     R9
        STR     RD
        INC     RD
        GLO     R9
        STR     RD
        LOAD    RD, CHTOP
        GHI     RA
        STR     RD
        INC     RD
        GLO     RA
        STR     RD
        LOAD    RD, CNW
        LDN     RD
        ADI     1
        STR     RD
        SEP     R5

; ENT: D = i, RC = a window's entries -> RD = entry i (5 bytes each: where (2), length, hash (2)). Uses R7 R8.
ENT:    PLO     R7
        SHL
        PLO     R8
        LDI     0
        SHLC
        PHI     R8              ; 2i
        GLO     R8
        SHL
        PLO     R8
        GHI     R8
        SHLC
        PHI     R8              ; 4i
        GLO     R7
        STR     R2
        GLO     R8
        ADD
        PLO     R8
        GHI     R8
        ADCI    0
        PHI     R8              ; 5i
        GLO     RC
        STR     R2
        GLO     R8
        ADD
        PLO     RD
        GHI     RC
        STR     R2
        GHI     R8
        ADC
        PHI     RD
        SEP     R5

; GET: file GX's window to hold line GI if it can -> GR (and D): 0 the line is there, 1 it is the end (every
; line before it read), 2 not there (past the end, or no room left)
GET:    LOAD    RD, GX
        LDN     RD
        SEP     R4
        DW      SEL
GT1:    LOAD    RD, GI          ; NW - i: above 0, the line is there
        LDN     RD
        STR     R2
        LOAD    RD, CNW
        LDN     RD
        SM
        LBNF    GT3
        LBZ     GT3
        LDI     0
        LBR     GT9
GT3:    LOAD    RD, CWEOF       ; every line read: the end if i = NW
        LDN     RD
        LBZ     GT4
        LOAD    RD, GI
        LDN     RD
        STR     R2
        LOAD    RD, CNW
        LDN     RD
        XOR
        LBNZ    GT5
        LDI     1
        LBR     GT9
GT5:    LDI     2
        LBR     GT9
GT4:    LOAD    RD, CNW         ; room for one more? a slot, and 256 bytes
        LDN     RD
        XRI     MAXL
        LBZ     GT5
        LOAD    RD, CHTOP + 1
        LDN     RD
        STR     R2
        LOAD    RD, CHLIM + 1
        LDN     RD
        SM
        LOAD    RD, CHTOP
        LDN     RD
        STR     R2
        LOAD    RD, CHLIM
        LDN     RD
        SMB
        LBZ     GT5
        SEP     R4
        DW      GETLINE
        LBR     GT1
GT9:    PLO     R7
        LOAD    RD, GR
        GLO     R7
        STR     RD
        SEP     R5

; GETAB: D = i: line i of both files (GRA, GRB); then NWA, NWB and AMAX, BMAX (the last line there, or the end)
GETAB:  PLO     R7
        LOAD    RD, GI
        GLO     R7
        STR     RD
        LOAD    RD, GX
        LDI     0
        STR     RD
        SEP     R4
        DW      GET
        LOAD    RD, GR
        LDN     RD
        PLO     R7
        LOAD    RD, GRA
        GLO     R7
        STR     RD
        LOAD    RD, GX
        LDI     1
        STR     RD
        SEP     R4
        DW      GET
        LOAD    RD, GR
        LDN     RD
        PLO     R7
        LOAD    RD, GRB
        GLO     R7
        STR     RD
        SEP     R4
        DW      FLUSH
        LOAD    RD, FSA + O_NW
        LDN     RD
        PLO     R7
        LOAD    RD, NWA
        GLO     R7
        STR     RD
        LOAD    RD, FSA + O_WEOF
        LDN     RD
        LBNZ    GA1
        DEC     R7
GA1:    LOAD    RD, AMAX
        GLO     R7
        STR     RD
        LOAD    RD, FSB + O_NW
        LDN     RD
        PLO     R7
        LOAD    RD, NWB
        GLO     R7
        STR     RD
        LOAD    RD, FSB + O_WEOF
        LDN     RD
        LBNZ    GA2
        DEC     R7
GA2:    LOAD    RD, BMAX
        GLO     R7
        STR     RD
        SEP     R5

; MATCH: line AA of the first file the same as line BB of the second? DF = 1 yes. (Both the end: yes.)
MATCH:  LOAD    RD, AA
        LDN     RD
        STR     R2
        LOAD    RD, NWA
        LDN     RD
        XOR
        PLO     R7              ; 0: the first file's end
        LOAD    RD, BB
        LDN     RD
        STR     R2
        LOAD    RD, NWB
        LDN     RD
        XOR
        PHI     R7              ; 0: the second's
        GLO     R7
        LBNZ    MA1
        GHI     R7
        LBZ     MYES
        LBR     MNO
MA1:    GHI     R7
        LBZ     MNO
        LOAD    RC, IDXA
        LOAD    RD, AA
        LDN     RD
        SEP     R4
        DW      ENT
        GHI     RD
        PHI     RF
        GLO     RD
        PLO     RF              ; RF = the first's entry
        LOAD    RC, IDXB
        LOAD    RD, BB
        LDN     RD
        SEP     R4
        DW      ENT             ; RD = the second's
        LDA     RF
        PHI     R9
        LDA     RF
        PLO     R9
        LDA     RD
        PHI     RA
        LDA     RD
        PLO     RA
        LDI     3               ; the length and the hash
        PLO     RB
MA2:    LDA     RD
        STR     R2
        LDA     RF
        XOR
        LBNZ    MNO
        DEC     RB
        GLO     RB
        LBNZ    MA2
        DEC     RF              ; then the characters
        DEC     RF
        DEC     RF
        LDN     RF
        LBZ     MYES
        PLO     RB
MA3:    LDA     RA
        STR     R2
        LDA     R9
        XOR
        LBNZ    MNO
        DEC     RB
        GLO     RB
        LBNZ    MA3
MYES:   LDI     1
        SHR
        SEP     R5
MNO:    LDI     0
        SHR
        SEP     R5

; EAT2: D lines of both files done with.  EATE: EA lines of the first, EB of the second.
EAT2:   PLO     R7
        LOAD    RD, CN
        GLO     R7
        STR     RD
        LOAD    RD, CX
        LDI     0
        STR     RD
        SEP     R4
        DW      CONSUME
        LBR     EAT9
EATE:   LOAD    RD, EA
        LDN     RD
        PLO     R7
        LOAD    RD, CN
        GLO     R7
        STR     RD
        LOAD    RD, CX
        LDI     0
        STR     RD
        SEP     R4
        DW      CONSUME
        LOAD    RD, EB
        LDN     RD
        PLO     R7
        LOAD    RD, CN
        GLO     R7
        STR     RD
EAT9:   LOAD    RD, CX
        LDI     1
        STR     RD
        SEP     R4
        DW      CONSUME
        SEP     R5

; CONSUME: file CX's first CN lines done with: its line count goes on, the rest of its window (text and
; entries) moves down to the start
CONSUME: LOAD   RD, CX
        LDN     RD
        SEP     R4
        DW      SEL
        LOAD    RF, CN
        LDN     RF
        LBZ     CS9
        STR     R2
        LOAD    RD, CLNO + 1    ; CLNO + n
        LDN     RD
        ADD
        STR     RD
        DEC     RD
        LDN     RD
        ADCI    0
        STR     RD
        LOAD    RD, CNW         ; NW - n
        LDN     RD
        SM
        STR     RD
        LBNZ    CS2
        LOAD    RD, CHBASE      ; none left: the heap empty
        LDA     RD
        PHI     RA
        LDN     RD
        PLO     RA
        LOAD    RD, CHTOP
        GHI     RA
        STR     RD
        INC     RD
        GLO     RA
        STR     RD
CS9:    SEP     R5
CS2:    LOAD    RD, CIDX        ; R9 = where line n's text is
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        LOAD    RD, CN
        LDN     RD
        SEP     R4
        DW      ENT
        LDA     RD
        PHI     R9
        LDN     RD
        PLO     R9
        LOAD    RD, CHBASE      ; RA = the heap's start
        LDA     RD
        PHI     RA
        LDN     RD
        PLO     RA
        GLO     RA              ; RB = the move (R9 - RA)
        STR     R2
        GLO     R9
        SM
        PLO     RB
        GHI     RA
        STR     R2
        GHI     R9
        SMB
        PHI     RB
        LOAD    RD, CHTOP       ; RF = the bytes to move (CHTOP - R9)
        LDA     RD
        PHI     RF
        LDN     RD
        PLO     RF
        GLO     R9
        STR     R2
        GLO     RF
        SM
        PLO     RF
        GHI     R9
        STR     R2
        GHI     RF
        SMB
        PHI     RF
CS3:    GHI     RF
        LBNZ    CS4
        GLO     RF
        LBZ     CS5
CS4:    LDA     R9
        STR     RA
        INC     RA
        DEC     RF
        LBR     CS3
CS5:    LOAD    RD, CHTOP
        GHI     RA
        STR     RD
        INC     RD
        GLO     RA
        STR     RD
        LOAD    RD, CN          ; the entries from n down to 0, each one's text RB lower
        LDN     RD
        SEP     R4
        DW      ENT
        GHI     RD
        PHI     R9
        GLO     RD
        PLO     R9
        GHI     RC
        PHI     RA
        GLO     RC
        PLO     RA
        LOAD    RD, CNW
        LDN     RD
        PLO     RF
CS6:    LDA     R9
        PHI     RD
        LDA     R9
        PLO     RD
        GLO     RB
        STR     R2
        GLO     RD
        SM
        PLO     RD
        GHI     RB
        STR     R2
        GHI     RD
        SMB
        PHI     RD
        GHI     RD
        STR     RA
        INC     RA
        GLO     RD
        STR     RA
        INC     RA
        LDA     R9
        STR     RA
        INC     RA
        LDA     R9
        STR     RA
        INC     RA
        LDA     R9
        STR     RA
        INC     RA
        DEC     RF
        GLO     RF
        LBNZ    CS6
        SEP     R5

; EMIT: the change - EA lines of the first file (after its line LNO), EB of the second: "3c3" "5a6,7" "8d7",
; then < each of the first's, ---, > each of the second's
EMIT:   SEP     R4
        DW      FLUSH
        LOAD    RD, CHG
        LDI     1
        STR     RD
        SEP     R4
        DW      PL
        LOAD    RF, FSA + O_LNO
        LOAD    RD, EA
        LDN     RD
        SEP     R4
        DW      PRANGE
        LOAD    RD, EA          ; the letter
        LDN     RD
        LBZ     EMA
        LOAD    RD, EB
        LDN     RD
        LBZ     EMD
        LDI     'c'
        LBR     EML
EMA:    LDI     'a'
        LBR     EML
EMD:    LDI     'd'
EML:    SEP     R4
        DW      F_TYPE
        LOAD    RF, FSB + O_LNO
        LOAD    RD, EB
        LDN     RD
        SEP     R4
        DW      PRANGE
        SEP     R4
        DW      NEWLN
        LOAD    RD, EI          ; < the first's lines
        LDI     0
        STR     RD
EL1:    LOAD    RD, EI
        LDN     RD
        STR     R2
        LOAD    RD, EA
        LDN     RD
        XOR
        LBZ     EL2
        SEP     R4
        DW      PL
        SEP     R4
        DW      K_PIN
        DB      '< ',0
        LOAD    RC, IDXA
        LOAD    RD, EI
        LDN     RD
        SEP     R4
        DW      PLINE
        SEP     R4
        DW      NEWLN
        LOAD    RD, EI
        LDN     RD
        ADI     1
        STR     RD
        LBR     EL1
EL2:    LOAD    RD, EA          ; --- between (a change)
        LDN     RD
        LBZ     EL3
        LOAD    RD, EB
        LDN     RD
        LBZ     EL3
        SEP     R4
        DW      PL
        SEP     R4
        DW      K_PIN
        DB      '---',0
        SEP     R4
        DW      NEWLN
EL3:    LOAD    RD, EI          ; > the second's
        LDI     0
        STR     RD
EL4:    LOAD    RD, EI
        LDN     RD
        STR     R2
        LOAD    RD, EB
        LDN     RD
        XOR
        LBZ     EL9
        SEP     R4
        DW      PL
        SEP     R4
        DW      K_PIN
        DB      '> ',0
        LOAD    RC, IDXB
        LOAD    RD, EI
        LDN     RD
        SEP     R4
        DW      PLINE
        SEP     R4
        DW      NEWLN
        LOAD    RD, EI
        LDN     RD
        ADI     1
        STR     RD
        LBR     EL4
EL9:    SEP     R5

; PRANGE: RF -> a file's line count before the change (2 bytes), D = its lines in the change: none - that
; count; 1 - the next line's number; more - first,last
PRANGE: PLO     R7
        LDA     RF
        PHI     RA
        LDN     RF
        PLO     RA
        GLO     R7
        LBZ     PR1
        INC     RA
PR1:    LOAD    RD, PRS
        GHI     RA
        STR     RD
        INC     RD
        GLO     RA
        STR     RD
        GLO     R7              ; the last: first + n - 1
        LBZ     PR2
        SMI     1
        STR     R2
        GLO     RA
        ADD
        PLO     RA
        GHI     RA
        ADCI    0
        PHI     RA
PR2:    LOAD    RD, PRE
        GHI     RA
        STR     RD
        INC     RD
        GLO     RA
        STR     RD
        LOAD    RF, PRS
        SEP     R4
        DW      PNUM
        LOAD    RD, PRS + 1     ; first = last: that alone
        LDN     RD
        STR     R2
        LOAD    RD, PRE + 1
        LDN     RD
        XOR
        LBNZ    PR3
        LOAD    RD, PRS
        LDN     RD
        STR     R2
        LOAD    RD, PRE
        LDN     RD
        XOR
        LBZ     PR9
PR3:    LDI     ','
        SEP     R4
        DW      F_TYPE
        LOAD    RF, PRE
        SEP     R4
        DW      PNUM
PR9:    SEP     R5
; PNUM: the 2-byte number at RF in decimal
PNUM:   LDA     RF
        PHI     RD
        LDN     RF
        PLO     RD
        SEP     R4
        DW      K_PDEC
        SEP     R5
; PLINE: D = i, RC = a window's entries: line i's text
PLINE:  SEP     R4
        DW      ENT
        LDA     RD
        PHI     RF
        LDA     RD
        PLO     RF
        LDN     RD
        PLO     RB
PLN1:   GLO     RB
        LBZ     PLN9
        LDA     RF
        SEP     R4
        DW      F_TYPE
        DEC     RB
        LBR     PLN1
PLN9:   SEP     R5

; ---- -b: 16 bytes of each at a time
BIN:    LDI     0
        SEP     R4
        DW      SEL
        LOAD    RA, ROWA
        SEP     R4
        DW      ROW16
        PLO     R7
        LOAD    RD, NA
        GLO     R7
        STR     RD
        LDI     1
        SEP     R4
        DW      SEL
        LOAD    RA, ROWB
        SEP     R4
        DW      ROW16
        PLO     R7              ; N = the fewer
        LOAD    RD, NA
        LDN     RD
        STR     R2
        GLO     R7
        SM
        LBNF    BN1
        LDN     RD
        LBR     BN2
BN1:    GLO     R7
BN2:    PLO     R7
        LOAD    RD, NN
        GLO     R7
        STR     RD
        LBZ     BEND
        LOAD    R9, ROWA        ; RB.1 = how many of them differ
        LOAD    RA, ROWB
        LOAD    RD, NN
        LDN     RD
        PLO     RB
        LDI     0
        PHI     RB
BC1:    LDA     RA
        STR     R2
        LDA     R9
        XOR
        LBZ     BC2
        GHI     RB
        ADI     1
        PHI     RB
BC2:    DEC     RB
        GLO     RB
        LBNZ    BC1
        GHI     RB
        LBZ     BN5
        STR     R2              ; DIFFS + that many
        LOAD    RD, DIFFS + 3
        LDN     RD
        ADD
        STR     RD
        DEC     RD
        LDN     RD
        ADCI    0
        STR     RD
        DEC     RD
        LDN     RD
        ADCI    0
        STR     RD
        DEC     RD
        LDN     RD
        ADCI    0
        STR     RD
        SEP     R4
        DW      BROW
BN5:    LOAD    RD, OFS + 2     ; the offset + 16
        LDN     RD
        ADI     16
        STR     RD
        DEC     RD
        LDN     RD
        ADCI    0
        STR     RD
        DEC     RD
        LDN     RD
        ADCI    0
        STR     RD
        LOAD    RD, NN          ; a short row: one of them has ended
        LDN     RD
        XRI     16
        LBZ     BIN
BEND:   LOAD    RD, BROKE
        LDN     RD
        LBNZ    DONE
        LOAD    R9, SIZEB       ; SZD = SIZEB - SIZEA (DF = 0: the first is longer: SIZEA - SIZEB)
        LOAD    RA, SIZEA
        LOAD    RD, SZD
        SEP     R4
        DW      SUB32
        LOAD    RD, LONGER
        LDI     1
        STR     RD
        LBDF    BE1
        LOAD    R9, SIZEA
        LOAD    RA, SIZEB
        LOAD    RD, SZD
        SEP     R4
        DW      SUB32
        LOAD    RD, LONGER
        LDI     0
        STR     RD
BE1:    LOAD    RD, DIFFS       ; nothing differs, the same size: nothing to say
        SEP     R4
        DW      Z32
        PHI     R7
        LOAD    RD, SZD
        SEP     R4
        DW      Z32
        PLO     R7
        GHI     R7
        LBNZ    BE2
        GLO     R7
        LBZ     DONE
        SEP     R4
        DW      PL
        SEP     R4
        DW      K_PIN
        DB      'The same as far as ',0
        LOAD    RD, LONGER      ; the shorter's name
        LDN     RD
        XRI     1
        SEP     R4
        DW      PNAME
        SEP     R4
        DW      K_PIN
        DB      ' goes; ',0
        LBR     BE4
BE2:    SEP     R4
        DW      PL
        LOAD    RD, DIFFS
        SEP     R4
        DW      KS_LD32
        LDI     0
        SEP     R4
        DW      KS_PDEC32
        LOAD    RD, DIFFS
        SEP     R4
        DW      IS1
        LBNF    BE3
        SEP     R4
        DW      K_PIN
        DB      ' byte differs',0
        LBR     BE3A
BE3:    SEP     R4
        DW      K_PIN
        DB      ' bytes differ',0
BE3A:   LOAD    RD, SZD
        SEP     R4
        DW      Z32
        LBZ     BE9
        SEP     R4
        DW      K_PIN
        DB      ', and ',0
BE4:    LOAD    RD, LONGER      ; NAME is n bytes longer
        LDN     RD
        SEP     R4
        DW      PNAME
        SEP     R4
        DW      K_PIN
        DB      ' is ',0
        LOAD    RD, SZD
        SEP     R4
        DW      KS_LD32
        LDI     0
        SEP     R4
        DW      KS_PDEC32
        LOAD    RD, SZD
        SEP     R4
        DW      IS1
        LBNF    BE5
        SEP     R4
        DW      K_PIN
        DB      ' byte longer',0
        LBR     BE9
BE5:    SEP     R4
        DW      K_PIN
        DB      ' bytes longer',0
BE9:    LDI     '.'
        SEP     R4
        DW      F_TYPE
        SEP     R4
        DW      NEWLN
        LOAD    RD, CHG
        LDI     1
        STR     RD
        LBR     DONE

; ROW16: up to 16 of CUR's file's bytes to RA -> D = how many
ROW16:  LDI     0
        PLO     RB
RW1:    GLO     RB
        XRI     16
        LBZ     RW9
        SEP     R4
        DW      RDBYTE
        LBDF    RW9
        STR     RA
        INC     RA
        GLO     RB
        ADI     1
        PLO     RB
        LBR     RW1
RW9:    GLO     RB
        SEP     R5

; BROW: the row that differs, both ways: the offset < the first's bytes, then > the second's (.. the same)
BROW:   SEP     R4
        DW      PL
        LOAD    R9, OFS
        LDA     R9
        SEP     R4
        DW      HEX2
        LDA     R9
        SEP     R4
        DW      HEX2
        LDN     R9
        SEP     R4
        DW      HEX2
        SEP     R4
        DW      K_PIN
        DB      ' < ',0
        LOAD    RD, HMODE       ; the first's row as it is
        LDI     0
        STR     RD
        LOAD    R9, ROWA
        SEP     R4
        DW      HROW
        SEP     R4
        DW      PL
        SEP     R4
        DW      K_PIN
        DB      '       > ',0
        LOAD    RD, HMODE       ; the second's: .. where it is the same
        LDI     1
        STR     RD
        LOAD    R9, ROWB
; HROW: the row at R9 (NN bytes) in hex, blanks to 16, then as text; HMODE = 1: a byte the same as the
; first's is shown as ..
HROW:   LOAD    RA, ROWA        ; (the first's, beside it)
        LOAD    RD, NN
        LDN     RD
        PLO     RB
        LDI     16
        PHI     RB
        GHI     R9              ; keep where the row starts
        STXD
        GLO     R9
        STXD
HR1:    GLO     RB
        LBZ     HR4
        DEC     RB
        LOAD    RD, HMODE
        LDN     RD
        LBZ     HR2
        LDN     RA
        STR     R2
        LDN     R9
        XOR
        LBNZ    HR2
        SEP     R4
        DW      K_PIN
        DB      '..',0
        LBR     HR3
HR2:    LDN     R9
        SEP     R4
        DW      HEX2
HR3:    INC     R9
        INC     RA
        LDI     ' '
        SEP     R4
        DW      F_TYPE
        GHI     RB
        SMI     1
        PHI     RB
        LBR     HR1
HR4:    GHI     RB              ; blanks for the rest of 16
        LBZ     HR5
        SMI     1
        PHI     RB
        SEP     R4
        DW      K_PIN
        DB      '   ',0
        LBR     HR4
HR5:    IRX                     ; the text (a dot for anything not printable)
        LDXA
        PLO     R9
        LDX
        PHI     R9
        LDI     ' '
        SEP     R4
        DW      F_TYPE
        LOAD    RD, NN
        LDN     RD
        PLO     RB
HR6:    LDA     R9
        PLO     R7
        SMI     20H
        LBNF    HR7
        GLO     R7
        SMI     7FH
        LBDF    HR7
        GLO     R7
        LBR     HR8
HR7:    LDI     '.'
HR8:    SEP     R4
        DW      F_TYPE
        DEC     RB
        GLO     RB
        LBNZ    HR6
        SEP     R4
        DW      NEWLN
        SEP     R5

; SUB32: RD = R9 - RA, 4-byte (high byte first) numbers; DF = 1 if R9 >= RA
SUB32:  INC     R9
        INC     R9
        INC     R9
        INC     RA
        INC     RA
        INC     RA
        INC     RD
        INC     RD
        INC     RD
        LDI     4
        PLO     RB
        LDI     1
        SHR                     ; DF = 1: no borrow yet
SB1:    LDN     RA
        STR     R2
        LDN     R9
        SMB
        STR     RD
        DEC     R9
        DEC     RA
        DEC     RD
        DEC     RB
        GLO     RB
        LBNZ    SB1
        SEP     R5
; Z32: the 4 bytes at RD ORed together (0: the number is 0)
Z32:    LDA     RD
        STR     R2
        LDA     RD
        OR
        STR     R2
        LDA     RD
        OR
        STR     R2
        LDN     RD
        OR
        SEP     R5
; IS1: DF = 1 if the 4-byte number at RD is 1
IS1:    LDA     RD
        LBNZ    MNO
        LDA     RD
        LBNZ    MNO
        LDA     RD
        LBNZ    MNO
        LDN     RD
        XRI     1
        LBNZ    MNO
        LBR     MYES
; PNAME: D = 0 / 1: the first / second file's name, as NAME.EXT
PNAME:  LBZ     PN1
        LOAD    RD, NAMEB
        LBR     PN2
PN1:    LOAD    RD, NAMEA
PN2:    SEP     R4
        DW      KS_PFNAMD
        SEP     R5

; HEX2: D as two hex digits (uses R7, RE)
HEX2:   PLO     R7
        SHR
        SHR
        SHR
        SHR
        SEP     R4
        DW      NIB
        GLO     R7
        ANI     0FH
NIB:    ADI     '0'
        PLO     RE
        SMI     '9'+1
        LBNF    NB1
        ADI     'A'
        PLO     RE
NB1:    GLO     RE
        SEP     R4
        DW      F_TYPE
        SEP     R5
; NEWLN: CR LF, counted.  PL: before a line - after a full screen, wait: space - the next screen, Enter - one
; more line, Q / Ctrl-C / Esc - stop.  (Into a file: no pages.)
NEWLN:  LDI     0DH
        SEP     R4
        DW      F_TYPE
        LDI     0AH
        SEP     R4
        DW      F_TYPE
        LOAD    RD, LINES
        LDN     RD
        ADI     1
        STR     RD
        SEP     R5
PL:     LOAD    RD, K_RDIR
        LDN     RD
        LBNZ    PA9
        LOAD    RD, LINES
        LDN     RD
        XRI     PAGE
        LBNZ    PA9
        SEP     R4
        DW      K_PIN
        DB      '-- space: more, Enter: a line, Q: stop --',0
        SEP     R4
        DW      F_READ
        PLO     RB
        SEP     R4
        DW      K_PIN
        DB      0DH,'                                         ',0DH,0
        GLO     RB
        ANI     0DFH
        XRI     'Q'
        LBZ     QUIT
        GLO     RB
        XRI     03H
        LBZ     QUIT
        GLO     RB
        XRI     1BH
        LBZ     QUIT
        LOAD    RD, LINES       ; Enter: one more line, then wait again; anything else: a new screen
        GLO     RB
        XRI     0DH
        LBNZ    PA1
        LDI     PAGE - 1
        LSKP
PA1:    LDI     0
        STR     RD
PA9:    SEP     R5
QUIT:   LOAD    RD, K_STAT      ; stopped: they differed
        LDI     1
        STR     RD
        LBR     K_MAIN

; ---- the variables (loaded with the program: these are their first values)
OPTB:   DB      0               ; -b
CURID:  DB      0FFH            ; the file in CUR (FF: none yet)
CHG:    DB      0               ; 1: something differed
LINES:  DB      0               ; lines on this screen
BROKE:  DB      0               ; 1: a file's chain was broken
HMODE:  DB      0               ; HROW: 1 - .. for a byte the same as the first file's
GX:     DB      0               ; GET's file, line, answer
GI:     DB      0
GR:     DB      0
GRA:    DB      0
GRB:    DB      0
KK:     DB      0               ; the search: k = a + b
AA:     DB      0               ; AA, BB: in this order
BB:     DB      0
AMAX:   DB      0
BMAX:   DB      0
NWA:    DB      0
NWB:    DB      0
EA:     DB      0               ; the change: lines of each
EB:     DB      0
EI:     DB      0
CX:     DB      0               ; CONSUME's file, lines
CN:     DB      0
PRS:    DW      0
PRE:    DW      0
NA:     DB      0
NN:     DB      0
LONGER: DB      0               ; 1: the second file is the longer (or the same)
OFS:    DB      0, 0, 0
DIFFS:  DB      0, 0, 0, 0
SZD:    DB      0, 0, 0, 0
NAMEA:  DB      0,0,0,0,0,0,0,0,0,0,0   ; NAMEA, SIZEA: in this order (GRAB)
SIZEA:  DB      0, 0, 0, 0
NAMEB:  DB      0,0,0,0,0,0,0,0,0,0,0
SIZEB:  DB      0, 0, 0, 0
; a file's state: CUR holds the one being read; FSA / FSB keep each while the other is in CUR
FSA:    DB      0,0,0,0,0,0,0   ; the kernel's FCLUS, FSEC, FREM
        DW      SBA, 0          ; SPTR, SREM
        DB      0, 0, 0         ; FEOF, NW, WEOF
        DW      0, HEAPA, HEAPA, HEAPA + HSZ, IDXA, SBA ; LNO, HTOP, HBASE, HLIM, IDX, SBUF
FSB:    DB      0,0,0,0,0,0,0
        DW      SBB, 0
        DB      0, 0, 0
        DW      0, HEAPB, HEAPB, HEAPB + HSZ, IDXB, SBB
CUR:
CKST:   DB      0,0,0,0,0,0,0
CSPTR:  DW      0
CSREM:  DW      0
CFEOF:  DB      0
CNW:    DB      0
CWEOF:  DB      0
CLNO:   DW      0
CHTOP:  DW      0
CHBASE: DW      0
CHLIM:  DW      0
CIDX:   DW      0
CSBUF:  DW      0
ROWA:   DB      0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
ROWB:   DB      0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
        INCL    "hold.inc"
PEND:
SBA:    DS      512             ; each file's sector
SBB:    DS      512
IDXA:   DS      MAXL * 5        ; each window's lines
IDXB:   DS      MAXL * 5
HEAPS:                          ; then the two heaps (the lines' text), to $6BFF
HSZ     EQU     (PTOP - HEAPS) / 2
HEAPA   EQU     HEAPS
HEAPB   EQU     HEAPS + HSZ
DIFFEND EQU     HEAPB + HSZ
        END
