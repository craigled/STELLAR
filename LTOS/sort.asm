; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; sort.asm - SORT.PRG: SORT [-r] [-n] [-u] name - the file's lines in order.
;   (none) by their characters (byte by byte; a shorter line first when it is the start of the other)
;   -n     by the number at the start (spaces, then - and digits; none: 0), the same number: as above
;   -r     the other way round        -u   a line the same as the one before it left out
; Lines: CR dropped, up to 255 characters kept (as EROFF, UNIQ). A file of any size: what fits in memory (about 12 KB) is
; sorted there, a Shell sort of the lines' addresses. A bigger one is a merge sort: each memoryful, sorted, is a run in
; /_SORT1.TMP; then MK runs at a time are merged into one, to and fro between _SORT1.TMP and _SORT2.TMP, until MK or
; fewer are left - and those are merged straight to the output. The files are deleted at the end. The card needs room
; for a copy of the file (two for a file over about 100 KB).
;   A run: its bytes (4, high first), then its lines, 0-ended, in the output's order (-r too); it starts at a sector.
;   A stream (4 pages, from MB on), a run being merged: its sector (512); its line now (256, 0-ended); then FCLUS FSEC
;   FREM as the kernel has them (7), where it is in the sector (2), the bytes left there (2), 1 = there is a line.
; verify_uniqsort.py holds it to Python's answer.
        CPU     1802
        INCL    "ltos.inc"
        INCL    "kapi.inc"
        INCL    "out/ksyms.inc"

