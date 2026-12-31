; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; man.asm - MAN.PRG: MAN - the manuals in /MAN, a line each (its name, its title, its parts), as HELP lists commands.
;   MAN name - a manual from /MAN on the whole screen, from any folder.
;   /MAN/NAME.MAN, and its parts NAME2.MAN, NAME3.MAN ... (LTPLAN, RCBASIC) one after the other: Down or PgDn at a
;   part's end goes on to the next, Up or PgUp at its top back to the one before. A command with no manual: its
;   HELP page (from /HELP.HLP .. /HELP7.HLP, its place from /HELP.IDX) in the same viewer. Neither: "No manual or help page for NAME".
;     Up Down (j k, Enter)   a line        PgUp PgDn (b, Space)  a screen      Home End (g G)  the top, the end
;     /  find (any case; Enter alone: the last again)   n  the next one   ?  the keys   ^Q  quit
;   MAN name > FILE: the text to the file (or the screen, no pages) instead.
;   Memory: the code $3000-$3BFF, the text $3C00-$6BFF (12,287 bytes; MAN alone has no text: its code, MLIST, is loaded
;   there, and the names' table is at $5000), the key ring $7A00, the
;   variables $7B00 (both free to programs). The screen: the UART directly, as TODO and NANO (keys that come while
;   it draws are kept, and a draw stops when one comes). verify_man.py runs it on the simulated Elf2K.
        CPU     1802
        INCL    "ltos.inc"
        INCL    "kapi.inc"
        INCL    "out/ksyms.inc"

TXT     EQU     3C00H           ; the text (a part), lines ending LF
TXTTOP  EQU     6BFFH           ; its last byte: one is kept for a LF put on the end
ROWS    EQU     23              ; text rows (the 24th: the status line)
KUP     EQU     80H             ; RKEY's codes
KDN     EQU     81H
KRT     EQU     82H
KLT     EQU     83H
KPGUP   EQU     84H
KPGDN   EQU     85H
KHOME   EQU     86H
KEND    EQU     87H
KEYB    EQU     7700H           ; the key screen (to $79FF)
RING    EQU     7A00H           ; 128 keys (page-aligned)
VARS    EQU     7B00H           ; the variables, 0 at the start:
NAME    EQU     7B00H           ;  the name (8 + a 0)
PATHB   EQU     7B10H           ;  /MAN/NAMEn.MAN (24)
IXF     EQU     7B28H           ;  1: /HELP.IDX gave the page's place
IOFF    EQU     7B29H           ;   its offset in its part (2)
SRCH    EQU     7B30H           ;  what / finds, in capitals (30 + a 0)
FN11    EQU     7B50H           ;  K_PARSE's 11 bytes
NLEN    EQU     7B60H           ;  the name's length
OUTF    EQU     7B61H           ;  1: the output is a file (no screen)
HELPM   EQU     7B62H           ;  1: a HELP page, not a manual
PART    EQU     7B63H           ;  the part shown (1 ..)
NPARTS  EQU     7B64H
MSGF    EQU     7B65H           ;  1: "Not found" on the status line
RHEAD   EQU     7B66H           ;  (RHEAD, RTAIL: in this order)
RTAIL   EQU     7B67H
SPART   EQU     7B68H
TOPP    EQU     7B6AH           ;  the top line's place (2)
TOPN    EQU     7B6CH           ;  its number, from 0 (2)
NLINES  EQU     7B6EH           ;  the part's lines (2)
TEND    EQU     7B70H           ;  the part's end (2)
STOPN   EQU     7B72H           ;  (find: where it was)
HST     EQU     7B74H           ;  HELPLD: the record's part (0 its type, 1 a heading, 2 names, 3 summary, 4 page)
HMAT    EQU     7B75H           ;  1: this record is NAME's
HDST    EQU     7B76H           ;  where its next byte goes (2)
NBP     EQU     7B78H           ;  the names' next byte (2)
TABE    EQU     7B7AH           ;  MAN alone: the names' table's end (2)
CURP    EQU     7B7CH           ;   the one being shown (2)
LINES   EQU     7B7EH           ;   the lines on this screen
NPM     EQU     7B7FH           ;   its parts
NBUF    EQU     7B80H           ;  a record's names (64); MAN alone: a manual's first line
TAB     EQU     5000H           ; MAN alone: the names, 8 bytes each, in order
TABTOP  EQU     6B00H           ;  (864 at most)
VEND    EQU     7BC0H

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
        LBR     INIT
NM3:    GLO     RC
        LBZ     MLIST           ; MAN alone: the list
        LOAD    RD, NLEN
        GLO     RC
        STR     RD
        LDI     1               ; part 1: the manual?
        SEP     R4
        DW      LOADP
        BNF     MAN1
        SEP     R4              ; no: its HELP page?
        DW      HELPLD
        BNF     MAN2
        SEP     R4
        DW      K_PIN
        DB      0DH,'No manual or help page for ',0
        LOAD    RF, NAME
        SEP     R4
        DW      KSTR
        SEP     R4
        DW      K_PIN
        DB      '. HELP lists the commands, DIR /MAN the manuals.',0DH,0AH,0
        LBR     ST1
MAN1:   LOAD    RD, NPARTS      ; its parts: NAME2.MAN .. NAME9.MAN, while they are there (a name of 8: none)
        LDI     1
        STR     RD
        LOAD    RD, NLEN
        LDN     RD
        XRI     8
        BZ      MAN3
MN2:    LOAD    RD, NPARTS      ; (the count kept in memory: the card's routines use most registers)
        LDN     RD
        ADI     1
        SEP     R4
        DW      BPATH
        SEP     R4
        DW      FINDF
        BDF     MAN3
        LOAD    RD, NPARTS
        LDN     RD
        ADI     1
        STR     RD
        XRI     9
        BNZ     MN2
        BR      MAN3
MAN2:   LOAD    RD, NPARTS      ; a HELP page: one part
        LDI     1
        STR     RD
        LOAD    RD, HELPM
        LDI     1
        STR     RD
MAN3:   SEP     R4              ; the output from here on: where the line said (hold.inc)
        DW      GOUTO
        LOAD    RD, OUTF
        LDN     RD
        LBZ     VIEW
; ---- to a file: every part, as CAT puts text out
PO1:    LOAD    RF, TXT         ; (RF: F_TYPE keeps it, as CAT counts on)
PO2:    GHI     RF
        PHI     R8
        GLO     RF
        PLO     R8
        SEP     R4
        DW      ATEND
        LBDF    PO5
        LDA     RF
        XRI     0DH
        BZ      PO2
        XRI     0DH XOR 0AH
        LBZ     PO3
        XRI     0AH
        SEP     R4
        DW      F_TYPE
        LBR     PO2
PO3:    SEP     R4
        DW      K_PCRLF
        LBR     PO2
PO5:    LOAD    RD, PART
        LDN     RD
        STR     R2
        LOAD    RD, NPARTS
        LDN     RD
        XOR
        BZ      DONE
        LDN     R2
        ADI     1
        SEP     R4
        DW      LOADP
        LBNF    PO1
DONE:   SEP     R5
USE:    SEP     R4
        DW      K_PIN
        DB      'MAN name - its manual (in /MAN), or its HELP page. Up Down PgUp PgDn, / finds, ^Q quits.',0DH,0AH,0
ST1:    LOAD    RD, K_STAT
        LDI     1
        STR     RD
        SEP     R5
OLD:    SEP     R4
        DW      K_PIN
        DB      'Not for this kernel - install LTOS again.',0DH,0AH,0
        SEP     R5
KSTR:   LDA     RF              ; the text at RF to the output
        BZ      KS9
        SEP     R4
        DW      F_TYPE
        BR      KSTR
KS9:    SEP     R5

; ==== the viewer
VIEW:
VD:     SEP     R4
        DW      DRAW
VK:     SEP     R4
        DW      RKEY            ; D = the key
        PLO     RC
        LOAD    RD, MSGF
        LDI     0
        STR     RD
        LOAD    R8, KEYT        ; (the key, where it goes)
VK1:    LDA     R8
        BZ      VK
        STR     R2
        GLO     RC
        XOR
        BZ      VK2
        INC     R8
        INC     R8
        BR      VK1
VK2:    LDA     R8
        PHI     RA
        LDN     R8
        PLO     RA
        LOAD    R8, VK3 + 1     ; an LBR there
        GHI     RA
        STR     R8
        INC     R8
        GLO     RA
        STR     R8
VK3:    LBR     VD              ; (patched: stays an LBR)
KEYT:   DB      11H             ; ^Q
        DW      QUIT
        DB      '?'
        DW      KEYS
        DB      0BH             ; ^K, as ?
        DW      KEYS
        DB      KDN
        DW      DOWN1
        DB      'j'
        DW      DOWN1
        DB      0DH
        DW      DOWN1
        DB      0AH
        DW      DOWN1
        DB      KUP
        DW      UP1
        DB      'k'
        DW      UP1
        DB      KPGDN
        DW      PGDN
        DB      ' '
        DW      PGDN
        DB      'f'
        DW      PGDN
        DB      06H
        DW      PGDN
        DB      16H
        DW      PGDN
        DB      KPGUP
        DW      PGUP
        DB      'b'
        DW      PGUP
        DB      02H
        DW      PGUP
        DB      19H
        DW      PGUP
        DB      KHOME
        DW      HOME
        DB      'g'
        DW      HOME
        DB      '<'
        DW      HOME
        DB      KEND
        DW      ENDK
        DB      'G'
        DW      ENDK
        DB      '>'
        DW      ENDK
        DB      '/'
        DW      SEARCH
        DB      'n'
        DW      FINDN
        DB      0

QUIT:   SEP     R4
        DW      TPIN
        DB      1BH,'[0m',1BH,'[2J',1BH,'[H',0
        SEP     R5
DOWN1:  SEP     R4
        DW      NEXTL
        LBNF    VD
        SEP     R4              ; at the part's end: the next part
        DW      NXPART
        LBR     VD
UP1:    SEP     R4
        DW      PREVL
        LBNF    VD
        SEP     R4
        DW      PVPART
        LBR     VD
PGDN:   SEP     R4
        DW      NEXTL
        BNF     PD1
        SEP     R4
        DW      NXPART
        LBR     VD
PD1:    LDI     ROWS - 2
        PLO     R7
PD2:    SEP     R4
        DW      NEXTL
        LBDF    VD
        DEC     R7
        GLO     R7
        BNZ     PD2
        LBR     VD
PGUP:   SEP     R4
        DW      PREVL
        BNF     PU1
        SEP     R4
        DW      PVPART
        LBR     VD
PU1:    LDI     ROWS - 2
        PLO     R7
PU2:    SEP     R4
        DW      PREVL
        LBDF    VD
        DEC     R7
        GLO     R7
        BNZ     PU2
        LBR     VD
HOME:   SEP     R4
        DW      TOPH
        LBR     VD
ENDK:   SEP     R4
        DW      TOEND
        LBR     VD

KEYS:   LOAD    R8, KEYB        ; ?: every key, until a key
        SEP     R4
        DW      TSTR
        SEP     R4
        DW      GETK
        SEP     R4
        DW      TPIN
        DB      1BH,'[2J',0
        LBR     VD

; NXPART: the next part (if there is one), at its top. PVPART: the one before, at its end.
NXPART: LOAD    RD, PART
        LDN     RD
        STR     R2
        LOAD    RD, NPARTS
        LDN     RD
        XOR
        BZ      NP9
        LDN     R2
        ADI     1
        SEP     R4
        DW      LOADP
NP9:    SEP     R5
PVPART: LOAD    RD, PART
        LDN     RD
        SMI     1
        BZ      NP9
        SEP     R4
        DW      LOADP
        BDF     NP9
        LBR     TOEND

; TOPH: the top line the text's first. TOEND: as far down as it goes (the last screen).
TOPH:   LOAD    RD, TOPP
        LDI     HIGH(TXT)
        STR     RD
        INC     RD
        LDI     LOW(TXT)
        STR     RD
        LOAD    RD, TOPN
        LDI     0
        STR     RD
        INC     RD
        STR     RD
        SEP     R5
TOEND:  SEP     R4
        DW      NEXTL
        LBNF    TOEND
        SEP     R5

; NEXTL: the top a line down, if more than a screen is left below it (else DF = 1). (RA RD R8 used)
NEXTL:  LOAD    RD, NLINES + 1  ; NLINES - TOPN > ROWS?
        LDN     RD
        STR     R2
        LOAD    RD, TOPN + 1
        LDN     RD
        SD
        PLO     RA
        LOAD    RD, NLINES
        LDN     RD
        STR     R2
        LOAD    RD, TOPN
        LDN     RD
        SDB
        BNF     NL9             ; (TOPN past NLINES: after a find)
        BNZ     NL1
        GLO     RA
        SMI     ROWS + 1
        BNF     NL9
NL1:    SEP     R4
        DW      GTOP
NL2:    LDA     R8
        XRI     0AH
        BNZ     NL2
        BR      STOPD
NL9:    SMI     0               ; DF = 1
        SEP     R5
; STOPD: TOPP = R8, TOPN + 1. STOPU: TOPP = R8, TOPN - 1. (DF = 0)
STOPD:  LOAD    RD, TOPN + 1
        LDN     RD
        ADI     1
        STR     RD
        DEC     RD
        LDN     RD
        ADCI    0
        STR     RD
        BR      STP
STOPU:  LOAD    RD, TOPN + 1
        LDN     RD
        SMI     1
        STR     RD
        DEC     RD
        LDN     RD
        SMBI    0
        STR     RD
STP:    LOAD    RD, TOPP
        GHI     R8
        STR     RD
        INC     RD
        GLO     R8
        STR     RD
        ADI     0               ; DF = 0
        SEP     R5
GTOP:   LOAD    RD, TOPP        ; R8 = TOPP
        LDA     RD
        PHI     R8
        LDN     RD
        PLO     R8
        SEP     R5
; PREVL: the top a line up (DF = 1: at the top already)
PREVL:  LOAD    RD, TOPN
        LDA     RD
        BNZ     PL1
        LDN     RD
        BZ      NL9
PL1:    SEP     R4
        DW      GTOP
        DEC     R8              ; (the LF before it)
PL2:    GLO     R8              ; back to the line's start
        XRI     LOW(TXT)
        BNZ     PL3
        GHI     R8
        XRI     HIGH(TXT)
        BZ      STOPU
PL3:    DEC     R8
        LDN     R8
        XRI     0AH
        BNZ     PL2
        INC     R8
        BR      STOPU

; ATEND: DF = 1 if R8 is at TEND
ATEND:  LOAD    RD, TEND + 1
        GLO     R8
        SEX     RD
        XOR
        DEC     RD
        SEX     R2
        BNZ     AE0
        GHI     R8
        SEX     RD
        XOR
        SEX     R2
        BNZ     AE0
        SMI     0
        SEP     R5
AE0:    ADI     0
        SEP     R5

; DRAW: the screen from the top line; the status line. A key that comes: it stops there (the key is kept).
DRAW:   SEP     R4
        DW      TPIN
        DB      1BH,'[H',0
        SEP     R4
        DW      GTOP
        LDI     ROWS
        PLO     R9
DR1:    SEP     R4
        DW      ATEND
        BDF     DR5
        LDI     79              ; R7.0: columns left
        PLO     R7
DR2:    LDA     R8
        XRI     0AH
        BZ      DR5
        XRI     0AH XOR 0DH
        BZ      DR2
        XRI     0DH XOR 09H
        BNZ     DR3
        LDI     ' ' XOR 09H
DR3:    XRI     09H
        PLO     RC
        GLO     R7
        BZ      DR2
        DEC     R7
        GLO     RC
        SEP     R4
        DW      TXB
        BR      DR2
DR5:    SEP     R4
        DW      TPIN
        DB      1BH,'[K',0DH,0AH,0
        SEP     R4              ; a key waiting: stop
        DW      KWAIT
        LBDF    DR9
        DEC     R9
        GLO     R9
        LBNZ    DR1
        SEP     R4              ; the status line
        DW      TPIN
        DB      1BH,'[7m ',0
        LOAD    R8, MTXT
        LOAD    RD, HELPM
        LDN     RD
        BZ      DS1
        LOAD    R8, HTXT
DS1:    SEP     R4
        DW      TSTR
        LOAD    R8, NAME
        SEP     R4
        DW      TSTR
        LOAD    RD, NPARTS
        LDN     RD
        XRI     1
        BZ      DS2
        SEP     R4
        DW      TPIN
        DB      '  part ',0
        LOAD    RD, PART
        LDN     RD
        SEP     R4
        DW      PNUM8
        LDI     '/'
        SEP     R4
        DW      TXB
        LOAD    RD, NPARTS
        LDN     RD
        SEP     R4
        DW      PNUM8
DS2:    SEP     R4
        DW      TPIN
        DB      '  line ',0
        LOAD    RD, TOPN
        LDA     RD
        PHI     R7
        LDN     RD
        PLO     R7
        INC     R7
        SEP     R4
        DW      PNUM
        SEP     R4
        DW      TPIN
        DB      ' of ',0
        LOAD    RD, NLINES
        LDA     RD
        PHI     R7
        LDN     RD
        PLO     R7
        SEP     R4
        DW      PNUM
        LOAD    RD, MSGF
        LDN     RD
        BZ      DS3
        SEP     R4
        DW      TPIN
        DB      '   Not found  ',0
        BR      DS4
DS3:    SEP     R4
        DW      TPIN
        DB      '   Up Down PgUp PgDn  / n: find  ?: keys  ^Q: quit ',0
DS4:    SEP     R4
        DW      TPIN
        DB      1BH,'[0m',1BH,'[K',0
DR9:    SEP     R5
MTXT:   DB      'MAN ',0
HTXT:   DB      'HELP ',0

; ---- / : what to find, typed on the status line; then FINDN
SEARCH: SEP     R4
        DW      TPIN
        DB      1BH,'[24;1H',1BH,'[7m Find: ',1BH,'[0m ',1BH,'[K',0
        LOAD    R8, PATHB       ; (typed into PATHB first: Esc leaves SRCH as it was)
        LDI     0
        PLO     R9
SE1:    SEP     R4
        DW      GETK
        PLO     RC
        XRI     0DH
        LBZ     SE5
        GLO     RC
        XRI     1BH
        LBZ     VD
        GLO     RC
        XRI     08H
        LBZ     SE2
        GLO     RC
        XRI     7FH
        BNZ     SE3
SE2:    GLO     R9              ; Backspace
        LBZ     SE1
        DEC     R9
        DEC     R8
        SEP     R4
        DW      TPIN
        DB      08H,' ',08H,0
        LBR     SE1
SE3:    GLO     RC              ; a character: 30 at most
        SMI     ' '
        LBNF    SE1
        GLO     R9
        XRI     30
        LBZ     SE1
        GLO     RC
        SEP     R4
        DW      UPPER
        STR     R8
        INC     R8
        INC     R9
        GLO     RC
        SEP     R4
        DW      TXB
        LBR     SE1
SE5:    GLO     R9              ; Enter alone: the last again
        BZ      FINDN
        LDI     0
        STR     R8
        LOAD    R8, PATHB
        LOAD    RD, SRCH
SE6:    LDA     R8
        STR     RD
        INC     RD
        BNZ     SE6
; FINDN: the next line (after the top one) that holds SRCH, in this part or the ones after. None: as it was.
FINDN:  LOAD    RD, SRCH
        LDN     RD
        LBZ     VD
        LOAD    RD, PART        ; where it was
        LDN     RD
        PLO     RE              ; (LOAD changes D)
        LOAD    RD, SPART
        GLO     RE
        STR     RD
        LOAD    RD, TOPN
        LDA     RD
        PHI     R9
        LDN     RD
        PLO     R9
        LOAD    RD, STOPN
        GHI     R9
        STR     RD
        INC     RD
        GLO     R9
        STR     RD
        SEP     R4
        DW      GTOP
FN1:    SEP     R4              ; past this line
        DW      ATEND
        BDF     FN4
        LDA     R8
        XRI     0AH
        BNZ     FN1
        INC     R9
FN2:    SEP     R4
        DW      ATEND
        BDF     FN4
        SEP     R4
        DW      MATCHL
        BNF     FN1
        LOAD    RD, TOPN        ; found: it is the top line
        GHI     R9
        STR     RD
        INC     RD
        GLO     R9
        STR     RD
        LOAD    RD, TOPP
        GHI     R8
        STR     RD
        INC     RD
        GLO     R8
        STR     RD
        LBR     VD
FN4:    LOAD    RD, PART        ; the part's end: the next part
        LDN     RD
        STR     R2
        LOAD    RD, NPARTS
        LDN     RD
        XOR
        LBZ     FN6
        LDN     R2
        ADI     1
        SEP     R4
        DW      LOADP
        LBDF    FN6
        LOAD    R8, TXT
        LOAD    R9, 0
        LBR     FN2
FN6:    LOAD    RD, SPART       ; not found: back where it was
        LDN     RD
        STR     R2
        LOAD    RD, PART
        LDN     RD
        XOR
        LBZ     FN7
        LDN     R2
        SEP     R4
        DW      LOADP
FN7:    SEP     R4
        DW      TOPH
        LOAD    RD, STOPN
        LDA     RD
        PHI     R9
        LDN     RD
        PLO     R9
        SEP     R4
        DW      GTOP
FN8:    GHI     R9
        BNZ     FN9
        GLO     R9
        BZ      FN10
FN9:    LDA     R8
        XRI     0AH
        BNZ     FN9
        SEP     R4
        DW      STOPD
        DEC     R9
        BR      FN8
FN10:   LOAD    RD, MSGF
        LDI     1
        STR     RD
        LBR     VD
; MATCHL: DF = 1 if the line at R8 holds SRCH (letters in any case). (RA RB RC used; R8 kept)
MATCHL: GHI     R8
        PHI     RB
        GLO     R8
        PLO     RB
ML1:    LDN     RB
        XRI     0AH
        BZ      ML8
        GHI     RB
        PHI     RC
        GLO     RB
        PLO     RC
        LOAD    RA, SRCH
ML2:    LDN     RA              ; SRCH's end: found
        BZ      ML9
        LDA     RC              ; the line's character, in capitals (no call: it would lose M(R2))
        PLO     RE
        SMI     'a'
        BNF     ML3
        SMI     26
        BDF     ML3
        GLO     RE
        SMI     20H
        PLO     RE
ML3:    LDA     RA
        STR     R2
        GLO     RE
        XOR
        BZ      ML2
        INC     RB
        BR      ML1
ML8:    ADI     0               ; DF = 0
        SEP     R5
ML9:    SMI     0               ; DF = 1
        SEP     R5
; UPPER: D in capitals (a-z only); M(R2) kept
UPPER:  PLO     RE
        SMI     'a'
        BNF     UP9
        SMI     26
        BDF     UP9
        GLO     RE
        SMI     20H
        SEP     R5
UP9:    GLO     RE
        SEP     R5

; ==== the files
; BPATH: D = the part: PATHB = /MAN/NAME.MAN (part 1) or /MAN/NAMEn.MAN; RF -> it
BPATH:  PLO     RC
        LOAD    RF, PATHB
        LOAD    R8, MANP
BP1:    LDA     R8
        STR     RF
        INC     RF
        BNZ     BP1
        DEC     RF
        LOAD    R8, NAME
BP2:    LDA     R8
        STR     RF
        INC     RF
        BNZ     BP2
        DEC     RF
        GLO     RC
        XRI     1
        BZ      BP3
        GLO     RC
        ADI     '0'
        STR     RF
        INC     RF
BP3:    LOAD    R8, MANX
BP4:    LDA     R8
        STR     RF
        INC     RF
        BNZ     BP4
        LOAD    RF, PATHB
        SEP     R5
MANP:   DB      '/MAN/',0
MANX:   DB      '.MAN',0
; FINDF: the file at RF (a path) found: DF = 0 (KS_DSIZE its size, ready for KS_LOADF); not there: DF = 1
FINDF:  LOAD    RD, FN11
        SEP     R4
        DW      K_PARSE
        BDF     FF9
        LOAD    RD, FN11
        SEP     R4
        DW      KS_FINDN
        BDF     FF9
        LOAD    RD, KS_DATTR    ; a folder: not it
        LDN     RD
        ANI     10H
        BNZ     FF9
        ADI     0
        SEP     R5
FF9:    SMI     0
        SEP     R5
; LOADIT: the file just found -> TXT (TEND, NLINES; the top line the first). DF = 1: too big, or it failed.
LOADIT: LOAD    RD, KS_DSIZE    ; (high first) 12,287 bytes at most
        LDA     RD
        LBNZ    FF9
        LDA     RD
        LBNZ    FF9
        LDA     RD
        SMI     HIGH(TXTTOP - TXT) ; (TXTTOP - TXT = $2FFF: the high byte decides)
        BNF     LI1
        LBNZ    FF9
LI1:    LOAD    RD, KS_LDDST
        LDI     HIGH(TXT)
        STR     RD
        INC     RD
        LDI     LOW(TXT)
        STR     RD
        LOAD    RD, KS_LDSKIP
        LDI     0
        STR     RD
        SEP     R4
        DW      KS_LOADF
        LBDF    FF9
        LOAD    RD, KS_LDEND
        LDA     RD
        PHI     R8
        LDN     RD
        PLO     R8
; SETEND: R8 = the text's end: a LF put on if the last line has none; TEND, NLINES; the top the first line
SETEND: GLO     R8
        XRI     LOW(TXT)
        BNZ     SE7
        GHI     R8
        XRI     HIGH(TXT)
        LBZ     SE8
SE7:    DEC     R8
        LDA     R8
        XRI     0AH
        LBZ     SE9
SE8:    LDI     0AH
        STR     R8
        INC     R8
SE9:    LOAD    RD, TEND
        GHI     R8
        STR     RD
        INC     RD
        GLO     R8
        STR     RD
        LOAD    R7, 0           ; its lines
        LOAD    R8, TXT
CN1:    SEP     R4
        DW      ATEND
        BDF     CN3
        LDA     R8
        XRI     0AH
        BNZ     CN1
        INC     R7
        BR      CN1
CN3:    LOAD    RD, NLINES
        GHI     R7
        STR     RD
        INC     RD
        GLO     R7
        STR     RD
        SEP     R4
        DW      TOPH
        ADI     0               ; DF = 0
        SEP     R5
; LOADP: D = the part: /MAN/NAMEn.MAN loaded, PART = n. DF = 1: not there (or too big).
LOADP:  STXD
        SEP     R4
        DW      BPATH
        SEP     R4
        DW      FINDF
        IRX
        LBDF    FF9
        LDX
        PLO     RE              ; (LOAD changes D)
        LOAD    RD, PART
        GLO     RE
        STR     RD
        LBR     LOADIT

; HELPLD: NAME's page from /HELP.HLP .. /HELP7.HLP - each read a sector at a time, NAME's record copied out: its
;   summary, a blank line, its page -> TXT. DF = 1: none.
;   /HELP.IDX says where it is (HIDX, HISEEK: code a text replaces, so not once one began to load); no index, or
;   one that does not go with these parts: the parts read in order.
HELPLD: LOAD    RD, TXT         ; (a manual that failed on the way in wrote over them)
        LDN     RD
        XRI     0F8H
        BNZ     HL0
        SEP     R4
        DW      HIDX
        BNF     HL1             ; R7.0 = its part
        BZ      HL0             ; D = 0: no index
        SEP     R5              ; (DF = 1: no such name)
HL0:    LDI     1
        PLO     R7
HL1:    LOAD    RF, PATHB       ; /HELP.HLP, /HELP2.HLP ..
        LOAD    R8, HLPP
HL2:    LDA     R8
        STR     RF
        INC     RF
        BNZ     HL2
        DEC     RF
        GLO     R7
        XRI     1
        BZ      HL3
        GLO     R7
        ADI     '0'
        STR     RF
        INC     RF
HL3:    LOAD    R8, HLPX
HL4:    LDA     R8
        STR     RF
        INC     RF
        BNZ     HL4
        LOAD    RF, PATHB
        GLO     R7              ; (the part's number on the stack)
        STXD
        SEP     R4
        DW      FINDF
        LBDF    HL9
        SEP     R4
        DW      KS_FOPEN
        LOAD    RD, HST         ; HST HMAT 0, HDST = TXT
        LDI     0
        STR     RD
        INC     RD
        STR     RD
        INC     RD
        LDI     HIGH(TXT)
        STR     RD
        INC     RD
        LDI     LOW(TXT)
        STR     RD
        LOAD    RD, IXF
        LDN     RD
        LBZ     HF1
        SEP     R4
        DW      HISEEK
        LBDF    HL9
        BR      HF2
HF1:    SEP     R4
        DW      KS_FREAD        ; RC = its bytes in DATBUF
        LBDF    HL9
        LOAD    RF, KS_DATBUF
HF2:    GHI     RC
        BNZ     HF3
        GLO     RC
        BZ      HF1
HF3:    DEC     RC
        LDA     RF
        PLO     RB              ; RB.0 = the byte
        LOAD    RD, HST
        LDN     RD
        BZ      HS0
        SMI     1
        LBZ     HS1
        SMI     1
        LBZ     HS2
        SMI     1
        LBZ     HS3
        GLO     RB              ; 4: the page
        BNZ     HS4A
        LOAD    RD, HMAT
        LDN     RD
        LBNZ    HDONE
        LBR     HSET0
HS4A:   SEP     R4
        DW      HPUT
        LBR     HF2
HS0:    GLO     RB              ; a record's type: 0 the end, 1 a heading, 2 a command
        LBZ     HL9
        XRI     2
        BNZ     HSET1
        LOAD    RD, NBP
        LDI     HIGH(NBUF)
        STR     RD
        INC     RD
        LDI     LOW(NBUF)
        STR     RD
        LDI     2
        BR      HSET
HS1:    GLO     RB              ; a heading: to its 0
        LBNZ    HF2
HSET0:  LDI     0
        BR      HSET
HSET1:  LDI     1
HSET:   STR     R2
        LOAD    RD, HST
        LDN     R2
        STR     RD
        LBR     HF2
HS2:    LOAD    RD, NBP         ; the names (63 kept)
        LDA     RD
        PHI     R8
        LDN     RD
        PLO     R8
        XRI     LOW(NBUF + 63)
        BZ      HS2A
        GLO     RB
        STR     R8
        INC     R8
        GLO     R8
        STR     RD
HS2A:   GLO     RB
        LBNZ    HF2
        STR     R8              ; their end: NAME one of them?
        LOAD    R8, NBUF
        SEP     R4
        DW      NAMEQ
        LDI     0
        SHLC
        PLO     RE              ; (LOAD changes D)
        LOAD    RD, HMAT
        GLO     RE
        STR     RD
        LDI     3
        BR      HSET
HS3:    GLO     RB              ; the summary: then a blank line
        LBNZ    HS4A
        LOAD    RD, HMAT
        LDN     RD
        BZ      HS3A
        LDI     0AH
        PLO     RB
        SEP     R4
        DW      HPUT
        SEP     R4
        DW      HPUT
HS3A:   LDI     4
        BR      HSET
HDONE:  IRX                     ; NAME's page: done (the part's number off the stack)
        LOAD    RD, HDST
        LDA     RD
        PHI     R8
        LDN     RD
        PLO     R8
        LBR     SETEND
HL9:    IRX                     ; the next part
        LDX
        PLO     R7
        LOAD    RD, IXF         ; (the index was wrong: from the first part, then)
        LDN     RD
        BZ      HL9A
        LDI     0
        STR     RD
        LBR     HL0
HL9A:   INC     R7
        GLO     R7
        XRI     8
        LBNZ    HL1
        SMI     0               ; DF = 1: none
        SEP     R5
; HPUT: RB.0 into the text at HDST, if this record is NAME's (and there is room)
HPUT:   LOAD    RD, HMAT
        LDN     RD
        LBZ     HP9
        LOAD    RD, HDST
        LDA     RD
        PHI     R8
        LDN     RD
        PLO     R8
        GHI     R8
        XRI     HIGH(TXTTOP)
        BZ      HP9
        GLO     RB
        STR     R8
        INC     R8
        GLO     R8
        STR     RD
        DEC     RD
        GHI     R8
        STR     RD
HP9:    SEP     R5
HLPP:   DB      '/HELP',0
HLPX:   DB      '.HLP',0
; NAMEQ: R8 at a record's names ("A,B,C", 0): DF = 1 if one is NAME. R8 kept.
NAMEQ:  GHI     R8
        PHI     RB
        GLO     R8
        PLO     RB
NQ1:    LOAD    RA, NAME        ; this name against NAME
NQ2:    LDA     RA
        BZ      NQ4
        STR     R2
        LDA     RB
        XOR
        BZ      NQ2
        DEC     RB
NQ3:    LDA     RB              ; not it: to the next name
        BZ      NQ8
        XRI     ','
        BNZ     NQ3
        LBR     NQ1
NQ4:    LDN     RB              ; NAME ended: the name must too
        BZ      NQ9
        XRI     ','
        BZ      NQ9
        BR      NQ3
NQ8:    ADI     0
        SEP     R5
NQ9:    SMI     0
        SEP     R5

        INCL    "ttyio.inc"
        INCL    "hold.inc"
CEND:

; ==== MAN alone: the manuals in /MAN, in order: "  NAME        its title  (n parts)" - this code lies where a manual's
;   text goes (none is shown by it)
        ORG     TXT
MLIST:  LOAD    RD, NAME        ; /MAN itself: a path into it (/MAN/X.MAN) sets WDIR. (HELPLD looks for this LOAD's
        SEP     R4              ;  first byte, $F8, to know the code here is whole: nothing may come before it)
        DW      GOUTO           ; the output from here on: where the line said (hold.inc; keeps RD)
        LDI     'X'
        STR     RD
        LDI     1
        SEP     R4
        DW      BPATH
        LOAD    RD, FN11
        SEP     R4
        DW      K_PARSE
        LBDF    MLNONE
        LOAD    RD, TABE
        LDI     HIGH(TAB)
        STR     RD
        INC     RD
        LDI     LOW(TAB)
        STR     RD
        LOAD    RD, KS_PAT      ; ????????.MAN
        LDI     8
        PLO     RC
MX1:    LDI     '?'
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        BNZ     MX1
        LDI     'M'
        STR     RD
        INC     RD
        LDI     'A'
        STR     RD
        INC     RD
        LDI     'N'
        STR     RD
        SEP     R4
        DW      KS_DOPEN
MX2:    SEP     R4
        DW      KS_DNEXT        ; RF -> the next one's entry
        BDF     MX8
        LOAD    RD, KS_DATTR    ; not a folder, not hidden
        LDN     RD
        ANI     1EH
        BNZ     MX2
        LOAD    RD, TABE        ; RA = the table's end: its name there ...
        LDA     RD
        PHI     RA
        LDN     RD
        PLO     RA
        GHI     RA
        XRI     HIGH(TABTOP)
        BZ      MX8
        LDI     8
        PLO     RC
MX3:    LDA     RF
        STR     RA
        INC     RA
        DEC     RC
        GLO     RC
        BNZ     MX3
        GLO     RA
        STR     RD
        DEC     RD
        GHI     RA
        STR     RD
; ... then up past the names after it
        LDI     8               ; (RA: back to it)
        PLO     RC
MX4:    DEC     RA
        DEC     RC
        GLO     RC
        BNZ     MX4
MX5:    GLO     RA              ; the first: done
        XRI     LOW(TAB)
        BNZ     MX5A
        GHI     RA
        XRI     HIGH(TAB)
        BZ      MX2
MX5A:   GLO     RA              ; RC = the name before it, RD = it
        PLO     RD
        SMI     8
        PLO     RC
        GHI     RA
        PHI     RD
        SMBI    0
        PHI     RC
        LDI     8
        PLO     RB
MX6:    LDA     RC
        STR     R2
        LDA     RD
        SM                      ; its byte - the one before's
        BNZ     MX6A
        DEC     RB
        GLO     RB
        BNZ     MX6
        BR      MX2
MX6A:   BDF     MX2             ; in order
        GLO     RA              ; not: the two change places
        PLO     RD
        SMI     8
        PLO     RC
        PLO     RA
        GHI     RA
        PHI     RD
        SMBI    0
        PHI     RC
        PHI     RA
        LDI     8
        PLO     RB
MX7:    LDN     RC
        PLO     RE
        LDN     RD
        STR     RC
        GLO     RE
        STR     RD
        INC     RC
        INC     RD
        DEC     RB
        GLO     RB
        BNZ     MX7
        BR      MX5
MX8:    LOAD    RD, CURP        ; shown from the first
        LDI     HIGH(TAB)
        STR     RD
        INC     RD
        LDI     LOW(TAB)
        STR     RD
        SEP     R4
        DW      MLEND
        LBDF    MLNONE
        SEP     R4
        DW      K_PIN
        DB      'The manuals (MAN name shows one):',0
        SEP     R4
        DW      MNEWL
MP1:    SEP     R4
        DW      MLEND
        LBDF    MP9
        LOAD    R8, NAME        ; NAME = it, without its spaces; NLEN
        LDI     8
        PLO     RC
MP2:    LDA     RA
        XRI     ' '
        BZ      MP3
        XRI     ' '
        STR     R8
        INC     R8
        DEC     RC
        GLO     RC
        BNZ     MP2
MP3:    LDI     0
        STR     R8
        LOAD    RD, NLEN
        GLO     R8              ; (NAME is page-aligned)
        STR     RD
        LOAD    RD, CURP        ; CURP: the next one
        INC     RD
        LDN     RD
        ADI     8
        STR     RD
        DEC     RD
        LDN     RD
        ADCI    0
        STR     RD
        GLO     R8              ; part 2-9 of one that is here: shown with it, not by itself
        SMI     2
        BNF     MP5
        DEC     R8
        LDN     R8
        SMI     '2'
        BNF     MP5
        SMI     8
        BDF     MP5
        LDN     R8
        STXD
        LDI     0
        STR     R8
        SEP     R4
        DW      MFIND
        LOAD    RD, NLEN        ; (LOAD keeps DF)
        LDN     RD
        PLO     R8
        LDI     HIGH(NAME)
        PHI     R8
        DEC     R8
        IRX
        LDX
        STR     R8
        LBNF    MP1
MP5:    LOAD    RD, NPM         ; its parts: NAME2 .. NAME9, while they are there (a name of 8: none)
        LDI     1
        STR     RD
        LOAD    RD, NLEN
        LDN     RD
        PLO     R8
        XRI     8
        BZ      MP7
MP6:    LOAD    RD, NPM
        LDN     RD
        XRI     9
        BZ      MP6A
        SEP     R4
        DW      MEND
        LOAD    RD, NPM
        LDN     RD
        ADI     '1'
        STR     R8
        INC     R8
        LDI     0
        STR     R8
        SEP     R4
        DW      MFIND
        BDF     MP6A
        LOAD    RD, NPM
        LDN     RD
        ADI     1
        STR     RD
        BR      MP6
MP6A:   SEP     R4              ; (NAME as it was)
        DW      MEND
        LDI     0
        STR     R8
MP7:    SEP     R4              ; its first line -> NBUF
        DW      MTITLE
        LDI     ' '             ; "  NAME", to column 14
        SEP     R4
        DW      F_TYPE
        LDI     ' '
        SEP     R4
        DW      F_TYPE
        LOAD    RF, NAME
        SEP     R4
        DW      KSTR
        LOAD    RD, NLEN
        LDN     RD
        PLO     RB
MP8:    LDI     ' '
        SEP     R4
        DW      F_TYPE
        INC     RB
        GLO     RB
        XRI     12
        BNZ     MP8
        LOAD    RF, NBUF        ; its title: what comes after "NAME - " (no " - ": all of the line)
MT1:    LDA     RF
        BZ      MT2
        XRI     ' '
        BNZ     MT1
        LDN     RF
        XRI     '-'
        BNZ     MT1
        INC     RF
        LDN     RF
        XRI     ' '
        BNZ     MT1
        INC     RF
        BR      MT3
MT2:    LOAD    RF, NBUF
MT3:    SEP     R4
        DW      KSTR
        LOAD    RD, NPM
        LDN     RD
        XRI     1
        LBZ     MT4
        SEP     R4
        DW      K_PIN
        DB      '  (',0
        LOAD    RD, NPM
        LDN     RD
        ADI     '0'
        SEP     R4
        DW      F_TYPE
        SEP     R4
        DW      K_PIN
        DB      ' parts)',0
MT4:    SEP     R4
        DW      MNEWL
        LBR     MP1
MP9:    SEP     R4
        DW      K_PIN
        DB      'A command with no manual: MAN name shows its HELP page.',0
        SEP     R4
        DW      K_PCRLF
        SEP     R5
MLNONE: SEP     R4
        DW      K_PIN
        DB      'There are no manuals in /MAN.',0DH,0AH,0
        LBR     USE
; MLEND: RA = CURP; DF = 1 if it is the table's end
MLEND:  LOAD    RD, CURP
        LDA     RD
        PHI     RA
        LDN     RD
        PLO     RA
        LOAD    RD, TABE + 1
        GLO     RA
        SEX     RD
        XOR
        DEC     RD
        SEX     R2
        LBNZ    AE0
        GHI     RA
        SEX     RD
        XOR
        SEX     R2
        LBNZ    AE0
        SMI     0
        SEP     R5
; MEND: R8 = the end of NAME (its NLEN letters)
MEND:   LOAD    RD, NLEN
        LDN     RD
        PLO     R8
        LDI     HIGH(NAME)
        PHI     R8
        SEP     R5
; MFIND: NAME in the table? DF = 0: yes. (RA RB RC RD used)
MFIND:  LOAD    RA, TAB
MF1:    LOAD    RD, TABE + 1    ; the end: no
        GLO     RA
        STR     R2
        LDN     RD
        XOR
        BNZ     MF2
        DEC     RD
        GHI     RA
        STR     R2
        LDN     RD
        XOR
        LBZ     FF9
MF2:    LOAD    RC, NAME        ; RB.0: letters left, RB.1: one differs
        LDI     8
        PLO     RB
        LDI     0
        PHI     RB
MF3:    LDN     RC              ; (past NAME's end: spaces)
        BNZ     MF4
        LDI     ' '
        BR      MF4A
MF4:    INC     RC
MF4A:   STR     R2
        LDA     RA
        XOR
        BZ      MF5
        LDI     1
        PHI     RB
MF5:    DEC     RB
        GLO     RB
        BNZ     MF3
        GHI     RB
        BNZ     MF1
        ADI     0               ; DF = 0
        SEP     R5
; MTITLE: the first line of /MAN/NAME.MAN -> NBUF (52 letters at most; "" if it cannot be read)
MTITLE: LOAD    RD, NBUF
        LDI     0
        STR     RD
        LDI     1
        SEP     R4
        DW      BPATH
        SEP     R4
        DW      FINDF
        LBDF    MTT9
        SEP     R4
        DW      KS_FOPEN
        SEP     R4
        DW      KS_FREAD        ; RC = its bytes in DATBUF
        BDF     MTT9
        LOAD    RF, KS_DATBUF
        LOAD    RD, NBUF
        LDI     62
        PLO     RB
MTT1:   GHI     RC
        BNZ     MTT2
        GLO     RC
        BZ      MTT8
MTT2:   DEC     RC
        LDA     RF
        STR     R2
        SMI     ' '             ; the line's end
        BNF     MTT8
        LDN     R2
        STR     RD
        INC     RD
        DEC     RB
        GLO     RB
        BNZ     MTT1
MTT8:   LDI     0
        STR     RD
MTT9:   SEP     R5
; MNEWL: a new line; after 22 on the screen, a key (Q, Ctrl-C, Esc: back to the prompt), as HELP's
MNEWL:  SEP     R4
        DW      K_PCRLF
        LOAD    RD, OUTF        ; to a file: no pages
        LDN     RD
        BNZ     MTT9
        LOAD    RD, LINES
        LDN     RD
        ADI     1
        STR     RD
        XRI     22
        BNZ     MTT9
        STR     RD
        SEP     R4
        DW      K_PIN
        DB      '-- more: a key goes on, Q stops --',0
        SEP     R4
        DW      F_READ
        PLO     RB
        SEP     R4
        DW      K_PIN
        DB      0DH,'                                  ',0DH,0
        GLO     RB
        ANI     0DFH
        XRI     'Q'
        LBZ     K_MAIN
        GLO     RB
        XRI     03H
        LBZ     K_MAIN
        GLO     RB
        XRI     11H
        LBZ     K_MAIN
        GLO     RB
        XRI     1BH
        LBZ     K_MAIN
        SEP     R5
INIT:   SEP     R4
        DW      KS_MNTCHK
        LOAD    RD, VARS
        LDI     VEND - VARS
        PLO     RC
ZV:     LDI     0
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        BNZ     ZV
        LOAD    RA, KTXT        ; the key screen, out of the text's way
        LOAD    RD, KEYB
        LOAD    RC, PEND - KTXT
ZK:     LDA     RA
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        BNZ     ZK
        GHI     RC
        BNZ     ZK
        LOAD    RD, HOLDV       ; the output a file (or NUL; held, hold.inc): the text out, no screen
        LDN     RD
        PLO     RE              ; (LOAD changes D)
        LOAD    RD, OUTF
        GLO     RE
        STR     RD
        SEP     R4              ; the name: 8 letters at most, in capitals (an extension left out)
        DW      K_SKIPSP
        LOAD    RD, NAME
        LDI     0
        PLO     RC
NM1:    LDN     RF
        LBZ     NMX
        XRI     ' '
        LBZ     NMX
        XRI     ' ' XOR '.'
        LBZ     NMX
        GLO     RC
        XRI     8
        LBZ     USE
        LDA     RF
        SEP     R4
        DW      UPPER
        STR     RD
        INC     RD
        INC     RC
        LBR     NM1
NMX:    GLO     RC              ; (MAN alone, or to a file: not said)
        LBZ     NM3
        LOAD    RD, OUTF
        LDN     RD
        LBNZ    NM3
        SEP     R4              ; (over 5 seconds at 1.75 MHz; the first screen clears it)
        DW      K_PIN
        DB      'Starting up...',0
        LBR     NM3
; HIDX: NAME in /HELP.IDX: DF = 0, R7.0 = its part, IOFF its record's offset in it, IXF = 1. DF = 1: D = 0 no index
;   (or it could not be read), 1 no such name in it
HIDX:   LOAD    RF, HIXN
        SEP     R4
        DW      FINDF
        BDF     HX8
        LOAD    RD, KS_DSIZE    ; (high first) it fits in TAB?
        LDA     RD
        BNZ     HX8
        LDA     RD
        BNZ     HX8
        LDA     RD
        SMI     HIGH(TABTOP - TAB)
        BDF     HX8
        LOAD    RD, KS_LDDST
        LDI     HIGH(TAB)
        STR     RD
        INC     RD
        LDI     LOW(TAB)
        STR     RD
        LOAD    RD, KS_LDSKIP
        LDI     0
        STR     RD
        SEP     R4
        DW      KS_LOADF
        BDF     HX8
        LOAD    RD, KS_LDEND
        LDA     RD
        PHI     R8
        LDN     RD
        PLO     R8
        LDI     0               ; two 0s after it: one that is not an index stops there (a part 0)
        STR     R8
        INC     R8
        STR     R8
        LOAD    R8, TAB
HX1:    LDN     R8
        BZ      HX7
        SEP     R4
        DW      NAMEQ           ; (R8 kept)
HX2:    LDA     R8              ; past the names (DF kept)
        BNZ     HX2
        BDF     HX3
        LDA     R8              ; not it: past its part (1-7, or it is no index) and offset
        BZ      HX8
        SMI     8
        BDF     HX8
        INC     R8
        INC     R8
        BR      HX1
HX3:    LDA     R8
        PLO     R7
        LOAD    RD, IXF
        LDI     1
        STR     RD
        INC     RD
        LDA     R8
        STR     RD
        INC     RD
        LDN     R8
        STR     RD
        ADI     0
        SEP     R5
HX7:    SMI     0
        LDI     1
        SEP     R5
HX8:    SMI     0
        LDI     0
        SEP     R5
HIXN:   DB      '/HELP.IDX',0
; HISEEK: the part just opened, at NAME's record (HSEEK)
HISEEK: LOAD    RD, IOFF
        LDA     RD
        PHI     RA
        LDN     RD
        PLO     RA
        INCL    "hlpseek.inc"
; ? shows these (START puts them at KEYB)
KTXT:   DB      1BH,'[2J',1BH,'[H',1BH,'[7m MAN and HELP - every key ',1BH,'[0m',0DH,0AH,0DH,0AH
        DB      ' Up Down        a line',0DH,0AH
        DB      ' PgUp PgDn      a screen, and on to the next part',0DH,0AH
        DB      ' Home End       the start and the end of this part',0DH,0AH
        DB      ' /              find words: type them, Enter',0DH,0AH
        DB      ' n              the next place they are',0DH,0AH
        DB      0DH,0AH
        DB      ' ^Q             leave',0DH,0AH
        DB      ' Esc            drops the question',0DH,0AH
        DB      0DH,0AH
        DB      ' Any key: back.',0
PEND:
        END
