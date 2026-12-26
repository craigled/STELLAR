; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; pipe.asm - PIPE.PRG: "DIR /BIN | GREP PRG | WC" - what one command prints is the next one's file. Nobody types PIPE:
; the kernel runs it when a line has a | outside quotes (M1X), with the whole line.
;
; How: every text tool here takes its file last, so each command is run as a plain line of its own:
;       DIR /BIN > /_PIPE1.TMP      GREP PRG /_PIPE1.TMP > /_PIPE2.TMP      WC /_PIPE2.TMP
; PIPE makes the first of these lines at LINE, puts the commands still to come at LINE's end, sets K_PIPEF's bit 7 and
; has the kernel run it (K_EXEC: PIPE is gone from memory). When it ends the kernel's MAIN runs PIPE again, before a
; script's next step or the prompt: to a script, to MAKE and to CRON a pipe is one command. (No script is
; written for SH: it would put $ in a second time, and SH would be loaded between the steps.)
;
; K_PIPEF: 81H a command with more after it is running, 82H the last one is; the kernel doubles it, so PIPE finds 2 or 4.
; LINE's end while a command runs: the commands to come (a 01 for each |, a 0 after the last) up to $70FB, then $70FC the
; sum, $70FD the number of the command running, $70FE 1 = its status 1 is no failure (GREP, DIFF), $70FF where they start.
;
; A command that fails ends the pipe (its reason is on the screen); GREP finding nothing does not. $? is the last one's.
; The two files take turns. One being written is hidden, so that DIR does not list it; it is shown before it is
; read, as the tools pass hidden files by. Both are deleted at the end.
        CPU     1802
        INCL    "ltos.inc"
        INCL    "kapi.inc"
        INCL    "out/ksyms.inc"

