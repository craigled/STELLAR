; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; dbg.asm - DBG.PRG: DBG name [args] - the debugger, at the machine level (LTOS IDE phase 3).
;
; DBG.PRG loads at $3000: it checks the name, then puts its resident part at $7600-$7BFF (HIST, the kernel's
; up-arrow line - written only at the prompt - and the free $7700-$7BFF) and goes on there: the program is loaded
; with the kernel's own loader over DBG's first part and started with a breakpoint on its first instruction.
; DBG's variables: $7CC0-$7D3F; the stack keeps $7D40-$7DFF. The program's arguments stay in LINE, where the
; command put them.
; A breakpoint is one byte, SEP R1 ($D1): R1 = TRAP. The trap (P = 1) keeps D, DF and X (MARK) on the program's
; stack, all 16 registers in SAVE, then runs DBG's commands with P = 3 (the program's P is taken to be 3, as in
; every LTOS program). Going on: the registers, DF, D and (X,P) are put just under the program's R2, then
; RESUME takes them back and DIS gives the program its X and P = 3; R1 is then TRAP again.
; While stopped, every breakpoint is out of the program; they go back in when it goes on.
;   g          go on (to a breakpoint, or the end)
;   s          one instruction (into the program's own routines; a call to the kernel is one step)
;   Enter      s again (after s)
;   b [addr]   a breakpoint (8 at most); b alone lists them
;   d [addr]   take one out; d alone: all of them
;   r [n val]  the registers; r n val sets register n
;   m [addr]   128 bytes of memory (m alone: the next 128)
;   w addr bb  bytes into memory
;   q          stop the program: back to LTOS
;   n          (C level) the next C line, over calls; s is then one C line too, b n / d n take lines,
;   p [name]   (C level) variables: the function's, or one - p i, p f.i, p t, p t[3]
; The C level (a program made by CC -g that ends below $6300): see CINIT, at CBASE.
; Not from a script (SH keeps its own buffers at $7700), and not for a program that loads at $7700 or uses
; $7600-$7D3F; a breakpoint only in the program ($3000 up, where it was loaded).

        INCL    "ltos.inc"
        INCL    "kapi.inc"
        INCL    "out/ksyms.inc"

V       EQU     7CCCH           ; DBG's variables, after its code (SAVE-SX in one page); the stack: $7D40-$7DFF
SAVE    EQU     V               ;  R0-RF, high byte first (R3: the place it stopped at)
SD      EQU     V + 32          ;  D
SDF     EQU     V + 33          ;  DF
SX      EQU     V + 34          ;  X
BPS     EQU     V + 36          ;  the breakpoints: 8 x [high, low, the byte it hides]; high = 0: none
NBP     EQU     8
TMP     EQU     V + 60          ;  a step's 2, the same way (straight after BPS: UNSET takes all 10 out)
CONT    EQU     V + 66          ;  1: s off a breakpoint for g - then the breakpoints in, and on
LASTC   EQU     V + 67          ;  the last command (Enter after s: s again)
MADR    EQU     V + 68          ;  m's next address (2)
LDLO    EQU     V + 70          ;  the program: LDLO up to LDHI (2 + 2)
LDHI    EQU     V + 72
RDIRS   EQU     V + 74          ;  the program's K_RDIR (DBG's own output: the screen)
SUCC    EQU     V + 76          ;  where an instruction can go next (2 + 2; 0: nowhere in the program)
ARGS    EQU     V + 80          ;  RF for the program: its arguments (2)
STARTL  EQU     V + 82          ;  -b n: the C line to stop at first (2; 0: main)
LBUF    EQU     V + 84          ;  the command typed (32)
NAMEB   EQU     LBUF            ;  (at the start: the program's name + .PRG)
VEND    EQU     V + 116
RORG    EQU     7600H           ; the resident part: $7600 up to V
PARTS   EQU     0               ; 1: DBGP.PRG (build.py), for a program in parts made by CC -g: DBG starts it itself
CBASE   EQU     6330H           ; the C level's part: CBASE up to $6BFF, for a program that ends below it (DBGP: 5330H,
                                ;  up to $5BFF: the parts are loaded at $5C00)

        ORG     PRGORG - 6
        DW      PRGORG, (IMG - PRGORG) + (REND - RORG) + (CEND - CBASE), START
        ORG     PRGORG

START:  LOAD    RD, WORDS       ; (what was typed after DBG)
        GHI     RF
        STR     RD
        INC     RD
        GLO     RF
        STR     RD
        LOAD    RD, K_SHHOOK    ; from a script: no (SH's buffers are here)
        LDN     RD
        LBNZ    NOSCR
        LOAD    RD, STARTL
        LDI     0
        STR     RD
        INC     RD
        STR     RD
OPT:    SEP     R4              ; -i (from IDE: back to it at the end), -b n (a C line to stop at first)
        DW      K_SKIPSP
        LDN     RF
        XRI     '-'
        BNZ    OPT9
        INC     RF
        LDA     RF
        ANI     0DFH
        XRI     'I'
        BNZ    OPT2
        LOAD    RD, IDEFB
        LDI     1
        STR     RD
        BR     OPT
OPT2:   XRI     'I' XOR 'B'
        LBNZ    USAGE
        SEP     R4
        DW      K_SKIPSP
        LDI     0
        PHI     R8
        PLO     R8
OPT3:   LDN     RF              ; R8 = 10 R8 + the digit
        SMI     '0'
        BNF    OPT4
        SMI     10
        BDF    OPT4
        GLO     R8
        SHL
        PLO     RC
        GHI     R8
        SHLC
        PHI     RC
        GLO     RC
        SHL
        PLO     R8
        GHI     RC
        SHLC
        PHI     R8
        GLO     R8
        SHL
        PLO     R8
        GHI     R8
        SHLC
        PHI     R8
        GLO     RC
        STR     R2
        GLO     R8
        ADD
        PLO     R8
        GHI     RC
        STR     R2
        GHI     R8
        ADC
        PHI     R8
        LDA     RF
        SMI     '0'
        STR     R2
        GLO     R8
        ADD
        PLO     R8
        GHI     R8
        ADCI    0
        PHI     R8
        BR     OPT3
OPT4:   LOAD    RD, STARTL
        GHI     R8
        STR     RD
        INC     RD
        GLO     R8
        STR     RD
        BR     OPT
OPT9:   LDN     RF
        LBZ     USAGE
        LOAD    RD, NAMEB       ; the name (+ .PRG if it has no '.'), RF then -> the program's arguments
        LDI     0
        PLO     RC
        LDI     13
        PLO     RB              ; (12 characters at most)
CP1:    LDN     RF
        BZ     CP2
        XRI     ' '
        BZ     CP2
        DEC     RB
        GLO     RB
        LBZ     USAGE
        LDN     RF
        XRI     '.'
        BNZ    CP1A
        LDI     1
        PLO     RC
CP1A:   LDA     RF
        STR     RD
        INC     RD
        BR     CP1
CP2:    GLO     RC
        LBNZ   CP3
        LOAD    RC, SPRG
CP2A:   LDA     RC
        STR     RD
        INC     RD
        BNZ    CP2A
CP3:    LDI     0
        STR     RD
        SEP     R4
        DW      K_SKIPSP
        LOAD    RD, ARGS
        GHI     RF
        STR     RD
        INC     RD
        GLO     RF
        STR     RD
        LOAD    RF, NAMEB
        SEP     R4              ; no such file: said, and the prompt
        DW      KS_NAMEARG
        SEP     R4
        DW      KS_PROGHDR
        LBDF    NOTPRG
        LOAD    RD, KS_LDDST    ; $3000-$6BFF, not $7700 up
        LDN     RD
        SMI     70H
        LBDF    NOTPRG
        IF      PARTS = 0
        LOAD    RA, KS_DATBUF + 6   ; CC -g's 'CDBG', and _DBGE with its top bit set: in parts - DBGP's
        LDI     64
        PLO     R9
PT1:    LDA     RA
        XRI     'C'
        LBNZ    PT2
        LDN     RA
        XRI     'D'
        LBNZ    PT2
        INC     RA
        LDN     RA
        XRI     'B'
        LBNZ    PT2
        INC     RA
        LDN     RA
        XRI     'G'
        LBNZ    PT2
        INC     RA
        INC     RA
        INC     RA
        LDN     RA
        ANI     80H
        LBZ     PT9
        LOAD    RD, WORDS       ; "DBGP " and the same words
        LDA     RD
        PHI     RF
        LDN     RD
        PLO     RF
        LOAD    RD, 7700H
PT3:    LDA     RF
        STR     RD
        INC     RD
        LBNZ    PT3
        LOAD    RF, SDBGP
        LOAD    RD, KS_LINE
PT4:    LDA     RF
        STR     RD
        INC     RD
        LBNZ    PT4
        DEC     RD
        LOAD    RF, 7700H
PT5:    LDA     RF
        STR     RD
        INC     RD
        LBNZ    PT5
        LBR     K_EXEC
SDBGP:  DB      'DBGP ',0
PT2:    DEC     R9
        GLO     R9
        LBNZ    PT1
PT9:
        ENDI
        LOAD    RF, IMG         ; the resident part into place, and on there
        LOAD    RD, RORG
        LOAD    RC, REND - RORG
CP5:    LDA     RF
        STR     RD
        INC     RD
        DEC     RC
        GHI     RC
        LBNZ   CP5
        GLO     RC
        LBNZ   CP5
        LOAD    RD, BPS         ; no breakpoints, CONT and LASTC 0
        LDI     32
        PLO     RC
ST1:    LDI     0
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        BNZ    ST1
        LOAD    RF, KS_LDDST    ; LDLO = MADR = where it goes, LDHI = + its length (R7, from PROGHDR)
        LDA     RF
        PHI     RA
        LDN     RF
        PLO     RA
        LOAD    RD, LDLO
        GHI     RA
        STR     RD
        INC     RD
        GLO     RA
        STR     RD
        INC     RD
        GLO     R7
        STR     R2
        GLO     RA
        ADD
        PLO     RB
        GHI     R7
        STR     R2
        GHI     RA
        ADC
        STR     RD
        INC     RD
        GLO     RB
        STR     RD
        LOAD    RD, MADR
        GHI     RA
        STR     RD
        INC     RD
        GLO     RA
        STR     RD
        LOAD    RD, LDHI        ; it ends below CBASE: the C level's part there (CINIT looks for CC -g's 'CDBG')
        LDN     RD
        SMI     HIGH(CBASE)
        LBDF    CP7
        LOAD    RF, CIMG
        LOAD    RD, CBASE
        LOAD    RC, CEND - CBASE