LASTL   EQU     7940H           ; -u: the last line out (above wkeep.inc's)
CUR     EQU     7A80H           ; the line being read (255 + 0)
SOFF    EQU     7               ; in a stream's 4th page: where, left, a line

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
        LOAD    RD, OPTR        ; OPTR, OPTN, OPTU, LEN = 0
        LDI     0
        STR     RD
        INC     RD
        STR     RD
        INC     RD
        STR     RD
        INC     RD
        STR     RD
OPT1:   SEP     R4              ; the options: -r -n -u (together or apart)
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
        XRI     'r'
        LBNZ    OPT3
        LOAD    RD, OPTR
        LBR     OPT5
OPT3:   XRI     'r' XOR 'n'
        LBNZ    OPT4
        LOAD    RD, OPTN
        LBR     OPT5
OPT4:   XRI     'n' XOR 'u'
        LBNZ    USE
        LOAD    RD, OPTU
OPT5:   LDI     1
        STR     RD
        LBR     OPT2
OPT9:   LDN     RF
        LBZ     USE
        SEP     R4
        DW      KS_NAMEARG      ; (not there, a folder ...: the kernel says so, back to the prompt)
        SEP     R4
        DW      KS_FOPEN
        SEP     R4              ; "Starting up..." (startup.inc)
        DW      STUP
        SEP     R4
        DW      EMPTY
; ---- the file a sector at a time; each line onto the heap
        LOAD    RD, NRUN        ; no runs, no spinning; the writer is not ours
        LDI     0
        STR     RD
        INC     RD
        STR     RD
        LOAD    RD, TURN
        LDI     0
        STR     RD
        LOAD    RD, WOP
        LDI     0
        STR     RD
RD1:    SEP     R4
        DW      KS_FREAD        ; RC = its bytes in DATBUF
        LBDF    REOF
        LOAD    RF, KS_DATBUF
RD2:    GHI     RC
        LBNZ    RD3
        GLO     RC
        LBZ     RD1
RD3:    DEC     RC
        LDA     RF
        XRI     0DH
        LBZ     RD2             ; CR: dropped
        XRI     0DH XOR 0AH
        LBZ     RDLF
        XRI     0AH
        LBZ     RD2             ; a 0 byte: dropped (a line ends with one here)
        PLO     RE              ; RE.0 = the character
        LOAD    RD, LEN
        LDN     RD
        XRI     0FFH
        LBZ     RD2             ; 255 kept: the rest dropped
        XRI     0FFH
        ADI     LOW(CUR)
        PLO     RB
        LDI     HIGH(CUR)
        ADCI    0
        PHI     RB
        GLO     RE
        STR     RB
        LDN     RD
        ADI     1
        STR     RD
        LBR     RD2
RDLF:   SEP     R4              ; a line: onto the heap (RF, RC kept)
        DW      KEEP
        LBR     RD2
REOF:   LBNZ    ERRRD           ; (D = 2: not the end, it could not be read)
        LOAD    RD, LEN         ; a last line with no LF
        LDN     RD
        LBZ     REO1
        SEP     R4
        DW      KEEP
REO1:   LOAD    RD, NRUN
        LDA     RD
        STR     R2
        LDN     RD
        OR
        LBNZ    BIG
        SEP     R4              ; all of it in memory
        DW      SRT
        SEP     R4              ; ... and rubbed out
        DW      STUPE
        SEP     R4              ; the output from here on: where the line said (hold.inc)
        DW      GOUTO
        LOAD    RD, EMODE
        LDI     0
        STR     RD
        LOAD    RD, LASTF       ; nothing out yet
        LDI     0
        STR     RD
        LBR     OUT
USE:    SEP     R4
        DW      K_PIN
        DB      'SORT [-r] [-n] [-u] name - the lines in order (-r reversed, -n by number, -u no repeats)',0DH,0AH,0
ERR1:   LOAD    RD, K_STAT
        LDI     1
        STR     RD
        SEP     R5
OLD:    SEP     R4
        DW      K_PIN
        DB      'Not for this kernel - install LTOS again.',0DH,0AH,0
        SEP     R5
; EMPTY: the heap with no lines.
EMPTY:  LOAD    RD, TXP         ; TXP = HEAP (the lines go up from it); PTRB = PTOP (their addresses go down)
        LDI     HIGH(HEAP)
        STR     RD
        INC     RD
        LDI     LOW(HEAP)
        STR     RD
        LOAD    RD, PTRB
        LDI     HIGH(PTOP)
        STR     RD
        INC     RD
        LDI     LOW(PTOP)
        STR     RD
        LOAD    RD, NL          ; no lines yet
        LDI     0
        STR     RD
        INC     RD
        STR     RD
        SEP     R5

; KEEP: CUR (LEN characters) onto the heap, 0-ended, and its address below the others; LEN = 0. RF, RC kept.
;       No room: the lines so far are a run on the card (SPILL), then it goes on an empty heap.
KEEP:   LOAD    RD, LEN         ; KLEN = LEN; LEN = 0
        LDN     RD
        PLO     RA
        LDI     0
        STR     RD
        LOAD    RD, KLEN
        GLO     RA
        STR     RD
KP0:    LDI     0               ; RA = LEN + 3 (the line, its 0, its address)
        PHI     RA
        GLO     RA
        ADI     3
        PLO     RA
        GHI     RA
        ADCI    0
        PHI     RA
        LOAD    RD, TXP         ; RB = TXP
        LDA     RD
        PHI     RB
        LDN     RD
        PLO     RB
        GLO     RA              ; RA = TXP + it: past PTRB, no room
        STR     R2
        GLO     RB
        ADD
        PLO     RA
        GHI     RA
        STR     R2
        GHI     RB
        ADC
        PHI     RA
        LOAD    RD, PTRB
        LDA     RD
        STR     R2
        GHI     RA
        SD                      ; PTRB.1 - RA.1
        LBNF    KFULL
        LBNZ    KP1
        LDN     RD
        STR     R2
        GLO     RA
        SD
        LBNF    KFULL
        LBR     KP1
KFULL:  GHI     RF              ; no room (RF, RC kept: the place in DATBUF)
        STXD
        GLO     RF
        STXD
        GHI     RC
        STXD
        GLO     RC
        STXD
        SEP     R4
        DW      SPILL
        IRX
        LDXA
        PLO     RC
        LDXA
        PHI     RC
        LDXA
        PLO     RF
        LDX
        PHI     RF
        LOAD    RD, KLEN
        LDN     RD
        PLO     RA
        LBR     KP0
KP1:    LOAD    RD, PTRB        ; PTRB - 2: RB (the line's address) there
        INC     RD
        LDN     RD
        SMI     2
        STR     RD
        PLO     RA
        DEC     RD
        LDN     RD
        SMBI    0
        STR     RD
        PHI     RA
        GHI     RB
        STR     RA
        INC     RA
        GLO     RB
        STR     RA
        LOAD    RD, KLEN        ; the line (KLEN characters from CUR), then a 0
        LDN     RD
        PLO     RE
        LOAD    RD, CUR
KP4:    GLO     RE
        LBZ     KP5
        LDA     RD
        STR     RB
        INC     RB
        DEC     RE
        LBR     KP4
KP5:    LDI     0
        STR     RB
        INC     RB
        LOAD    RD, TXP
        GHI     RB
        STR     RD
        INC     RD
        GLO     RB
        STR     RD
        LOAD    RD, NL + 1      ; NL + 1
        LDN     RD
        ADI     1
        STR     RD
        DEC     RD
        LDN     RD
        ADCI    0
        STR     RD
        SEP     R5

; ---- the Shell sort: the addresses at PTRB .. (NL of them), gaps NL/2, NL/4 ... 1
SRT:    LOAD    RD, NL          ; GAP = NL / 2
        LDA     RD
        SHR
        PHI     RA
        LDN     RD
        SHRC
        PLO     RA
        LOAD    RD, GAP
        GHI     RA
        STR     RD
        INC     RD
        GLO     RA
        STR     RD
SG1:    LOAD    RD, GAP         ; GAP 0: sorted
        LDA     RD
        STR     R2
        LDN     RD
        OR
        LBZ     SRT9
        LOAD    RD, GAP         ; I = GAP
        LDA     RD
        PHI     RA
        LDN     RD
        PLO     RA
        LOAD    RD, II
        GHI     RA
        STR     RD
        INC     RD
        GLO     RA
        STR     RD
SI1:    LOAD    RD, II          ; I < NL?
        LDA     RD
        PHI     RA
        LDN     RD
        PLO     RA
        LOAD    RD, NL + 1
        LDN     RD
        STR     R2
        GLO     RA
        SM
        DEC     RD
        LDN     RD
        STR     R2
        GHI     RA
        SMB
        LBDF    SG9             ; I >= NL: the next gap
        SEP     R4              ; TMP = A[I]; J = I
        DW      AGET            ; (RA = the index -> RB = A[it])
        LOAD    RD, TMP
        GHI     RB
        STR     RD
        INC     RD
        GLO     RB
        STR     RD
        LOAD    RD, JJ
        GHI     RA
        STR     RD
        INC     RD
        GLO     RA
        STR     RD
SJ1:    LOAD    RD, JJ          ; J >= GAP?
        LDA     RD
        PHI     RA
        LDN     RD
        PLO     RA
        LOAD    RD, GAP + 1
        LDN     RD
        STR     R2
        GLO     RA
        SM
        PLO     RA
        DEC     RD
        LDN     RD
        STR     R2
        GHI     RA
        SMB
        PHI     RA              ; RA = J - GAP
        LBNF    SJ9             ; J < GAP: done
        SEP     R4              ; A[J - GAP] > TMP?
        DW      AGET
        LOAD    RD, PA
        GHI     RB
        STR     RD
        INC     RD
        GLO     RB
        STR     RD
        LOAD    RD, TMP
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        LOAD    RD, PA
        LDA     RD
        PHI     RB
        LDN     RD
        PLO     RB
        LOAD    RD, JGAP
        GHI     RA
        STR     RD
        INC     RD
        GLO     RA
        STR     RD
        SEP     R4
        DW      CMP             ; D: 1 RB's line after RC's
        XRI     1
        LBNZ    SJ9
        LOAD    RD, PA          ; A[J] = A[J - GAP]
        LDA     RD
        PHI     RB
        LDN     RD
        PLO     RB
        LOAD    RD, JJ
        LDA     RD
        PHI     RA
        LDN     RD
        PLO     RA
        SEP     R4
        DW      APUT
        LOAD    RD, JGAP        ; J = J - GAP
        LDA     RD
        PHI     RA
        LDN     RD
        PLO     RA
        LOAD    RD, JJ
        GHI     RA
        STR     RD
        INC     RD
        GLO     RA
        STR     RD
        LBR     SJ1
SJ9:    LOAD    RD, TMP         ; A[J] = TMP
        LDA     RD
        PHI     RB
        LDN     RD
        PLO     RB
        LOAD    RD, JJ
        LDA     RD
        PHI     RA
        LDN     RD
        PLO     RA
        SEP     R4
        DW      APUT
        LOAD    RD, II + 1      ; I + 1
        LDN     RD
        ADI     1
        STR     RD
        DEC     RD
        LDN     RD
        ADCI    0
        STR     RD
        LBR     SI1
SG9:    LOAD    RD, GAP         ; GAP / 2
        LDN     RD
        SHR
        STR     RD
        INC     RD
        LDN     RD
        SHRC
        STR     RD
        LBR     SG1

SRT9:   SEP     R5

; AGET: RA = an index -> RB = A[it] (RA kept). APUT: A[RA] = RB.
AGET:   SEP     R4
        DW      AADR            ; RD -> A[RA]
        LDA     RD
        PHI     RB
        LDN     RD
        PLO     RB
        SEP     R5
APUT:   SEP     R4
        DW      AADR
        GHI     RB
        STR     RD
        INC     RD
        GLO     RB
        STR     RD
        SEP     R5
AADR:   LOAD    RD, PTRB        ; RD = PTRB + 2 RA
        LDA     RD
        PHI     RF
        LDN     RD
        PLO     RF
        GLO     RA
        SHL
        PLO     RD
        GHI     RA
        SHLC
        PHI     RD
        GLO     RF
        STR     R2
        GLO     RD
        ADD
        PLO     RD
        GHI     RF
        STR     R2
        GHI     RD
        ADC
        PHI     RD
        SEP     R5

; CMP: RB, RC -> two lines: D = 1 if RB's comes after RC's, else 0 (as Python's sort: -n by the number, then
;      byte by byte)
CMP:    LOAD    RD, OPTN
        LDN     RD
        LBZ     CB
        SEP     R4              ; -n: the numbers first
        DW      NCMP
        LBZ     CB              ; the same number: byte by byte
        XRI     1
        LBZ     CAFT
        LBR     CNOT
CB:     LDA     RB              ; byte by byte
        STR     R2
        LDA     RC
        SM                      ; (RC's) - (RB's)
        LBNZ    CB1
        LDX
        LBNZ    CB
        LBR     CNOT            ; the same
CB1:    LBNF    CAFT            ; RB's byte larger: after
CNOT:   LDI     0
        SEP     R5
CAFT:   LDI     1
        SEP     R5

; NCMP: RB, RC -> D = 0 the same number, 1 RB's larger, 2 RB's smaller. (RB, RC kept.) A number: spaces and tabs,
;       then - and digits; no digits: 0. Compared as text: the sign, then how many digits (leading 0s left
;       off), then the digits.
NCMP:   GHI     RB              ; (kept: they are compared byte by byte after a tie)
        STXD
        GLO     RB
        STXD
        GHI     RC
        STXD
        GLO     RC
        STXD
        SEP     R4              ; RB: its sign class (NSA) and digits (RB -> them, NLA of them)
        DW      NKEY
        LOAD    RD, NSA
        GLO     R9
        STR     RD
        INC     RD              ; NLA
        GHI     R9
        STR     RD
        INC     RD              ; NPA
        GHI     RF
        STR     RD
        INC     RD
        GLO     RF
        STR     RD
        GHI     RC
        PHI     RB
        GLO     RC
        PLO     RB
        SEP     R4              ; RC's
        DW      NKEY
        LOAD    RD, NSA         ; the classes: 0 negative, 1 zero, 2 positive
        LDN     RD
        STR     R2
        GLO     R9
        SD                      ; A's class - B's
        LBZ     NC2
        LBNF    NCS
        LDI     1
        LBR     NC9
NCS:    LDI     2
        LBR     NC9
NC2:    LDN     RD              ; the same class: zero - the same
        XRI     1
        LBZ     NC9             ; (D = 0)
        INC     RD              ; how many digits
        LDN     RD
        STR     R2
        GHI     R9
        SD                      ; A's - B's
        LBZ     NC4
        LBNF    NC3
        LDI     1               ; A has more: larger
        LBR     NC8
NC3:    LDI     2
        LBR     NC8
NC4:    PLO     RE              ; the digits, one by one (RE.0 = 0 for now)
        INC     RD
        LDA     RD
        PHI     RB
        LDN     RD
        PLO     RB              ; RB -> A's digits, RF -> B's
        LOAD    RD, NLA
        LDN     RD
        PLO     RA
NC5:    GLO     RA
        LBZ     NC8             ; (D = 0: the same)
        LDA     RF
        STR     R2
        LDA     RB
        SM                      ; A's - B's
        LBNZ    NC6
        DEC     RA
        LBR     NC5
NC6:    LBNF    NC7
        LDI     1
        LBR     NC8
NC7:    LDI     2
NC8:    PLO     RE              ; negative numbers: the other way round
        LOAD    RD, NSA
        LDN     RD
        LBNZ    NC8A
        GLO     RE
        LBZ     NC8A
        XRI     3
        PLO     RE
NC8A:   GLO     RE
NC9:    PLO     RE
        IRX                     ; RB, RC back
        LDXA
        PLO     RC
        LDXA
        PHI     RC
        LDXA
        PLO     RB
        LDX
        PHI     RB
        GLO     RE
        SEP     R5

; NKEY: RB -> a line -> R9.0 = its class (0 negative, 1 zero, 2 positive), R9.1 = its digits (leading 0s off),
;       RF -> them. (A line's digits: 255 at most.) Not RE: a call's return uses RE.0, and RE.1 is the
;       Elf2K BIOS's console setting (F_TYPE to the screen goes wrong if it changes).
NKEY:   LDN     RB              ; spaces, tabs
        XRI     ' '
        LBZ     NK1
        LDN     RB
        XRI     09H
        LBNZ    NK2
NK1:    INC     RB
        LBR     NKEY
NK2:    LDI     2
        PLO     R9              ; positive, unless -
        LDN     RB
        XRI     '-'
        LBNZ    NK3
        INC     RB
        LDI     0
        PLO     R9
NK3:    LDN     RB              ; leading zeros
        XRI     '0'
        LBNZ    NK4
        INC     RB
        LBR     NK3
NK4:    GHI     RB
        PHI     RF
        GLO     RB
        PLO     RF
        LDI     0
        PHI     R9
NK5:    LDA     RB              ; the digits
        SMI     '0'
        LBNF    NK6
        SMI     10
        LBDF    NK6
        GHI     R9
        ADI     1
        PHI     R9
        LBR     NK5
NK6:    GHI     R9              ; no digits (or all 0): zero
        LBNZ    NK9
        LDI     1
        PLO     R9
NK9:    SEP     R5

; ---- OUT: the heap's lines in order (-r: from the end), each to EMIT
OUT:    LOAD    RD, II          ; I = 0
        LDI     0
        STR     RD
        INC     RD
        STR     RD
OU1:    LOAD    RD, II          ; I < NL?
        LDA     RD
        PHI     RA
        LDN     RD
        PLO     RA
        LOAD    RD, NL + 1
        LDN     RD
        STR     R2
        GLO     RA
        SM
        DEC     RD
        LDN     RD
        STR     R2
        GHI     RA
        SMB
        LBDF    OU9
        LOAD    RD, OPTR        ; -r: NL - 1 - I
        LDN     RD
        LBZ     OU2
        LOAD    RD, NL + 1
        GLO     RA
        STR     R2
        LDN     RD
        SM
        PLO     RA
        DEC     RD
        GHI     RA
        STR     R2
        LDN     RD
        SMB
        PHI     RA
        DEC     RA
OU2:    SEP     R4
        DW      AGET            ; RB -> the line
        SEP     R4
        DW      EMIT
        LOAD    RD, II + 1      ; I + 1
        LDN     RD
        ADI     1
        STR     RD
        DEC     RD
        LDN     RD
        ADCI    0
        STR     RD
        LBR     OU1
OU9:    SEP     R5

; EMIT: the line at RB: into the run being written (EMODE = 1), or out - but with -u not one the same as the last out.
EMIT:   LOAD    RD, EMODE
        LDN     RD
        LBNZ    WLINE
        LOAD    RD, OPTU
        LDN     RD
        LBZ     EM5
        GHI     RB              ; (RB kept)
        PHI     RC
        GLO     RB
        PLO     RC
        LOAD    RD, LASTF
        LDN     RD
        LBZ     EM3             ; (none yet)
        LOAD    RD, LASTL
EM2:    LDA     RD
        STR     R2
        LDN     RC
        XOR
        LBNZ    EM3
        LDA     RC
        LBNZ    EM2
        SEP     R5              ; the same: left out
EM3:    LOAD    RD, LASTF
        LDI     1
        STR     RD
        GHI     RB              ; LASTL = it
        PHI     RC
        GLO     RB
        PLO     RC
        LOAD    RD, LASTL
EM4:    LDA     RC
        STR     RD
        INC     RD
        LBNZ    EM4
EM5:    LDA     RB
        LBZ     K_PCRLF
        SEP     R4
        DW      F_TYPE
        LBR     EM5

; ==== a file too big for memory
; SPILL: the heap's lines, sorted, are the next run in _SORT1.TMP (opened for the first); the heap empty again.
SPILL:  LOAD    RD, NRUN
        LDA     RD
        STR     R2
        LDN     RD
        OR
        LBNZ    SPL1
        LOAD    RD, TURN        ; it will take a while: something to see
        LDI     1
        STR     RD
        LOAD    RD, SRC         ; _SORT1.TMP
        LDI     1
        STR     RD
        SEP     R4
        DW      WKEEP           ; the line's own > put aside
        SEP     R4
        DW      NEWT
SPL1:   LOAD    RD, NRUN + 1
        SEP     R4
        DW      INC2
        SEP     R4
        DW      SRT
        LOAD    RD, TOT         ; its bytes: TXP - HEAP
        LDI     0
        STR     RD
        INC     RD
        STR     RD
        LOAD    RD, TXP + 1
        LDN     RD
        SMI     LOW(HEAP)
        PLO     RA
        DEC     RD
        LDN     RD
        SMBI    HIGH(HEAP)
        PHI     RA
        LOAD    RD, TOT + 2
        GHI     RA
        STR     RD
        INC     RD
        GLO     RA
        STR     RD
        SEP     R4
        DW      WHDR
        SEP     R4
        DW      OUT
        SEP     R4
        DW      WPAD
        LBR     EMPTY
; INC2: the 2 bytes ending at RD + 1
INC2:   LDN     RD
        ADI     1
        STR     RD
        DEC     RD
        LDN     RD
        ADCI    0
        STR     RD
        SEP     R5

; BIG: all read: the last run, then the merging
BIG:    LOAD    RD, NL
        LDA     RD
        STR     R2
        LDN     RD
        OR
        LBZ     BG1
        SEP     R4
        DW      SPILL
BG1:    SEP     R4
        DW      WCLOSE
BG2:    LOAD    RD, NRUN        ; MK runs or fewer: the last merge
        LDA     RD
        LBNZ    BG3
        LDN     RD
        SMI     MK + 1
        LBNF    BG8
BG3:    LOAD    RD, SRC         ; a pass: SRC -> the other
        LDN     RD
        XRI     3
        STR     RD
        SEP     R4
        DW      NEWT
        LOAD    RD, SRC
        LDN     RD
        XRI     3
        STR     RD
        SEP     R4
        DW      OPENS
        LOAD    RD, NRUN        ; LEFT = NRUN; NRUN = 0
        LOAD    RC, LEFT
        LDN     RD
        STR     RC
        LDI     0
        STR     RD
        INC     RD
        INC     RC
        LDN     RD
        STR     RC
        LDI     0
        STR     RD
BG4:    LOAD    RD, LEFT        ; R7.0 = the runs this time: MK, or what is left
        LDA     RD
        LBNZ    BG5
        LDN     RD
        LBZ     BG7
        SMI     MK
        LBDF    BG5
        LDN     RD
        LSKP
BG5:    LDI     MK
        PLO     R7
        LOAD    RD, LEFT + 1    ; LEFT - it
        GLO     R7
        STR     R2
        LDN     RD
        SM
        STR     RD
        DEC     RD
        LDN     RD
        SMBI    0
        STR     RD
        GLO     R7
        SEP     R4
        DW      OPENG
        SEP     R4
        DW      WHDR
        SEP     R4
        DW      MERGE
        SEP     R4
        DW      WPAD
        LOAD    RD, NRUN + 1
        SEP     R4
        DW      INC2
        LBR     BG4
BG7:    SEP     R4
        DW      WCLOSE
        SEP     R4              ; the runs merged: their file out, the new one is SRC
        DW      DELS
        LOAD    RD, SRC
        LDN     RD
        XRI     3
        STR     RD
        LBR     BG2
BG8:    SEP     R4              ; the last merge: to the output
        DW      OPENS
        LOAD    RD, NRUN + 1
        LDN     RD
        SEP     R4
        DW      OPENG
        SEP     R4
        DW      WBACK
        SEP     R4
        DW      SPINE
        SEP     R4              ; ... and rubbed out
        DW      STUPE
        SEP     R4
        DW      GOUTO
        LOAD    RD, K_RDIR      ; the lines on the screen: nothing turning there
        LDN     RD
        LBNZ    BG9
        SEP     R4
        DW      SPINE
        LOAD    RD, TURN
        LDI     0
        STR     RD
BG9:    LOAD    RD, EMODE
        LDI     0
        STR     RD
        LOAD    RD, LASTF
        LDI     0
        STR     RD
        SEP     R4
        DW      MERGE
        SEP     R4
        DW      SPINE
        LBR     DELS

; ---- the files. SRC: 1 or 2, _SORT1.TMP or _SORT2.TMP
; TNAME: RD -> SRC's 11 bytes; WDIR = the root
TNAME:  LOAD    RD, KS_WDIR
        LDI     0
        STR     RD
        INC     RD
        STR     RD
        LOAD    RD, SRC
        LDN     RD
        XRI     1
        LBNZ    TN2
        LOAD    RD, TN1N
        SEP     R5
TN2:    LOAD    RD, TN2N
        SEP     R5
; DELS: SRC's file deleted, if it is there
DELS:   SEP     R4
        DW      TNAME
        SEP     R4
        DW      KS_FINDN
        LBDF    DLS9
        LOAD    RD, KS_DATTR
        LDN     RD
        ANI     10H
        LBZ     KS_DELENT
DLS9:   SEP     R5
; NEWT: SRC's file (one left by a power cut goes first) opened for the runs
NEWT:   SEP     R4
        DW      DELS
        SEP     R4
        DW      TNAME
        SEP     R4
        DW      WOPEN
        LBDF    FATAL           ; (it has said why)
        LOAD    RD, WOP
        LDI     1
        STR     RD
        LOAD    RD, EMODE
        LDI     1
        STR     RD
        SEP     R5
; WCLOSE: the file closed; a failure ends SORT
WCLOSE: LOAD    RD, WOP
        LDI     0
        STR     RD
        SEP     R4
        DW      KS_RCLOSE
        LOAD    RD, KS_RERR
        LDN     RD
        LBNZ    FATAL           ; (RCLOSE has said why)
        SEP     R5
; WHDR: a run's first 4 bytes, TOT (OBUF is empty)
WHDR:   LOAD    RD, TOT
        LOAD    RF, KS_OBUF
        LDI     4
        PLO     RB
WH1:    LDA     RD
        STR     RF
        INC     RF
        DEC     RB
        GLO     RB
        LBNZ    WH1
        LBR     WPTR
; WLINE: the line at RB, its 0 too
WLINE:  LOAD    RD, KS_RPTR
        LDA     RD
        PHI     RF
        LDN     RD
        PLO     RF
WL1:    LDA     RB
        STR     RF
        INC     RF
        PLO     RA
        GHI     RF
        XRI     HIGH(KS_OBUF + 512)
        LBNZ    WL2
        SEP     R4
        DW      WSECT
        LBDF    FULL
        SEP     R4
        DW      SPIN
        LOAD    RF, KS_OBUF
WL2:    GLO     RA
        LBNZ    WL1
WPTR:   LOAD    RD, KS_RPTR
        GHI     RF
        STR     RD
        INC     RD
        GLO     RF
        STR     RD
        SEP     R5
; WPAD: the run ends its sector
WPAD:   LOAD    RD, KS_RPTR
        LDA     RD
        SMI     HIGH(KS_OBUF)
        STR     R2
        LDN     RD
        OR
        LBZ     WP9
        SEP     R4
        DW      WSECT
        LBDF    FULL
WP9:    SEP     R5

; ---- the merging
; OPENS: AT = the start of SRC's file: the next run is there
OPENS:  SEP     R4
        DW      TNAME
        SEP     R4
        DW      KS_FINDN
        LBDF    ERRRD
        LOAD    RD, KS_DCLUS
        LOAD    RC, AT
        LDA     RD
        STR     RC
        INC     RC
        LDN     RD
        STR     RC
        INC     RC
        LDI     0
        STR     RC
        SEP     R5
; OPENG: D = how many (GN): the next D runs open as streams, each at its first line; TOT = their bytes; AT past them
OPENG:  PLO     RA
        LOAD    RD, GN
        GLO     RA
        STR     RD
        LOAD    RD, TOT
        LDI     0
        STR     RD
        INC     RD
        STR     RD
        INC     RD
        STR     RD
        INC     RD
        STR     RD
        LDI     MB
        PHI     RA              ; RA.1 = the stream's first page, RA.0 = those to open
OG1:    LOAD    RD, AT          ; its first sector (FREM: more than 512, for now)
        LOAD    RF, KS_FCLUS
        LDA     RD
        STR     RF
        INC     RF
        LDA     RD
        STR     RF
        INC     RF
        LDN     RD
        STR     RF
        INC     RF
        LDI     0
        STR     RF
        INC     RF
        LDI     1
        STR     RF
        INC     RF
        LDI     0
        STR     RF
        INC     RF
        STR     RF
        GHI     RA
        PHI     RF
        LDI     0
        PLO     RF
        SEP     R4
        DW      FREADX
        LBDF    ERRRD
        LOAD    RD, TOT         ; TOT + its bytes
        SEP     R4
        DW      KS_LD32
        GHI     RA
        PHI     RD
        LDI     0
        PLO     RD
        SEP     R4
        DW      KS_ADDM32
        LOAD    RD, TOT
        SEP     R4
        DW      KS_ST32
        GHI     RA              ; R8:R7 = its bytes + 4
        PHI     RD
        LDI     0
        PLO     RD
        SEP     R4
        DW      KS_LD32
        LOAD    RC, 4
        SEP     R4
        DW      KS_ADD16
        GHI     RA              ; the stream: FCLUS FSEC (the next sector) ...
        ADI     3
        PHI     RD
        LDI     0
        PLO     RD
        LOAD    RF, KS_FCLUS
        LDA     RF
        STR     RD
        INC     RD
        LDA     RF
        STR     RD
        INC     RD
        LDN     RF
        STR     RD
        INC     RD
        GHI     R8              ; ... FREM: past this sector (RC = the bytes in this one)
        LBNZ    OG3
        GLO     R8
        LBNZ    OG3
        GHI     R7
        SMI     2
        LBDF    OG3
        GHI     R7              ; all in this one
        PHI     RC
        GLO     R7
        PLO     RC
        LDI     0
        STR     RD
        INC     RD
        STR     RD
        INC     RD
        STR     RD
        INC     RD
        STR     RD
        LBR     OG4
OG3:    LOAD    RC, 512
        INC     RD              ; R8:R7 - 512
        INC     RD
        INC     RD
        GLO     R7
        STR     RD
        DEC     RD
        GHI     R7
        SMI     2
        STR     RD
        DEC     RD
        GLO     R8
        SMBI    0
        STR     RD
        DEC     RD
        GHI     R8
        SMBI    0
        STR     RD
        INC     RD
        INC     RD
        INC     RD
OG4:    INC     RD              ; where: past the 4 bytes; left: RC - 4
        GHI     RA
        STR     RD
        INC     RD
        LDI     4
        STR     RD
        INC     RD
        DEC     RC
        DEC     RC
        DEC     RC
        DEC     RC
        GHI     RC
        STR     RD
        INC     RD
        GLO     RC
        STR     RD
        LOAD    RC, 511         ; AT + (R8:R7 + 511) / 512 sectors
        SEP     R4
        DW      KS_ADD16
        GLO     R8              ; RF = it (runs are under 32 MB)
        SHR
        GHI     R7
        SHRC
        PLO     RF
        GHI     R8
        SHR
        GLO     R8
        SHRC
        PHI     RF
        LOAD    RD, AT
        LDA     RD
        PHI     RC
        LDA     RD
        PLO     RC
        LDN     RD
        STR     R2
        GLO     RF
        ADD
        PLO     R9
        GHI     RF
        ADCI    0
        PHI     R9
OG5:    LOAD    RD, KS_SPC      ; R9 sectors on from cluster RC's first: a cluster at a time
        LDN     RD
        STR     R2
        GLO     R9
        SM
        PLO     RB
        GHI     R9
        SMBI    0
        LBNF    OG6
        PHI     R9
        GLO     RB
        PLO     R9
        GLO     R9              ; (FATNEXT may use R9)
        STXD
        GHI     R9
        STXD
        SEP     R4
        DW      KS_FATNEXT
        IRX
        LDXA
        PHI     R9
        LDX
        PLO     R9
        LBDF    ERRRD
        LBR     OG5
OG6:    LOAD    RD, AT
        GHI     RC
        STR     RD
        INC     RD
        GLO     RC
        STR     RD
        INC     RD
        GLO     R9
        STR     RD
        GLO     RA              ; (F_TYPE's and FREADX's way with RA: kept)
        STXD
        SEP     R4
        DW      NXL
        IRX
        LDX
        PLO     RA
        GHI     RA
        ADI     4
        PHI     RA
        DEC     RA
        GLO     RA
        LBNZ    OG1
        SEP     R5

; NXL: the stream at page RA.1: its next line into its line buffer, or none left. RA.1 kept.
NXL:    GHI     RA
        ADI     3
        PHI     RD
        LDI     SOFF
        PLO     RD
        LDA     RD
        PHI     RF
        LDA     RD
        PLO     RF
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        GHI     RA
        ADI     2
        PHI     RB
        LDI     0
        PLO     RB
NX1:    GLO     RC
        LBNZ    NX2
        GHI     RC
        LBNZ    NX2
        GLO     RB
        STXD
        SEP     R4
        DW      FILL
        IRX
        LDX
        PLO     RB
        GHI     RA
        ADI     2
        PHI     RB
        GLO     RC              ; (0: the run's end)
        LBNZ    NX2
        GHI     RC
        LBNZ    NX2
        LDI     0
        LBR     NX4
NX2:    LDA     RF
        STR     RB
        INC     RB
        DEC     RC
        LBNZ    NX1
        GHI     RA              ; the place kept
        ADI     3
        PHI     RD
        LDI     SOFF
        PLO     RD
        GHI     RF
        STR     RD
        INC     RD
        GLO     RF
        STR     RD
        INC     RD
        GHI     RC
        STR     RD
        INC     RD
        GLO     RC
        STR     RD
        LDI     1
NX4:    STXD
        GHI     RA
        ADI     3
        PHI     RD
        LDI     SOFF + 4
        PLO     RD
        IRX
        LDX
        STR     RD
        SEP     R5
; FILL: the stream's next sector: RF -> it, RC = its bytes (0: the run's end)
FILL:   GHI     RA
        ADI     3
        PHI     RD
        LDI     0
        PLO     RD
        LOAD    RF, KS_FCLUS
        SEP     R4
        DW      CP7
        GHI     RA
        PHI     RF
        LDI     0
        PLO     RF
        SEP     R4
        DW      FREADX
        LBDF    FL9
        GHI     RA
        ADI     3
        PHI     RF
        LDI     0
        PLO     RF
        LOAD    RD, KS_FCLUS
        SEP     R4
        DW      CP7
        SEP     R4
        DW      SPIN
        GHI     RA
        PHI     RF
        LDI     0
        PLO     RF
        SEP     R5
FL9:    LBNZ    ERRRD
        LOAD    RC, 0
        SEP     R5
CP7:    LDI     7
        PLO     RB
CP71:   LDA     RD
        STR     RF
        INC     RF
        DEC     RB
        GLO     RB
        LBNZ    CP71
        SEP     R5

; MERGE: the GN streams' lines in order, each to EMIT, until they are all done
MERGE:  LOAD    RD, GN
        LDN     RD
        PLO     R7              ; R7.0 = streams to look at, R8.0 = this one, R8.1 = the first in order (0: none)
        LDI     MB
        PLO     R8
        LDI     0
        PHI     R8
MG1:    GLO     R8              ; has it a line?
        ADI     3
        PHI     RD
        LDI     SOFF + 4
        PLO     RD
        LDN     RD
        LBZ     MG4
        GHI     R8
        LBZ     MG3
        LDI     0               ; RB = the best one's line, RC = this one's (-r: the other way)
        PLO     RB
        PLO     RC
        GHI     R8
        ADI     2
        PHI     RB
        GLO     R8
        ADI     2
        PHI     RC
        LOAD    RD, OPTR
        LDN     RD
        LBZ     MG2
        GHI     RB
        PLO     RE
        GHI     RC
        PHI     RB
        GLO     RE
        PHI     RC
MG2:    SEP     R4
        DW      CMP             ; D: 1 RB's line after RC's
        XRI     1
        LBNZ    MG4
MG3:    GLO     R8
        PHI     R8
MG4:    GLO     R8
        ADI     4
        PLO     R8
        DEC     R7
        GLO     R7
        LBNZ    MG1
        GHI     R8
        LBZ     MG9
        PHI     RA              ; (kept on the stack over EMIT)
        STXD
        ADI     2
        PHI     RB
        LDI     0
        PLO     RB
        SEP     R4
        DW      EMIT
        IRX
        LDX
        PHI     RA
        SEP     R4
        DW      NXL
        LBR     MERGE
MG9:    SEP     R5

; ---- it cannot go on: the files out, the message, back to the prompt ($? = 1)
FULL:   SEP     R4
        DW      CLEAN
        LOAD    RD, KS_RERR
        LDN     RD
        XRI     2
        LBNZ    FU2
        SEP     R4
        DW      K_PIN
        DB      'The card is too full to sort it: it needs room for a copy or two of the file.',0DH,0AH,0
        LBR     KS_MAINE
FU2:    SEP     R4
        DW      K_PIN
        DB      'The card did not answer.',0DH,0AH,0
        LBR     KS_MAINE
ERRRD:  SEP     R4
        DW      CLEAN
        SEP     R4
        DW      K_TTYON
        LBR     KS_LDFAIL       ; "The file could not be read."
FATAL:  SEP     R4
        DW      CLEAN
        LBR     KS_MAINE
; CLEAN: nothing turning; our file dropped (its clusters free); both files deleted
CLEAN:  SEP     R4
        DW      SPINE
        SEP     R4              ; ... and rubbed out
        DW      STUPE
        LOAD    RD, NRUN        ; (none made: nothing to do)
        LDA     RD
        STR     R2
        LDN     RD
        OR
        LBNZ    CN0
        LOAD    RD, WOP
        LDN     RD
        LBZ     CN9
CN0:    LOAD    RD, WOP
        LDN     RD
        LBZ     CN1
        LDI     0
        STR     RD
        LOAD    RD, K_RDIR
        LDI     0
        STR     RD
        LOAD    RD, KS_RNEW1
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        SEP     R4
        DW      KS_FREECH       ; (0: none; the FAT written)
CN1:    LOAD    RD, SRC
        LDI     1
        STR     RD
        SEP     R4
        DW      DELS
        LOAD    RD, SRC
        LDI     2
        STR     RD
        LBR     DELS
CN9:    SEP     R5
TN1N:   DB      '_SORT1  TMP'
TN2N:   DB      '_SORT2  TMP'
        INCL    "spintty.inc"
        INCL    "wkeep.inc"
        INCL    "hold.inc"
        INCL    "startup.inc"
PEND:
OPTR:   DS      1               ; OPTR, OPTN, OPTU, LEN: in this order
OPTN:   DS      1
OPTU:   DS      1
LEN:    DS      1
KLEN:   DS      1
TXP:    DS      2
PTRB:   DS      2
NL:     DS      2
GAP:    DS      2
II:     DS      2
JJ:     DS      2
JGAP:   DS      2
TMP:    DS      2
PA:     DS      2
LASTF:  DS      1               ; 1: LASTL is a line
EMODE:  DS      1               ; EMIT: 0 out, 1 into the run
TURN:   DS      1
WOP:    DS      1               ; 1: the writer is ours
SRC:    DS      1
GN:     DS      1
NRUN:   DS      2
LEFT:   DS      2
TOT:    DS      4
AT:     DS      3               ; the next run: its cluster, its sector there
NSA:    DS      1               ; NSA, NLA, NPA: in this order
NLA:    DS      1
NPA:    DS      2
HEAP:
MB      EQU     HIGH(HEAP + 0FFH)       ; the streams' first page
MK      EQU     (6CH - MB) / 4          ; how many
        END