WB      EQU     3F00H           ; the line (256; page-aligned; below SH's code at $4000, which stays as it is)
TAIL    EQU     KS_LINE + 0FCH  ; sum, number, flag, start

        ORG     PRGORG - 6
        DW      PRGORG, PEND - PRGORG, START
        ORG     PRGORG
        DB      'VER:1.0',0
START:  LOAD    RD, K_STAMP     ; built for this kernel? (it uses the kernel's routines directly)
        LDA     RD
        XRI     HIGH(KS_STAMPV)
        LBNZ    OLD
        LDN     RD
        XRI     LOW(KS_STAMPV)
        LBNZ    OLD
        LOAD    RD, K_PIPEF     ; a new pipe, on with one (2), or its last command done (4)?
        LDN     RD
        PLO     R7
        LDI     0
        STR     RD
        GLO     R7
        XRI     2
        LBZ     NEXT
        XRI     2 XOR 4
        LBZ     CLEAN           ; (K_STAT: the last command's)

; ---- a new pipe: the line into WB, a 01 for each | outside quotes; every command looked at before any runs
        SEP     R4              ; (a script's > still open: closed - K_EXEC skips MAIN's RCLOSE)
        DW      KS_RCLOSE
        LOAD    RF, KS_LINE
        LOAD    RD, WB
        LDI     0
        PLO     RB              ; RB.0 = the quote it is in
        PLO     R8              ; R8.0 = 1: this command has something in it
        PHI     R8              ; R8.1 = 1: ... and a >
        LDI     1
        PLO     R7              ; R7.0 = the commands
N1:     LDA     RF
        STR     RD
        LBZ     N9
        PLO     R9
        GLO     RB
        LBZ     N2
        STR     R2              ; in quotes: the closing one?
        GLO     R9
        XOR
        LBNZ    N5
        PLO     RB
        LBR     N5
N2:     GLO     R9
        XRI     27H
        LBZ     NQ
        XRI     27H XOR 22H
        LBZ     NQ
        XRI     22H XOR '|'
        LBZ     NB
        XRI     '|' XOR '>'
        LBNZ    N3
        LDI     1
        PHI     R8
N3:     GLO     R9
        XRI     ' '
        LBZ     N6
N5:     LDI     1
        PLO     R8
N6:     INC     RD
        LBR     N1
NQ:     GLO     R9
        PLO     RB
        LBR     N5
NB:     GLO     R8              ; a |: the command before it
        LBZ     EMISS
        GHI     R8
        LBNZ    EGT
        LDI     1
        STR     RD
        INC     RD
        LDI     0
        PLO     R8
        PHI     R8
        GLO     R7
        ADI     1
        PLO     R7
        LBR     N1
N9:     GLO     R7              ; (PIPE typed)
        XRI     1
        LBZ     USAGE
        GLO     R8
        LBZ     EMISS
        LOAD    RD, NUM         ; NUM = 1, PTR = WB
        LDI     1
        STR     RD
        INC     RD
        LDI     HIGH(WB)
        STR     RD
        INC     RD
        LDI     LOW(WB)
        STR     RD
        GLO     R7              ; the files: empty and hidden (the second only for three commands or more)
        SMI     3
        LBNF    N10
        LDI     '2'
        SEP     R4
        DW      NEWF
        LBDF    EFILE
N10:    LDI     '1'
        SEP     R4
        DW      NEWF
        LBDF    EFILE

; ---- the command at PTR, number NUM: made into a plain line at LINE, and run
RUNST:  LOAD    RD, PTR
        LDA     RD
        PHI     RF
        LDN     RD
        PLO     RF
        LOAD    RD, KS_LINE
        LDI     0
        PLO     RC              ; RC.0 = the line's length
RS1:    LDN     RF
        LBZ     RS2
        XRI     1
        LBZ     RS2
        LDA     RF
        STR     RD
        INC     RD
        GLO     RC
        ADI     1
        PLO     RC
        LBR     RS1
RS2:    LDI     0               ; R9 = where the commands to come start (the last: none, the line may go to $FF)
        PHI     R9
        LDI     0FFH
        PLO     R9
        LDI     14              ; (' /_PIPE1.TMP' and a 0)
        PHI     RC              ; RC.1 = the room still needed
        LDN     RF
        PLO     RB              ; RB.0 = 0: the last command
        LBZ     RS4
        LDI     30              ; (' > /_PIPE2.TMP' too)
        PHI     RC
        LDI     0FCH
        PLO     R9
        INC     RF              ; RF -> the commands to come
        GHI     RF
        PHI     RA
        GLO     RF
        PLO     RA
RS3:    DEC     R9
        LDA     RA
        LBNZ    RS3
        GHI     R9
        LBNZ    ELONG
RS4:    GLO     RC              ; the line and the rest: room for both?
        STR     R2
        GHI     RC
        ADD
        LBDF    ELONG
        STR     R2
        GLO     R9
        SM
        LBNF    ELONG
        LOAD    RA, NUM         ; not the first: its file, last
        LDN     RA
        SMI     2
        LBNF    RS5
        LDN     RA              ; (number 2 reads file 1, 3 reads 2, 4 reads 1 ...)
        SMI     1
        SEP     R4
        DW      WHICH
        LOAD    RA, TIN
        SEP     R4
        DW      APPEND
RS5:    GLO     RB              ; not the last: its output
        LBZ     RS6
        LOAD    RA, NUM
        LDN     RA
        SEP     R4
        DW      WHICH
        LOAD    RA, TOUT
        SEP     R4
        DW      APPEND
RS6:    LDI     0
        STR     RD
        GLO     RB
        LBZ     RS9
        SEP     R4              ; R8.0 = 1: GREP or DIFF
        DW      SOFT
        LDI     HIGH(KS_LINE)   ; the commands to come -> LINE's end, summed (R8.1)
        PHI     RD
        GLO     R9
        PLO     RD
        LDI     0
        PHI     R8
RS7:    LDA     RF
        STR     RD
        INC     RD
        PLO     RA
        STR     R2
        GHI     R8
        ADD
        PHI     R8
        GLO     RA
        LBNZ    RS7
        LOAD    RD, TAIL + 1    ; the number, the flag, where they start; the sum
        LOAD    RA, NUM
        LDN     RA
        STR     RD
        INC     RD
        GLO     R8
        STR     RD
        INC     RD
        GLO     R9
        STR     RD
        SEP     R4
        DW      SUM3            ; (D = R8.1 + the three + 5AH)
        LOAD    RD, TAIL
        GLO     RA
        STR     RD
        LDI     81H
        LSKP
RS9:    LDI     82H
        PLO     RB
        LOAD    RD, K_PIPEF
        GLO     RB
        STR     RD
        LOAD    RD, KS_CWD      ; from the current folder
        LOAD    RF, KS_WDIR
        LDA     RD
        STR     RF
        INC     RF
        LDN     RD
        STR     RF
        LBR     K_EXEC

; ---- a command has ended, more to come
NEXT:   LOAD    RD, TAIL + 3    ; the commands to come, as they were left? (few programs write there)
        LDN     RD
        PLO     RF
        LDI     HIGH(KS_LINE)
        PHI     RF
        LOAD    RD, WB          ; ... into WB
        LDI     0
        PHI     R8
NX1:    LDA     RF
        STR     RD
        INC     RD
        PLO     RA
        STR     R2
        GHI     R8
        ADD
        PHI     R8
        GLO     RF              ; (never past $70FC)
        XRI     0FDH
        LBZ     ELOST
        GLO     RA
        LBNZ    NX1
        GLO     RF
        XRI     0FCH
        LBNZ    ELOST
        SEP     R4
        DW      SUM3
        LOAD    RD, TAIL
        GLO     RA
        STR     R2
        LDA     RD
        XOR
        LBNZ    ELOST
        LOAD    RF, NUM         ; NUM = the one that ended
        LDA     RD
        STR     RF
        LDN     RD
        PLO     RB              ; (its flag)
        LOAD    RD, K_STAT      ; it failed: the pipe ends (GREP's and DIFF's 1 is an answer)
        LDN     RD
        LBZ     NX2
        XRI     1
        LBNZ    ESTOP
        GLO     RB
        LBZ     ESTOP
NX2:    LDI     15H             ; a key: Ctrl-C or Esc stops the pipe
        STR     R2
        OUT     SELPORT
        DEC     R2
        INP     DATPORT
        ANI     01H
        LBZ     NX3
        LDI     10H
        STR     R2
        OUT     SELPORT
        DEC     R2
        INP     DATPORT
        XRI     03H
        LBZ     ESTOPC
        XRI     03H XOR 1BH
        LBZ     ESTOPC
NX3:    LOAD    RD, NUM         ; its output: hidden no more
        LDN     RD
        SEP     R4
        DW      WHICH
        GLO     R8
        SEP     R4
        DW      FINDF
        LBDF    ELOST
        LDI     20H
        SEP     R4
        DW      SETA
        LBDF    EFILE
        LOAD    RD, NUM         ; the next
        LDN     RD
        ADI     1
        STR     RD
        INC     RD
        LDI     HIGH(WB)
        STR     RD
        INC     RD
        LDI     LOW(WB)
        STR     RD
        LBR     RUNST

; ---- the end: both files deleted. K_STAT is left as it is
CLEAN:  LDI     '1'
        SEP     R4
        DW      KILLF
        LDI     '2'
        SEP     R4
        DW      KILLF
        LBR     K_MAIN

; WHICH: D = a command's number -> R8.0 = the file it writes: '1' for 1, 3, 5 ..., '2' for 2, 4 ...
WHICH:  ADI     1               ; (odd -> even)
        ANI     1
        ADI     '1'
        PLO     R8
        SEP     R5
; APPEND: the text at RA on the line at RD, R8.0 for its '#'
APPEND: LDA     RA
        LBZ     AP9
        XRI     '#'
        LBZ     AP1
        XRI     '#'
        SKP
AP1:    GLO     R8
        STR     RD
        INC     RD
        LBR     APPEND
AP9:    SEP     R5
TIN:    DB      ' /_PIPE#.TMP',0
TOUT:   DB      ' > /_PIPE#.TMP',0
; SOFT: R8.0 = 1 if the command at LINE is GREP or DIFF. RF, R9 and RB kept
SOFT:   LOAD    RA, SOFTT
        LDI     HIGH(KS_LINE)
        PHI     RD
SO1:    LDI     LOW(KS_LINE)
        PLO     RD
SO2:    LDA     RD
        XRI     ' '
        LBZ     SO2
        DEC     RD
SO3:    LDA     RA
        LBZ     SO5
        STR     R2
        LDA     RD
        ANI     0DFH            ; (upper case)
        XOR
        LBZ     SO3
SO4:    LDA     RA              ; not this name: the next
        LBNZ    SO4
SO6:    LDN     RA
        LBNZ    SO1
        PLO     R8
        SEP     R5
SO5:    LDN     RD              ; the word ends here too?
        ANI     0DFH            ; (a space or the end: 0)
        LBNZ    SO6
        LDI     1
        PLO     R8
        SEP     R5
SOFTT:  DB      'GREP',0,'DIFF',0,0
; SUM3: RA.0 = R8.1 + the three bytes after TAIL + 5AH
SUM3:   LOAD    RD, TAIL + 1
        SEX     RD
        GHI     R8
        ADI     5AH
        ADD
        INC     RD
        ADD
        INC     RD
        ADD
        PLO     RA
        SEX     R2
        SEP     R5

; ---- the files. NAMED: D = '1' or '2': RD -> that one's 11-byte name, WDIR = the root
NAMED:  PLO     RB
        LOAD    RD, F11 + 5
        GLO     RB
        STR     RD
        LOAD    RD, KS_WDIR
        LDI     0
        STR     RD
        INC     RD
        STR     RD
        LOAD    RD, F11
        SEP     R5
; FINDF: ... and found: RF -> its entry in DIRBUF (DF = 1: not there)
FINDF:  SEP     R4
        DW      NAMED
        LBR     KS_FINDN
; NEWF: ... made (or made again): empty, hidden. DF = 1: it could not be
NEWF:   PLO     RB
        LOAD    RD, WF
        GLO     RB
        STR     RD
        SEP     R4
        DW      NAMED
        LOAD    RA, WB
        LDI     0
        PHI     RC
        PLO     RC
        SEP     R4
        DW      K_SAVER
        LBDF    NF9
        LOAD    RD, WF
        LDN     RD
        SEP     R4
        DW      FINDF
        LBDF    NF9
        LDI     22H
; SETA: the attribute D into the entry at RF, and its sector written. DF = 1: the card failed
SETA:   PLO     RB
        GLO     RF
        ADI     11
        PLO     RF
        GHI     RF
        ADCI    0
        PHI     RF
        GLO     RB
        STR     RF
        LOAD    RD, KS_DSEC
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        LBR     KS_DIRWR
NF9:    SEP     R5
; KILLF: ... deleted, if it is there
KILLF:  SEP     R4
        DW      FINDF
        LBDF    NF9
        LBR     KS_DELENT

; ---- what can go wrong
USAGE:  SEP     R4
        DW      K_PIN
        DB      'PIPE is run by the | in a line: DIR /BIN | GREP PRG | WC   (HELP PIPE)',0DH,0AH,0
        LBR     BAD
EMISS:  SEP     R4
        DW      K_PIN
        DB      'A command is missing beside the | (quotes make it text: "a | b").',0DH,0AH,0
        LBR     BAD
EGT:    SEP     R4
        DW      K_PIN
        DB      'Only the last command of a pipe can have a >.',0DH,0AH,0
BAD:    LOAD    RD, K_STAT      ; (nothing has run)
        LDI     2
        STR     RD
        LBR     K_MAIN
ELONG:  SEP     R4
        DW      K_PIN
        DB      'The pipe is too long.',0DH,0AH,0
        LBR     FAIL
EFILE:  SEP     R4
        DW      K_PIN
        DB      'The pipe',27H,'s file could not be written (the card full?).',0DH,0AH,0
        LBR     FAIL
ELOST:  SEP     R4
        DW      K_PIN
        DB      'The pipe',27H,'s next commands were lost: the last one used their memory.',0DH,0AH,0
        LBR     FAIL
ESTOPC: SEP     R4
        DW      K_PIN
        DB      '^C',0DH,0AH,0
FAIL:   LOAD    RD, K_STAT
        LDI     1
        STR     RD
        LBR     CLEAN
ESTOP:  SEP     R4              ; (K_STAT stays: the command's)
        DW      K_PIN
        DB      'The pipe stopped: command ',0
        LOAD    RD, NUM
        LDN     RD
        PLO     RD
        LDI     0
        PHI     RD
        SEP     R4
        DW      K_PDEC
        SEP     R4
        DW      K_PIN
        DB      ' failed.',0DH,0AH,0
        LBR     CLEAN
OLD:    SEP     R4
        DW      K_PIN
        DB      'Not for this kernel - install LTOS again.',0DH,0AH,0
        LBR     BAD
F11:    DB      '_PIPE1  TMP'
PEND:
NUM:    DS      1               ; NUM, PTR: in this order
PTR:    DS      2
WF:     DS      1
        END