CP6:    LDA     RF
        STR     RD
        INC     RD
        DEC     RC
        GHI     RC
        LBNZ   CP6
        GLO     RC
        LBNZ   CP6
        LOAD    RD, HK1 + 1     ; the hooks to it
        LDI     HIGH(CINIT)
        STR     RD
        INC     RD
        LDI     LOW(CINIT)
        STR     RD
        LOAD    RD, HK2 + 1
        LDI     HIGH(CSHOW)
        STR     RD
        INC     RD
        LDI     LOW(CSHOW)
        STR     RD
        LOAD    RD, HK3 + 1
        LDI     HIGH(CCMD)
        STR     RD
        INC     RD
        LDI     LOW(CCMD)
        STR     RD
CP7:    LOAD    RD, IDEFB       ; -i: K_MAIN to DEND while DBG runs (every way out goes back to IDE)
        LDN     RD
        BZ     CP8
        LOAD    RD, K_MAIN + 1
        LDI     HIGH(DEND)
        STR     RD
        INC     RD
        LDI     LOW(DEND)
        STR     RD
CP8:    LOAD    RF, KS_LDEXEC   ; its start: called by CALLX, a breakpoint (a step's) on it
        LDA     RF
        PHI     RA
        LDN     RF
        PLO     RA
        LOAD    RD, CALLX + 1
        GHI     RA
        STR     RD
        INC     RD
        GLO     RA
        STR     RD
        LOAD    RD, TMP
        GHI     RA
        STR     RD
        INC     RD
        GLO     RA
        STR     RD
        LOAD    RD, KS_CWD      ; it starts in the current folder (as RUN)
        LOAD    RF, KS_WDIR
        LDA     RD
        STR     RF
        INC     RF
        LDN     RD
        STR     RF
        LBR     LOADGO
NOSCR:  SEP     R4
        DW      K_PIN
        DB      'DBG: not from a script.',0DH,0AH,0
        LBR     FAIL
USAGE:  SEP     R4
        DW      K_PIN
        DB      'Usage: DBG [-b line] name [args]   (then ? for its commands)',0DH,0AH,0
        BR     FAIL
NOTPRG: SEP     R4
        DW      K_PIN
        DB      'DBG: not a program for $3000-$6BFF.',0DH,0AH,0
FAIL:   LOAD    RD, K_STAT
        LDI     1
        STR     RD
        LBR     K_MAIN
SPRG:   DB      '.PRG',0
IDEFB:  DB      0               ; -i
WORDS:  DW      0
IMG     EQU     $

; ==== the resident part ($7600-$7BFF)
        ORG     RORG
        DB      0               ; (HIST: the up arrow finds no line after DBG)
LOADGO: SEP     R4
        DW      KS_LOADF
        BDF    RDFAIL
HK1:    DB      0C0H            ; LBR (always 3 bytes: patched)
        DW      HK1R
HK1R:   LOAD    RD, TMP         ; the breakpoint on its start
        LDI     2
        PLO     RC
        SEP     R4
        DW      SETR
        LOAD    RD, ARGS
        LDA     RD
        PHI     RF
        LDN     RD
        PLO     RF
        LOAD    R1, TRAP
        SEX     R2
CALLX:  SEP     R4              ; (its start, put here by the first part)
        DW      0
        SEP     R4              ; it ended
        DW      K_PIN
        DB      'DBG: ended.',0DH,0AH,0
        LBR     K_MAIN
RDFAIL: SEP     R4
        DW      K_PIN
        DB      'Read failed.',0DH,0AH,0
        LBR     K_MAIN

; ---- RESUME (P = 1, R2 -> R0, R3-RF, DF, D, (X,P) just under the program's R2): the program goes on.
RESUME: SEX     R2
        LDXA
        PHI     R0
        LDXA
        PLO     R0
        LDXA
        PHI     R3
        LDXA
        PLO     R3
        LDXA
        PHI     R4
        LDXA
        PLO     R4
        LDXA
        PHI     R5
        LDXA
        PLO     R5
        LDXA
        PHI     R6
        LDXA
        PLO     R6
        LDXA
        PHI     R7
        LDXA
        PLO     R7
        LDXA
        PHI     R8
        LDXA
        PLO     R8
        LDXA
        PHI     R9
        LDXA
        PLO     R9
        LDXA
        PHI     RA
        LDXA
        PLO     RA
        LDXA
        PHI     RB
        LDXA
        PLO     RB
        LDXA
        PHI     RC
        LDXA
        PLO     RC
        LDXA
        PHI     RD
        LDXA
        PLO     RD
        LDXA
        PHI     RE
        LDXA
        PLO     RE
        LDXA
        PHI     RF
        LDXA
        PLO     RF
        LDXA                    ; DF
        SHR
        LDXA                    ; D
        DIS                     ; X, P = 3; R1 is left at TRAP
; ---- TRAP: a breakpoint's SEP R1 (P = 1). Everything kept, then STOPPED with P = 3.
TRAP:   DEC     R2              ; (M(R2) is the program's: CC keeps a value there between instructions)
        MARK                    ; (X,1) at M(R2 - 1), R2 - 1; X = 1
        SEX     R2
        STXD                    ; D
        LDI     0
        SHLC                    ; DF
        STXD
        GHI     RF
        STXD
        GLO     RF
        STXD
        LDI     HIGH(SAVE)
        PHI     RF
        LDI     LOW(SAVE)
        PLO     RF
        GHI     R0
        STR     RF
        INC     RF
        GLO     R0
        STR     RF
        INC     RF
        INC     RF              ; R1, R2: below
        INC     RF
        INC     RF
        INC     RF
        GHI     R3
        STR     RF
        INC     RF
        GLO     R3
        STR     RF
        INC     RF
        GHI     R4
        STR     RF
        INC     RF
        GLO     R4
        STR     RF
        INC     RF
        GHI     R5
        STR     RF
        INC     RF
        GLO     R5
        STR     RF
        INC     RF
        GHI     R6
        STR     RF
        INC     RF
        GLO     R6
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
        GHI     RC
        STR     RF
        INC     RF
        GLO     RC
        STR     RF
        INC     RF
        GHI     RD
        STR     RF
        INC     RF
        GLO     RD
        STR     RF
        INC     RF
        GHI     RE
        STR     RF
        INC     RF
        GLO     RE
        STR     RF
        INC     RF              ; RF -> RF's place
        IRX
        LDXA                    ; RF's low byte
        PLO     RE
        LDXA                    ; its high
        STR     RF
        INC     RF
        GLO     RE
        STR     RF
        INC     RF              ; -> SD
        LDXA                    ; DF
        PLO     RE
        LDXA                    ; D
        STR     RF
        INC     RF
        GLO     RE
        STR     RF
        INC     RF              ; -> SX
        LDN     R2              ; (X,1)
        SHR
        SHR
        SHR
        SHR
        STR     RF
        LDI     LOW(SAVE + 4)   ; R2 as it was (R2 + 1; DBG's own stack goes on from R2)
        PLO     RF
        INC     R2
        GHI     R2
        STR     RF
        INC     RF
        GLO     R2
        STR     RF
        DEC     R2
        LOAD    R4, KS_KCALL    ; LTOS's SCRT, and on with P = 3
        LOAD    R5, KS_KRET
        LOAD    R3, STOPPED
        SEP     R3

; ---- STOPPED: the program is stopped (R3 - 1: the breakpoint)
STOPPED: LOAD   RD, K_RDIR      ; DBG's output to the screen
        LDN     RD
        PLO     RC
        LDI     0
        STR     RD
        LOAD    RD, RDIRS
        GLO     RC
        STR     RD
        LOAD    RD, SAVE + 7    ; R3 - 1: where it stopped
        LDN     RD
        SMI     1
        STR     RD
        DEC     RD
        LDN     RD
        SMBI    0
        STR     RD
        SEP     R4              ; every breakpoint out
        DW      UNSET
        LOAD    RD, CONT        ; g's step off a breakpoint done: the breakpoints in, and on
        LDN     RD
        BZ     SHOW
        LDI     0
        STR     RD
        SEP     R4
        DW      ATBP
        BNF    SHOW            ; (unless it is at another breakpoint)
        LBR     GOON
SHOW:
HK2:    DB      0C0H            ; LBR (always 3 bytes: patched)
        DW      SHOWR
SHOWR:  SEP     R4
        DW      REGS
; ---- the commands
CMD:    SEP     R4
        DW      K_PIN
        DB      'dbg> ',0
        LOAD    RF, LBUF
        LOAD    RC, 30
        SEP     R4
        DW      F_INPUTL
        BDF    QUIT            ; Ctrl-C
        SEP     R4
        DW      K_PCRLF
        LOAD    RF, LBUF
        SEP     R4
        DW      K_SKIPSP
        LDA     RF
        ANI     0DFH            ; a-z: A-Z
        PLO     RB
HK3:    DB      0C0H            ; LBR (always 3 bytes: patched)
        DW      CMDH
CMDH:   GLO     RB
        BNZ    CMD1
        LOAD    RD, LASTC       ; Enter: s again, after s
        LDN     RD
        XRI     'S'
        LBZ     STEP
        BR     CMD
CMD1:   LOAD    RD, LASTC
        GLO     RB
        STR     RD
        XRI     'G'
        LBZ     GO
        GLO     RB
        XRI     'S'
        LBZ     STEP
        GLO     RB
        XRI     'B'
        LBZ     BRK
        GLO     RB
        XRI     'D'
        LBZ     DEL
        GLO     RB
        XRI     'R'
        LBZ     REG
        GLO     RB
        XRI     'M'
        LBZ     MEM
        GLO     RB
        XRI     'W'
        LBZ     WR
        GLO     RB
        XRI     'Q'
        BZ     QUIT
        SEP     R4
        DW      K_PIN
        DB      'g s b d r m w q (HELP DBG)',0DH,0AH,0
        BR     CMD

QUIT:   LOAD    RD, RDIRS       ; the program's output as it was (MAIN closes a > file)
        LDN     RD
        PLO     RC
        LOAD    RD, K_RDIR
        GLO     RC
        STR     RD
        LBR     K_MAIN

; ---- g: on to a breakpoint (from one: a step off it first)
GO:     SEP     R4
        DW      ATBP
        BDF    GOON
        SEP     R4
        DW      SUCCS
        BDF    NOSTEP
        LOAD    RD, CONT
        LDI     1
        STR     RD
        BR     STEP1
GOON:   LOAD    RD, BPS
        LDI     NBP
        PLO     RC
        SEP     R4
        DW      SETR
        BR     RESUMX
; ---- s: one instruction
STEP:   SEP     R4
        DW      SUCCS
        BDF    NOSTEP
STEP1:  SEP     R4
        DW      SETTMP
; ---- RESUMX: R0, R3-RF, DF, D, (X,3) under the program's R2, R2 there, SEP R1 (RESUME)
RESUMX: LOAD    RD, RDIRS
        LDN     RD
        PLO     RC
        LOAD    RD, K_RDIR
        GLO     RC
        STR     RD
        LOAD    RD, SAVE + 4    ; RA = R2 - 31
        LDA     RD
        PHI     RA
        LDN     RD
        SMI     31
        PLO     RA
        GHI     RA
        SMBI    0
        PHI     RA
        GHI     RA              ; R2 = RA (DBG's stack is not needed any more)
        PHI     R2
        GLO     RA
        PLO     R2
        LOAD    RF, SAVE
        LDA     RF
        STR     RA
        INC     RA
        LDA     RF
        STR     RA
        INC     RA
        LDI     LOW(SAVE + 6)
        PLO     RF
        LDI     26
        PLO     RC
RX1:    LDA     RF
        STR     RA
        INC     RA
        DEC     RC
        GLO     RC
        BNZ    RX1
        LDI     LOW(SDF)
        PLO     RF
        LDN     RF
        STR     RA
        INC     RA
        DEC     RF
        LDN     RF              ; SD
        STR     RA
        INC     RA
        LDI     LOW(SX)
        PLO     RF
        LDN     RF
        SHL
        SHL
        SHL
        SHL
        ORI     3
        STR     RA
        LOAD    R1, RESUME
        SEP     R1
NOSTEP: SEP     R4
        DW      K_PIN
        DB      'Cannot step.',0DH,0AH,0
        LBR     CMD

; ---- b [addr]
BRK:    SEP     R4
        DW      K_HEXARG
        BDF    BLIST
BRK1:   SEP     R4              ; in the program?
        DW      INPROG
        BDF    BOUT
        SEP     R4              ; already one: nothing to do
        DW      FINDBP
        LBNF    CMD
        GHI     RD              ; else the first free one ([0, 0])
        PHI     R8
        GLO     RD
        PLO     R8
        LDI     0
        PHI     RD
        PLO     RD
        SEP     R4
        DW      FINDBP
        BDF    BFULL
        GHI     R8
        STR     RF
        INC     RF
        GLO     R8
        STR     RF
        LBR     CMD
BFULL:  SEP     R4
        DW      K_PIN
        DB      'Full.',0DH,0AH,0
        LBR     CMD
BOUT:   SEP     R4
        DW      K_PIN
        DB      'Not in it.',0DH,0AH,0
        LBR     CMD
BLIST:  LOAD    R8, BPS
        LDI     NBP
        PLO     R9
BL1:    LDA     R8
        PHI     RD
        LDA     R8
        PLO     RD
        INC     R8
        GHI     RD
        LBZ     BL2
        SEP     R4
        DW      K_PHEX4
        LDI     ' '
        SEP     R4
        DW      K_OUT
BL2:    DEC     R9
        GLO     R9
        LBNZ    BL1
        SEP     R4
        DW      K_PCRLF
        LBR     CMD
; ---- d [addr]
DEL:    SEP     R4
        DW      K_HEXARG
        BNF    D1
        LOAD    RD, BPS         ; all of them
        LDI     NBP * 3
        PLO     RC
D0:     LDI     0
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        BNZ    D0
        LBR     CMD
D1:     SEP     R4
        DW      FINDBP
        BDF    DNONE
        LDI     0
        STR     RF
        INC     RF
        STR     RF
        LBR     CMD
DNONE:  SEP     R4
        DW      K_PIN
        DB      'None there.',0DH,0AH,0
        LBR     CMD
; ---- r [n val]
REG:    SEP     R4
        DW      K_HEXARG
        BDF    REG1
        GLO     RD              ; n -> its place in SAVE
        ANI     0FH
        SHL
        ADI     LOW(SAVE)
        PLO     R8
        LDI     HIGH(SAVE)
        PHI     R8
        SEP     R4
        DW      K_HEXARG
        BDF    REG1
        GHI     RD
        STR     R8
        INC     R8
        GLO     RD
        STR     R8
REG1:   SEP     R4
        DW      REGS
        LBR     CMD
; ---- m [addr]
MEM:    SEP     R4
        DW      K_HEXARG
        BNF    M0
        LOAD    RF, MADR
        LDA     RF
        PHI     RD
        LDN     RF
        PLO     RD
M0:     GHI     RD
        PHI     R8
        GLO     RD
        PLO     R8              ; R8 = the address
        LDI     8
        PLO     R9              ; 8 lines
M1:     GHI     R8
        PHI     RD
        GLO     R8
        PLO     RD
        SEP     R4
        DW      K_PHEX4
        LDI     ':'
        SEP     R4
        DW      K_OUT
        LDI     16
        PLO     R7
M2:     LDI     ' '
        SEP     R4
        DW      K_OUT
        LDA     R8
        SEP     R4
        DW      K_PHEX2
        DEC     R7
        GLO     R7
        BNZ    M2
        LDI     ' '
        SEP     R4
        DW      K_OUT
        GLO     R8              ; the same 16 as characters
        SMI     16
        PLO     R8
        GHI     R8
        SMBI    0
        PHI     R8
        LDI     16
        PLO     R7
M3:     LDA     R8
        PLO     RB
        SMI     20H
        BNF    M4
        SMI     5FH
        BDF    M4
        GLO     RB
        BR     M5
M4:     LDI     '.'
M5:     SEP     R4
        DW      K_OUT
        DEC     R7
        GLO     R7
        BNZ    M3
        SEP     R4
        DW      K_PCRLF
        DEC     R9
        GLO     R9
        BNZ    M1
        LOAD    RF, MADR
        GHI     R8
        STR     RF
        INC     RF
        GLO     R8
        STR     RF
        LBR     CMD
; ---- w addr bb bb ...
WR:     SEP     R4
        DW      K_HEXARG
        LBDF    CMD
        GHI     RD
        PHI     R8
        GLO     RD
        PLO     R8
W1:     SEP     R4
        DW      K_HEXARG
        LBDF    CMD
        GLO     RD
        STR     R8
        INC     R8
        BR     W1

; ---- REGS: where it is, its instruction's bytes, D DF X Q, then R0-RF
REGS:   SEP     R4
        DW      K_PIN
        DB      'At ',0
        LOAD    RF, SAVE + 6
        LDA     RF
        PHI     RD
        PHI     R8
        LDN     RF
        PLO     RD
        PLO     R8
        SEP     R4
        DW      K_PHEX4
        LDI     ':'
        SEP     R4
        DW      K_OUT
        SEP     R4              ; RC.0 = its length
        DW      SUCCS
        GLO     RC
        PLO     R9
RG1:    LDI     ' '
        SEP     R4
        DW      K_OUT
        LDA     R8
        SEP     R4
        DW      K_PHEX2
        DEC     R9
        GLO     R9
        BNZ    RG1
        SEP     R4
        DW      K_PIN
        DB      '   D=',0
        LOAD    R8, SD
        LDA     R8
        SEP     R4
        DW      K_PHEX2
        SEP     R4
        DW      K_PIN
        DB      ' DF=',0
        LDA     R8
        SEP     R4
        DW      HEXD
        SEP     R4
        DW      K_PIN
        DB      ' X=',0
        LDN     R8
        SEP     R4
        DW      HEXD
        SEP     R4
        DW      K_PIN
        DB      ' Q=',0
        LDI     0
        BNQ     RG2
        LDI     1
RG2:    SEP     R4
        DW      HEXD
        LOAD    R8, SAVE        ; R0-RF, 8 a line
        LDI     0
        PLO     R9
RG3:    GLO     R9
        ANI     7
        BNZ    RG4
        SEP     R4
        DW      K_PCRLF
        BR     RG5
RG4:    LDI     ' '
        SEP     R4
        DW      K_OUT
RG5:    LDI     'R'
        SEP     R4
        DW      K_OUT
        GLO     R9
        SEP     R4
        DW      HEXD
        LDI     '='
        SEP     R4
        DW      K_OUT
        LDA     R8
        PHI     RD
        LDA     R8
        PLO     RD
        SEP     R4
        DW      K_PHEX4
        INC     R9
        GLO     R9
        XRI     16
        BNZ    RG3
        SEP     R4
        DW      K_PCRLF
        SEP     R5
; HEXD: D's low 4 bits as a hex digit
HEXD:   ANI     0FH
        SMI     10
        BNF    HD1
        ADI     'A' - '0' - 10
HD1:    ADI     '0' + 10
        SEP     R4
        DW      K_OUT
        SEP     R5

; ---- SUCCS: the instruction at the stop (SAVE's R3): RC.0 = its length; SUCC = where it can go next, each
;   0 if not in the program (the program ends or leaves). DF = 1: it cannot be stepped.
SUCCS:  LOAD    RD, SAVE + 6
        LDA     RD
        PHI     RA
        LDN     RD
        PLO     RA              ; RA = the address
        LDN     RA
        PLO     RB              ; RB.0 = the opcode
        LOAD    RD, SUCC + 2    ; no second one
        LDI     0
        STR     RD
        INC     RD
        STR     RD
        LDI     1
        PLO     RC
        GLO     RB
        LBZ     SNO             ; IDL
        SMI     30H
        BNF    SNEXT           ; 01-2F
        SMI     10H
        LBNF    SSHORT          ; 30-3F
        GLO     RB
        SMI     70H
        BNF    SNEXT           ; 40-6F
        SMI     2
        LBNF    SNO             ; 70 RET, 71 DIS
        GLO     RB
        XRI     7EH
        BZ     SNEXT           ; 7E SHLC
        GLO     RB
        SMI     7CH
        BNF    SNEXT           ; 72-7B
        SMI     4
        BNF    STWO            ; 7C 7D 7F: an immediate byte
        GLO     RB
        SMI     0C0H
        BNF    SNEXT           ; 80-BF
        SMI     10H
        LBNF    SLONG           ; C0-CF
        SMI     10H
        LBNF    SSEP            ; D0-DF
        GLO     RB
        SMI     0F8H
        BNF    SNEXT           ; E0-F7
        GLO     RB
        XRI     0FEH
        BZ     SNEXT           ; FE SHL
STWO:   LDI     2
        PLO     RC
SNEXT:  SEP     R4              ; SUCC = RA + RC.0
        DW      ADDL
        LOAD    RF, SUCC
        GHI     RD
        STR     RF
        INC     RF
        GLO     RD
        STR     RF
; SOK: each one not in the program -> 0
SOK:    LOAD    RF, SUCC
        LDI     2
        PLO     R9
SO1:    LDA     RF
        PHI     RD
        LDN     RF
        PLO     RD
        DEC     RF
        SEP     R4
        DW      INPROG
        BNF    SO2
        LDI     0
        STR     RF
        INC     RF
        STR     RF
        DEC     RF
SO2:    INC     RF
        INC     RF
        DEC     R9
        GLO     R9
        BNZ    SO1
        ADI     0               ; DF = 0
        SEP     R5
SNO:    LDI     1
        SHR
        SEP     R5
SSHORT: LDI     2               ; 2 bytes: RA + 2, and (RA + 1)'s page + the byte (BR: only that; SKP: only RA + 2)
        PLO     RC
        GLO     RB
        XRI     38H
        LBZ     SNEXT
        INC     RA
        LDN     RA
        PLO     RD
        GHI     RA
        PHI     RD
        DEC     RA
        GLO     RB
        XRI     30H
        BZ     SONE            ; BR
        SEP     R4
        DW      SET2
        LBR     SNEXT
SONE:   LOAD    RF, SUCC        ; RD is the only one
        GHI     RD
        STR     RF
        INC     RF
        GLO     RD
        STR     RF
        BR     SOK
SLONG:  GLO     RB              ; C0-CF
        ANI     0FH
        PLO     R9
        LDI     3
        PLO     RC
        GLO     R9
        XRI     8               ; LSKP: RA + 3
        LBZ     SNEXT
        GLO     R9
        XRI     4               ; NOP
        BNZ    SL1
        LDI     1
        PLO     RC
        LBR     SNEXT
SL1:    GLO     R9              ; 1-3, 9-B: a long branch (C0: always)
        ANI     4
        BNZ    SSKIP
        INC     RA
        LDA     RA
        PHI     RD
        LDN     RA
        PLO     RD
        DEC     RA
        DEC     RA
        GLO     R9
        BZ     SONE            ; LBR
        SEP     R4
        DW      SET2
        LBR     SNEXT
SSKIP:  LDI     3               ; a long skip: RA + 1 or RA + 3
        PLO     RC
        SEP     R4
        DW      ADDL
        SEP     R4
        DW      SET2
        LDI     1
        PLO     RC
        LBR     SNEXT
SSEP:   GLO     RB              ; D0-DF
        ANI     0FH
        XRI     3
        LBZ     SNEXT           ; SEP R3: nothing
        XRI     3 XOR 4
        BZ     SCALL
        XRI     4 XOR 5
        BNZ    SNO
        LOAD    RF, SAVE + 12   ; SEP R5: back to R6
        LDA     RF
        PHI     RD
        LDN     RF
        PLO     RD
        BR     SONE
SCALL:  LDI     3               ; SEP R4: a call, its address after it
        PLO     RC
        INC     RA
        LDA     RA
        PHI     RD
        LDN     RA
        PLO     RD
        DEC     RA
        DEC     RA
        SEP     R4              ; one of the program's own: into it
        DW      INPROG
        BNF    SONE
        GHI     RD              ; K_PIN / the kernel's PIN: its text after it
        XRI     HIGH(K_PIN)
        BNZ    SC1
        GLO     RD
        XRI     LOW(K_PIN)
        BZ     SCPIN
SC1:    GHI     RD
        XRI     HIGH(KS_PIN)
        LBNZ    SNEXT
        GLO     RD
        XRI     LOW(KS_PIN)
        LBNZ    SNEXT
SCPIN:  SEP     R4
        DW      ADDL            ; RD = RA + 3: the text
SCP1:   LDA     RD
        BNZ    SCP1
        BR     SONE
; SET2: RD -> SUCC's second; ADDL: RD = RA + RC.0
SET2:   LOAD    RF, SUCC + 2
        GHI     RD
        STR     RF
        INC     RF
        GLO     RD
        STR     RF
        SEP     R5
ADDL:   GLO     RC
        STR     R2
        GLO     RA
        ADD
        PLO     RD
        GHI     RA
        ADCI    0
        PHI     RD
        SEP     R5

; ---- INPROG: DF = 0 if RD is in the program (LDLO <= RD < LDHI, and RD not 0)
INPROG: GHI     RD
        LBZ     IPNO
        GHI     RF              ; (RF kept)
        STXD
        GLO     RF
        STXD
        LDI     HIGH(LDLO + 1)
        PHI     RF
        LDI     LOW(LDLO + 1)
        PLO     RF
        SEX     RF
        GLO     RD              ; RD - LDLO
        SM
        DEC     RF
        GHI     RD
        SMB
        BNF    IP8
        LDI     LOW(LDHI + 1)   ; RD - LDHI: must borrow
        PLO     RF
        GLO     RD
        SM
        DEC     RF
        GHI     RD
        SMB
        BNF    IP7
IP8:    SEX     R2
        IRX
        LDXA
        PLO     RF
        LDX
        PHI     RF
IPNO:   LDI     1
        SHR
        SEP     R5
IP7:    SEX     R2
        IRX
        LDXA
        PLO     RF
        LDX
        PHI     RF
        ADI     0
        SEP     R5

; ---- ATBP: DF = 0 if the stop (SAVE's R3) is one of the breakpoints
ATBP:   LOAD    RF, SAVE + 6
        LDA     RF
        PHI     RD
        LDN     RF
        PLO     RD
; FINDBP: RD's breakpoint: DF = 0, RF -> it; DF = 1: none
FINDBP: LOAD    RF, BPS
        LDI     NBP
        PLO     RC
FB1:    LDA     RF
        STR     R2
        GHI     RD
        XOR
        BNZ    FB2
        LDN     RF
        STR     R2
        GLO     RD
        XOR
        BNZ    FB2
        DEC     RF
        ADI     0               ; (D = 0) DF = 0
        SEP     R5
FB2:    INC     RF
        INC     RF
        DEC     RC
        GLO     RC
        BNZ    FB1
        LDI     1
        SHR
        SEP     R5

; ---- SETTMP: a step's two (SUCC) into TMP, and into the program
SETTMP: LOAD    RF, SUCC
        LOAD    RD, TMP
        LDA     RF
        STR     RD
        INC     RD
        LDA     RF
        STR     RD
        INC     RD
        INC     RD
        LDA     RF
        STR     RD
        INC     RD
        LDN     RF
        STR     RD
        LOAD    RD, TMP
        LDI     2
        PLO     RC
; SETR: RC.0 entries at RD: each in use: its byte kept, SEP R1 there
SETR:   LDA     RD
        PHI     RF
        LDA     RD
        PLO     RF
        GHI     RF
        BZ     SR1
        LDN     RF
        STR     RD
        LDI     0D1H
        STR     RF
SR1:    INC     RD
        DEC     RC
        GLO     RC
        BNZ    SETR
        SEP     R5
; ---- UNSET: all 10 out, the last first (TMP's then BPS's: a byte under two comes back right); TMP's freed
UNSET:  LOAD    RD, TMP + 5
        LDI     10
        PLO     RC
US1:    LDN     RD              ; the byte
        PLO     RB
        DEC     RD
        LDN     RD
        PLO     RF
        DEC     RD
        LDN     RD
        PHI     RF
        BZ     US2
        GLO     RB
        STR     RF
        GLO     RC              ; TMP's (the first 2 done here): freed
        SMI     9
        BNF    US2
        LDI     0
        STR     RD
US2:    DEC     RD
        DEC     RC
        GLO     RC
        BNZ    US1
        SEP     R5

; ---- DEND (DBG -i: K_MAIN goes here while DBG runs): K_MAIN as it was, then IDE -r -k
DEND:   LOAD    RD, K_MAIN + 1
        LDI     HIGH(KS_MAIN)
        STR     RD
        INC     RD
        LDI     LOW(KS_MAIN)
        STR     RD
        LOAD    RF, SIDE
        LOAD    RD, KS_LINE
DE1:    LDA     RF
        STR     RD
        INC     RD
        BNZ     DE1
        LBR     K_EXEC
SIDE:   DB      'IDE -r -k',0
REND    EQU     $
CIMG    EQU     IMG + (REND - RORG)     ; (the C level's part in the file, after the resident part)

; ==== the C level (CBASE up): a program made by CC -g (or tsn.py -g) has 'CDBG' just after CC.LIB's HEAD, then
;      DW _DBGV, _DBGE (_BEND, + 8000H if the program is in parts: their functions have no lines or names here, and
;      are not in _DBGV - a call to one is one step). In its code, DB 0C8H / DW n (an LSKP: it skips its own 2 bytes) starts the code of line n.
;      _DBGV: the program's names: DB 'name',0,kind / DW label, n - kind 1 a u16 or int (n 1), 2 a u16 array,
;      3 a u8 array (n: how many), 4 a function (n: D_name, where its code ends; there, its own names, the same
;      way, to a 0). Every function is code only, from F_name to D_name: OPLEN steps through it.
        ORG     CBASE
; ---- CINIT (HK1, after the load): 'CDBG' in the first 64 bytes, the program and its variables below CBASE:
;   the first stop at main(); otherwise the hooks back (the machine level)
CINIT:  LOAD    RF, LDLO
        LDA     RF
        PHI     R8
        LDN     RF
        PLO     R8
        LDI     64
        PLO     R9
CI1:    GHI     R8
        PHI     RA
        GLO     R8
        PLO     RA
        LOAD    RF, SIG
        LDI     4
        PLO     RC
CI2:    LDA     RF
        STR     R2
        LDA     RA
        XOR
        BNZ     CI3
        DEC     RC
        GLO     RC
        BNZ     CI2
        LOAD    RD, CDBGV       ; found: _DBGV and _BEND
        LDI     4
        PLO     RC
CI2A:   LDA     RA
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        BNZ     CI2A
        LOAD    RD, CBEND       ; _BEND <= CBASE?
        LDA     RD
        ANI     7FH             ; (top bit: the program is in parts)
        SMI     HIGH(CBASE)
        BNF     CI4
        BNZ     CI5
        LDN     RD
        BZ      CI4
CI5:    SEP     R4
        DW      K_PIN
        DB      'DBG: its variables reach the C level',27H,'s place: machine level only.',0DH,0AH,0
        BR      UNHOOK
CI3:    INC     R8
        DEC     R9
        GLO     R9
        BNZ     CI1
UNHOOK: LOAD    RD, HK1 + 1     ; not CC -g: the hooks back
        LDI     HIGH(HK1R)
        STR     RD
        INC     RD
        LDI     LOW(HK1R)
        STR     RD
        LOAD    RD, HK2 + 1
        LDI     HIGH(SHOWR)
        STR     RD
        INC     RD
        LDI     LOW(SHOWR)
        STR     RD
        LOAD    RD, HK3 + 1
        LDI     HIGH(CMDH)
        STR     RD
        INC     RD
        LDI     LOW(CMDH)
        STR     RD
        LBR     HK1R
CI4:    LOAD    RF, SMAIN       ; the first stop: main()'s first line
        LOAD    RD, NAMB
CI4A:   LDA     RF
        STR     RD
        INC     RD
        BNZ     CI4A
        LOAD    RF, CDBGV
        LDA     RF
        PHI     RA
        LDN     RF
        PLO     RA
        SEP     R4
        DW      FINDN
        LBDF     UNHOOK
        SEP     R4
        DW      GETREC
        LOAD    RF, RLAB
        LOAD    RD, TMP
        LDA     RF
        STR     RD
        INC     RD
        LDN     RF
        STR     RD
        LOAD    RF, STARTL      ; -b n: a breakpoint at line n, and on to it (not a stop at main)
        LDA     RF
        PHI     RD
        LDN     RF
        PLO     RD
        GHI     RD
        BNZ     CI6
        GLO     RD
        LBZ     HK1R
CI6:    LOAD    RF, WANTL
        GHI     RD
        STR     RF
        INC     RF
        GLO     RD
        STR     RF
        SEP     R4
        DW      LGW
        LBDF    HK1R
        LOAD    RF, BADDR
        LOAD    RD, BPS
        LDA     RF
        STR     RD
        INC     RD
        LDN     RF
        STR     RD
        LOAD    RD, TMP
        LDI     0
        STR     RD
        LOAD    RD, BPS
        LDI     NBP
        PLO     RC
        SEP     R4
        DW      SETR
        LBR     HK1R
SIG:    DB      'CDBG'
SMAIN:  DB      'main',0

; ---- CSHOW (HK2, at a stop): a C step goes on to the next line's start; the line shown (and the registers too
;   unless it is at a line's start)
CSHOW:  LOAD    RD, CSTEP
        LDN     RD
        BZ      CSH2
        LOAD    RF, SAVE + 6
        LDA     RF
        PHI     RA
        LDN     RF
        PLO     RA
        LDN     RA              ; a line's start?
        XRI     0C8H
        BNZ    CSTEPGO
        INC     RA              ; with no code (a line's start next): on
        INC     RA
        INC     RA
        LDN     RA
        XRI     0C8H
        BZ     CSTEPGO
        DEC     RA              ; the line the step began on: on (one step a line)
        LOAD    RF, STLINE + 1
        LDN     RA
        STR     R2
        LDN     RF
        XOR
        BNZ     CSH1
        DEC     RA
        DEC     RF
        LDN     RA
        STR     R2
        LDN     RF
        XOR
        BZ     CSTEPGO
CSH1:   LDI     0
        STR     RD
CSH2:   LOAD    RF, SAVE + 6
        LDA     RF
        PHI     RD
        LDN     RF
        PLO     RD
        SEP     R4
        DW      WHERE
        LBDF    SHOWR
        PLO     R9
        SEP     R4
        DW      K_PCRLF
        GLO     R9
        LBZ     SHOWR
        LBR     CMD

; ---- CSTEPGO: one more instruction of a C step (CSTEP: 'S' into the program's C functions, 'N' over them)
CSTEPGO: SEP    R4
        DW      SUCCS
        LBDF     CSNO
        LOAD    RF, SAVE + 6
        LDA     RF
        PHI     RA
        LDN     RF
        PLO     RA
        LDN     RA
        XRI     0D4H            ; SEP R4: a call
        LBNZ    STEP1
        INC     RA
        LDA     RA
        PHI     RD
        LDN     RA
        PLO     RD
        DEC     RA
        DEC     RA
        SEP     R4              ; to the kernel: SUCCS has it
        DW      INPROG
        LBDF    STEP1
        LOAD    RF, CSTEP
        LDN     RF
        XRI     'N'
        BZ      CSOV
        LDN     RD              ; s: into it if it is a C function
        XRI     0C8H
        LBZ     STEP1
CSOV:   LDI     3               ; over it: to the next instruction only
        PLO     RC
        SEP     R4
        DW      ADDL
        LOAD    RF, SUCC
        GHI     RD
        STR     RF
        INC     RF
        GLO     RD
        STR     RF
        INC     RF
        LDI     0
        STR     RF
        INC     RF
        STR     RF
        LBR     STEP1
CSNO:   LOAD    RD, CSTEP
        LDI     0
        STR     RD
        LBR     NOSTEP

; ---- CCMD (HK3: RB.0 the command, A-Z; RF after it): s n b d p (and Enter after s or n) at the C level
CCMD:   GLO     RB
        BNZ     CC1
        LOAD    RD, LASTC       ; Enter: s or n again
        LDN     RD
        PLO     RB
        XRI     'S'
        BZ      CCS
        GLO     RB
        XRI     'N'
        BZ      CCS
        LBR     CMD
CC1:    LOAD    RD, LASTC
        GLO     RB
        STR     RD
        XRI     'S'
        BZ      CCS
        GLO     RB
        XRI     'N'
        BZ      CCS
        GLO     RB
        XRI     'B'
        BZ     CB
        GLO     RB
        XRI     'D'
        LBZ     CD
        GLO     RB
        XRI     'P'
        LBZ     CP
        GLO     RB
        XRI     'G'
        BZ      CC2
        GLO     RB
        XRI     'R'
        BZ      CC2
        GLO     RB
        XRI     'M'
        BZ      CC2
        GLO     RB
        XRI     'W'
        BZ      CC2
        GLO     RB
        XRI     'Q'
        BZ      CC2
        SEP     R4
        DW      K_PIN
        DB      'g s n b d p r m w q (HELP DBG)',0DH,0AH,0
        LBR     CMD
CC2:    LBR     CMDH
CCS:    LOAD    RD, CSTEP
        GLO     RB
        STR     RD
        LOAD    RD, STLINE      ; STLINE: the line it begins on (0: not at a line's start)
        LDI     0
        STR     RD
        INC     RD
        STR     RD
        LOAD    RF, SAVE + 6
        LDA     RF
        PHI     RA
        LDN     RF
        PLO     RA
        LDA     RA
        XRI     0C8H
        LBNZ    CSTEPGO
        DEC     RD
        LDA     RA
        STR     RD
        INC     RD
        LDN     RA
        STR     RD
        LBR     CSTEPGO
; b n: a breakpoint at line n (or the next line with code); b $addr; b: the list, as lines
CB:     SEP     R4
        DW      K_SKIPSP
        LDN     RF
        LBZ      CBLIST
        XRI     '$'
        BNZ     CB1
        INC     RF
        LBR     CMDH
CB1:    SEP     R4
        DW      LINEARG
        LBDF    CMD
        SEP     R4
        DW      K_PIN
        DB      'Line ',0
        LOAD    RF, BEST
        LDA     RF
        PHI     RD
        LDN     RF
        PLO     RD
        SEP     R4
        DW      K_PDEC
        SEP     R4
        DW      K_PCRLF
        LOAD    RF, BADDR
        LDA     RF
        PHI     RD
        LDN     RF
        PLO     RD
        LBR     BRK1
CBLIST: LOAD    R8, BPS
        LDI     NBP
        PLO     R9
CBL1:   LDA     R8
        PHI     RD
        LDA     R8
        PLO     RD
        INC     R8
        GHI     RD
        BZ      CBL3
        SEP     R4
        DW      WHERE
        BNF     CBL2
        SEP     R4
        DW      K_PHEX4
CBL2:   SEP     R4
        DW      K_PCRLF
CBL3:   DEC     R9
        GLO     R9
        BNZ     CBL1
        LBR     CMD
; d n: line n's breakpoint out; d $addr; d: all
CD:     SEP     R4
        DW      K_SKIPSP
        LDN     RF
        BZ      CD0
        XRI     '$'
        BNZ     CD1
        INC     RF
CD0:    LBR     CMDH
CD1:    SEP     R4
        DW      LINEARG
        LBDF    CMD
        LOAD    RF, BADDR
        LDA     RF
        PHI     RD
        LDN     RF
        PLO     RD
        LBR     D1

; ---- p: the variables here (the function's, or the program's); p name, p f.name, p name[i]
CP:     SEP     R4
        DW      K_SKIPSP
        LDN     RF
        LBZ     PALL
        SEP     R4
        DW      GETNM
        XRI     '.'
        BNZ     PCUR
        LOAD    RA, CDBGV       ; f.name: f's own names
        LDA     RA
        PLO     RE
        LDN     RA
        PLO     RA
        GLO     RE
        PHI     RA
        SEP     R4
        DW      FINDN
        LBDF    PNONE
        LDN     RA
        XRI     4
        LBNZ    PNONE
        SEP     R4
        DW      GETREC
        LOAD    RF, CPTR        ; the name after the '.'
        LDA     RF
        PHI     RD
        LDN     RF
        PLO     RF
        GHI     RD
        PHI     RF
        INC     RF
        SEP     R4
        DW      GETNM
        LOAD    RA, RN
        LDA     RA
        PLO     RE
        LDN     RA
        PLO     RA
        GLO     RE
        PHI     RA
        SEP     R4
        DW      FINDN
        LBDF    PNONE
        BR      PVAR
PCUR:   SEP     R4              ; the function stopped in: its own names first
        DW      PCSET
        SEP     R4
        DW      FINDFN
        BDF     PGLOB
        LOAD    RA, FHI
        LDA     RA
        PLO     RE
        LDN     RA
        PLO     RA
        GLO     RE
        PHI     RA
        SEP     R4
        DW      FINDN
        BNF     PVAR
PGLOB:  LOAD    RA, CDBGV       ; then the program's
        LDA     RA
        PLO     RE
        LDN     RA
        PLO     RA
        GLO     RE
        PHI     RA
        SEP     R4
        DW      FINDN
        LBDF    PNONE
        LDN     RA
        XRI     4
        LBZ     PNONE
PVAR:   SEP     R4              ; RA -> its kind
        DW      GETREC
        LOAD    RF, NAMB
        SEP     R4
        DW      PSTR
        LOAD    RF, CPTR
        LDA     RF
        PHI     RD
        LDN     RF
        PLO     RF
        GHI     RD
        PHI     RF
        LDN     RF
        XRI     '['
        LBNZ    PV2
        INC     RF              ; [i]: an array's one
        SEP     R4
        DW      DECARG
        LBDF    PNONE
        LOAD    RF, RKIND
        LDN     RF
        XRI     1
        LBZ     PNONE
        LOAD    RF, RN
        SEP     R4
        DW      CMPRD
        BDF    PRANGE
        LOAD    RF, WANTL       ; (i kept)
        GHI     RD
        STR     RF
        INC     RF
        GLO     RD
        STR     RF
        LOAD    RF, RLAB        ; R8 = its place: RLAB + i (u8), + 2 i (u16)
        LDA     RF
        PHI     R8
        LDN     RF
        PLO     R8
        LOAD    RF, RKIND
        LDN     RF
        XRI     3
        BZ      PV1
        GLO     RD
        SHL
        PLO     RD
        GHI     RD
        SHLC
        PHI     RD
PV1:    GLO     RD
        STR     R2
        GLO     R8
        ADD
        PLO     R8
        GHI     RD
        STR     R2
        GHI     R8
        ADC
        PHI     R8
        LDI     '['
        SEP     R4
        DW      K_OUT
        LOAD    RF, WANTL
        LDA     RF
        PHI     RD
        LDN     RF
        PLO     RD
        SEP     R4
        DW      K_PDEC
        SEP     R4
        DW      K_PIN
        DB      '] = ',0
        LDI     0
        PHI     RD
        LDA     R8
        PLO     RD
        LOAD    RF, RKIND
        LDN     RF
        XRI     3
        BZ      PV1A
        GLO     RD
        PHI     RD
        LDN     R8
        PLO     RD
PV1A:   SEP     R4
        DW      PNUM
        BR      PVEND
PV2:    SEP     R4
        DW      K_PIN
        DB      ' = ',0
        SEP     R4
        DW      PVAL
PVEND:  SEP     R4
        DW      K_PCRLF
        LBR     CMD
PNONE:  SEP     R4
        DW      K_PIN
        DB      'Not known.',0DH,0AH,0
        LBR     CMD
PRANGE: SEP     R4
        DW      K_PIN
        DB      ' - out of range.',0DH,0AH,0
        LBR     CMD
; p alone: each of the function's names (or the program's), one a line
PALL:   SEP     R4
        DW      PCSET
        SEP     R4
        DW      FINDFN
        LOAD    RA, FHI
        BNF     PA1
        LOAD    RA, CDBGV
PA1:    LDA     RA
        PLO     RE
        LDN     RA
        PLO     RA
        GLO     RE
        PHI     RA
PA2:    SEP     R4
        DW      NEXTREC
        LBDF    CMD
        LOAD    RF, RKIND
        LDN     RF
        XRI     4
        BZ      PA2
        LOAD    RD, RASV        ; (RA kept over the output)
        GHI     RA
        STR     RD
        INC     RD
        GLO     RA
        STR     RD
        LOAD    RF, RNAME
        LDA     RF
        PHI     RD
        LDN     RF
        PLO     RF
        GHI     RD
        PHI     RF
        SEP     R4
        DW      PSTR
        SEP     R4
        DW      K_PIN
        DB      ' = ',0
        SEP     R4
        DW      PVAL
        SEP     R4
        DW      K_PCRLF
        LOAD    RF, RASV
        LDA     RF
        PHI     RA
        LDN     RF
        PLO     RA
        LBR      PA2
; PVAL: the record's value: a number; an array's first 8 numbers; a u8 array as text (to its 0, 60 at most)
PVAL:   LOAD    RF, RLAB
        LDA     RF
        PHI     R8
        LDN     RF
        PLO     R8
        LOAD    RF, RKIND
        LDN     RF
        XRI     3
        BZ      PVT
        LDN     RF
        XRI     1
        BNZ     PVA
        LDA     R8
        PHI     RD
        LDN     R8
        PLO     RD
        BR     PNUM
PVA:    LDI     8               ; 8 at most
        PLO     R9
PVA1:   LDA     R8
        PHI     RD
        LDA     R8
        PLO     RD
        SEP     R4
        DW      PNUM
        LOAD    RF, RN          ; (RN counts down: how many are left)
        INC     RF
        LDN     RF
        SMI     1
        STR     RF
        DEC     RF
        LDN     RF
        SMBI    0
        STR     RF
        INC     RF
        SEX     RF
        OR
        SEX     R2
        BZ      PVA9
        DEC     R9
        GLO     R9
        BZ      PVA8
        LDI     ' '
        SEP     R4
        DW      K_OUT
        BR      PVA1
PVA8:   SEP     R4
        DW      K_PIN
        DB      ' ...',0
PVA9:   SEP     R5
PVT:    LDI     60              ; 60, or its size if less
        PLO     R9
        LOAD    RF, RN
        LDA     RF
        BNZ     PVT0
        LDN     RF
        SMI     60
        BDF     PVT0
        LDN     RF
        PLO     R9
PVT0:
        LDI     '"'
        SEP     R4
        DW      K_OUT
PVT1:   LDA     R8
        BZ      PVT3
        PLO     RE
        SMI     20H
        BNF     PVT2
        SMI     5FH
        BDF     PVT2
        GLO     RE
        BR      PVT2A
PVT2:   LDI     '.'
PVT2A:  SEP     R4
        DW      K_OUT
        DEC     R9
        GLO     R9
        BNZ     PVT1
PVT3:   LDI     '"'
        LBR     K_OUT
; PNUM: RD in decimal, and as an int too when it is 32768 or over
PNUM:   SEP     R4
        DW      K_PDEC
        GHI     RD
        ANI     80H
        BZ      PN9
        GHI     RD
        STXD
        GLO     RD
        STXD
        SEP     R4
        DW      K_PIN
        DB      ' (-',0
        IRX
        LDXA
        PLO     RD
        LDX
        PHI     RD
        GLO     RD
        SDI     0
        PLO     RD
        GHI     RD
        SDBI    0
        PHI     RD
        SEP     R4
        DW      K_PDEC
        LDI     ')'
        LBR     K_OUT
PN9:    SEP     R5

; ---- WHERE: RD = an address: "Line n (f)", and ", at addr" if not at the line's start: D = 1 if at it.
;   DF = 1 (nothing said, RD as it was): not in a C function
WHERE:  LOAD    RF, PCV
        GHI     RD
        STR     RF
        INC     RF
        GLO     RD
        STR     RF
        SEP     R4
        DW      FINDFN
        BNF     WH1
        LOAD    RF, PCV
        LDA     RF
        PHI     RD
        LDN     RF
        PLO     RD
        LDI     1
        SHR
        SEP     R5
WH1:    SEP     R4              ; LINE, LADDR: the last line's start up to it
        DW      LINEAT
        SEP     R4
        DW      K_PIN
        DB      'Line ',0
        LOAD    RF, CLINE
        LDA     RF
        PHI     RD
        LDN     RF
        PLO     RD
        SEP     R4
        DW      K_PDEC
        SEP     R4
        DW      K_PIN
        DB      ' (',0
        LOAD    RF, FNAME
        LDA     RF
        PHI     RD
        LDN     RF
        PLO     RF
        GHI     RD
        PHI     RF
        SEP     R4
        DW      PSTR
        LDI     ')'
        SEP     R4
        DW      K_OUT
        LOAD    RF, LADDR       ; at the line's start?
        LDA     RF
        PHI     RD
        LDN     RF
        PLO     RD
        LOAD    RF, PCV
        LDA     RF
        STR     R2
        GHI     RD
        XOR
        BNZ     WH2
        LDN     RF
        STR     R2
        GLO     RD
        XOR
        BNZ     WH2
        LDI     2
        SHR
        SEP     R5
WH2:    SEP     R4
        DW      K_PIN
        DB      ', at ',0
        LOAD    RF, PCV
        LDA     RF
        PHI     RD
        LDN     RF
        PLO     RD
        SEP     R4
        DW      K_PHEX4
        LDI     0
        SHR
        SEP     R5

; PCSET: PCV = the stop (SAVE's R3)
PCSET:  LOAD    RF, SAVE + 6
        LOAD    RD, PCV
        LDA     RF
        STR     RD
        INC     RD
        LDN     RF
        STR     RD
        SEP     R5
; FINDFN: the C function PCV is in: FNAME, FLO, FHI (DF = 0); DF = 1: none
FINDFN: LOAD    RF, CDBGV
        LDA     RF
        PHI     RA
        LDN     RF
        PLO     RA
FF1:    SEP     R4
        DW      NEXTREC
        BDF     FF9
        LOAD    RF, RKIND
        LDN     RF
        XRI     4
        BNZ     FF1
        LOAD    RF, PCV
        LDA     RF
        PHI     RD
        LDN     RF
        PLO     RD
        LOAD    RF, RLAB
        SEP     R4
        DW      CMPRD
        BNF     FF1
        LOAD    RF, RN
        SEP     R4
        DW      CMPRD
        BDF     FF1
        LOAD    RF, RNAME       ; RNAME -> FNAME, RLAB RN -> FLO FHI
        LOAD    RD, FNAME
        LDA     RF
        STR     RD
        INC     RD
        LDA     RF
        STR     RD
        INC     RD
        INC     RF
        LDI     4
        PLO     RC
FF2:    LDA     RF
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        BNZ     FF2
        ADI     0
FF9:    SEP     R5
; LINEAT: CLINE and LADDR: the last line's start from FLO up to PCV
LINEAT: LOAD    RF, PCV         ; TGT = PCV + 1
        LOAD    RD, TGT
        INC     RF
        LDN     RF
        ADI     1
        INC     RD
        STR     RD
        DEC     RF
        DEC     RD
        LDN     RF
        ADCI    0
        STR     RD
        LOAD    RF, FLO
        LDA     RF
        PHI     R7
        LDN     RF
        PLO     R7
LA1:    GHI     R7
        PHI     RD
        GLO     R7
        PLO     RD
        LOAD    RF, TGT
        SEP     R4
        DW      CMPRD
        BDF     LA9
        LDN     R7
        XRI     0C8H
        BNZ     LA2
        LOAD    RF, CLINE        ; LINE, then LADDR
        INC     R7
        LDA     R7
        STR     RF
        INC     RF
        LDN     R7
        STR     RF
        INC     RF
        DEC     R7
        DEC     R7
        GHI     R7
        STR     RF
        INC     RF
        GLO     R7
        STR     RF
LA2:    SEP     R4
        DW      NEXTI
        BR      LA1
LA9:    SEP     R5
; LINEARG: RF -> a line number: BEST = the first line from it on with code, BADDR its start (DF = 0); DF = 1
;   (said): none
LINEARG: SEP    R4
        DW      DECARG
        LBDF     LG8
        LOAD    RF, WANTL
        GHI     RD
        STR     RF
        INC     RF
        GLO     RD
        STR     RF
LGW:    LOAD    RF, BEST        ; (CINIT comes in here, WANTL set)
        LDI     0FFH
        STR     RF
        INC     RF
        STR     RF
        LOAD    RF, CDBGV
        LDA     RF
        PHI     RA
        LDN     RF
        PLO     RA
LG1:    SEP     R4
        DW      NEXTREC
        BDF     LG7
        LOAD    RF, RKIND
        LDN     RF
        XRI     4
        BNZ     LG1
        LOAD    RF, RLAB
        LDA     RF
        PHI     R7
        LDN     RF
        PLO     R7
LG2:    GHI     R7              ; to D_name
        PHI     RD
        GLO     R7
        PLO     RD
        LOAD    RF, RN
        SEP     R4
        DW      CMPRD
        BDF     LG1
        LDN     R7
        XRI     0C8H
        BNZ     LG3
        INC     R7              ; RD = its line: WANTL <= it < BEST?
        LDA     R7
        PHI     RD
        LDN     R7
        PLO     RD
        DEC     R7
        DEC     R7
        LOAD    RF, WANTL
        SEP     R4
        DW      CMPRD
        BNF     LG3
        LOAD    RF, BEST
        SEP     R4
        DW      CMPRD
        BDF     LG3
        LOAD    RF, BEST        ; BEST, BADDR
        GHI     RD
        STR     RF
        INC     RF
        GLO     RD
        STR     RF
        INC     RF
        GHI     R7
        STR     RF
        INC     RF
        GLO     R7
        STR     RF
LG3:    SEP     R4
        DW      NEXTI
        BR      LG2
LG7:    LOAD    RF, BEST        ; any?
        LDA     RF
        ANI     80H
        BNZ     LG8
        SHR                     ; (D = 0) DF = 0
        SEP     R5
LG8:    SEP     R4
        DW      K_PIN
        DB      'No code there.',0DH,0AH,0
        LDI     1
        SHR
        SEP     R5
; NEXTI: R7 past its instruction (CC's code: C0-CF and SEP R4 + DW 3 bytes; 30-3F, 7C 7D 7F, F8-FF but FE: 2)
NEXTI:  LDN     R7
        PLO     RE
        SMI     0C0H
        BNF     NI2
        SMI     10H
        BNF     NI3
        GLO     RE
        XRI     0D4H
        BZ      NI3
        GLO     RE
        SMI     0F8H
        BNF     NI1
        GLO     RE
        XRI     0FEH
        BZ      NI1
        BR      NIT
NI2:    GLO     RE
        SMI     30H
        BNF     NI1
        SMI     10H
        BNF     NIT
        GLO     RE
        XRI     7CH
        BZ      NIT
        GLO     RE
        XRI     7DH
        BZ      NIT
        GLO     RE
        XRI     7FH
        BZ      NIT
NI1:    INC     R7
        SEP     R5
NI3:    INC     R7
NIT:    INC     R7
        INC     R7
        SEP     R5
; CMPRD: DF = 1 if RD >= the word at RF (RF kept)
CMPRD:  INC     RF
        SEX     RF
        GLO     RD
        SM
        DEC     RF
        GHI     RD
        SMB
        SEX     R2
        SEP     R5
; NEXTREC: RA -> a record: RNAME, RKIND, RLAB, RN, RA -> the next (DF = 0); DF = 1: the list's end
NEXTREC: LDN    RA
        LBZ      NR9
        LOAD    RF, RNAME
        GHI     RA
        STR     RF
        INC     RF
        GLO     RA
        STR     RF
NR1:    LDA     RA
        BNZ     NR1
; GETREC: RA -> a record's kind: RKIND, RLAB, RN, RA -> the next
GETREC: LOAD    RF, RKIND
        LDI     5
        PLO     RC
GR1:    LDA     RA
        STR     RF
        INC     RF
        DEC     RC
        GLO     RC
        BNZ     GR1
        ADI     0
        SEP     R5
NR9:    LDI     1
        SHR
        SEP     R5
; FINDN: NAMB's record in the list at RA: DF = 0, RA -> its kind; DF = 1: not there
FINDN:  LDN     RA
        BZ      NR9
        LOAD    RF, NAMB
FN1:    LDA     RF
        STR     R2
        LDA     RA
        XOR
        BNZ     FN2
        DEC     RA
        LDA     RA
        BNZ     FN1
        ADI     0               ; found: DF = 0
        SEP     R5
FN2:    DEC     RA
FN3:    LDA     RA
        BNZ     FN3
        GLO     RA
        ADI     5
        PLO     RA
        GHI     RA
        ADCI    0
        PHI     RA
        BR      FINDN
; GETNM: RF -> a name (to a space, '.', '[' or the end): into NAMB (15 at most); D = the character after it,
;   CPTR = RF -> it
GETNM:  LOAD    RD, NAMB
        LDI     15
        PLO     RC
GN1:    LDN     RF
        BZ      GN9
        XRI     ' '
        BZ      GN9
        XRI     ' ' XOR '.'
        BZ      GN9
        XRI     '.' XOR '['
        BZ      GN9
        DEC     RC
        GLO     RC
        BZ      GN9
        LDA     RF
        STR     RD
        INC     RD
        BR      GN1
GN9:    LDI     0
        STR     RD
        LOAD    RD, CPTR
        GHI     RF
        STR     RD
        INC     RD
        GLO     RF
        STR     RD
        LDN     RF
        SEP     R5
; DECARG: RF -> a decimal number -> RD (DF = 1: none)
DECARG: SEP     R4
        DW      K_SKIPSP
        LDI     0
        PHI     RD
        PLO     RD
        LDN     RF
        SMI     '0'
        BNF     DAN
        SMI     10
        BDF     DAN
DA1:    LDN     RF
        SMI     '0'
        BNF     DA9
        SMI     10
        BDF     DA9
        GLO     RD              ; RD = 10 RD + the digit
        SHL
        PLO     RC
        GHI     RD
        SHLC
        PHI     RC
        GLO     RC
        SHL
        PLO     RD
        GHI     RC
        SHLC
        PHI     RD
        GLO     RD
        SHL
        PLO     RD
        GHI     RD
        SHLC
        PHI     RD
        GLO     RC
        STR     R2
        GLO     RD
        ADD
        PLO     RD
        GHI     RC
        STR     R2
        GHI     RD
        ADC
        PHI     RD
        LDA     RF
        SMI     '0'
        STR     R2
        GLO     RD
        ADD
        PLO     RD
        GHI     RD
        ADCI    0
        PHI     RD
        BR      DA1
DA9:    ADI     0
        SEP     R5
DAN:    LDI     1
        SHR
        SEP     R5
; PSTR: the text at RF (to its 0); R7 kept
PSTR:   GHI     R7
        STXD
        GLO     R7
        STXD
        GHI     RF
        PHI     R7
        GLO     RF
        PLO     R7
PS1:    LDA     R7
        BZ      PS9
        SEP     R4
        DW      K_OUT
        BR      PS1
PS9:    IRX
        LDXA
        PLO     R7
        LDX
        PHI     R7
        SEP     R5

; the C level's variables (0 in the file: each run starts with them 0)
CSTEP:  DB      0               ; 'S' or 'N': a C step going on
STLINE: DB      0,0             ; the line it began on
CDBGV:  DB      0,0             ; _DBGV
CBEND:  DB      0,0             ; _BEND
PCV:    DB      0,0             ; an address being looked up
TGT:    DB      0,0
FNAME:  DB      0,0             ; FINDFN: its name, FLO its start, FHI its end (D_name: its names)
FLO:    DB      0,0
FHI:    DB      0,0
RNAME:  DB      0,0             ; NEXTREC: the name, then (GETREC) the kind, the label, n
RKIND:  DB      0
RLAB:   DB      0,0
RN:     DB      0,0
CLINE:  DB      0,0             ; LINEAT: the line, then its start
LADDR:  DB      0,0
WANTL:  DB      0,0             ; LINEARG
BEST:   DB      0,0
BADDR:  DB      0,0
CPTR:   DB      0,0             ; GETNM: after the name
RASV:   DB      0,0
NAMB:   DB      0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
CEND    EQU     $
        END
