; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; ltide.asm - IDE.PRG: IDE [name] - a project screen for coding on LTOS: the folder's .C .SC .ASM .BAS .H .MK
;   files (and its MAKEFILE) in a list, and NANO-style keys that hand each job to the tool that does it:
;     E Enter  edit the file (NANO)          B  build: MAKE (a MAKEFILE here, or the .MK chosen), else
;     D        debug: the line asked, CC -g, then DBG -i [-b n] (IDE -r -d n starts it, not in a script)
;     R        run it (IDE.CFG RUN=, else         CC + ASM (.C), SC (.SC), ASM (.ASM)
;               by the file: NAME, RCBASIC)  J  go to the build's mistake (NANO +line file)
;     O        the build's whole output     A  a new file (its name asked; NANO makes it)
;     S        the order: by name / newest first (kept in /_IDE.DAT); a MAKEFILE is always first
;     PgUp PgDn Home End  move a page, or to the first / last file; rows 2 and 21 say how many more
;     Up Down   choose a file  ?  the keys   ^L  draw again      ^Q  quit
;     K        compile all: C, SC, ASM or all three asked, then every such file in the list in turn (one that fails does
;               not stop the rest); row 22 says how many, and which failed (COMPALL)
;     G        a folder: the ones here (and / ..); Enter: CD there, IDE -r (^Q leaves you there)
;   A B that worked asks on row 22 if the .PRG or .STL (and a big program's .OVL files) is to move to /BIN (ASKMV):
;     Y does it (a job: MV, then IDE -r -m, which says how it went); any other key: no, and it does its own job.
;   A .ASM with a .C of the same name (CC's output) is not listed.
;   (The source is ltide.asm: ide.asm is LTOS's CompactFlash driver.)
;
; Coming back (PLANS/LTOS-IDE.md section 2): each job is a script, /_IDE.SH (hidden), that IDE writes and runs
;   with K_EXEC "SH /_IDE"; its last line is IDE -r, so IDE comes back as it was when the job ends:
;     NANO HELLO.C / IDE -r                 (edit; J: NANO +12 HELLO.C)
;     ECHO IDE build > /_IDE.OUT / echo CC HELLO ... / CC HELLO >> /_IDE.OUT && echo ASM HELLO ... &&
;       ASM HELLO >> /_IDE.OUT / IDE -r -b $?      (echo, SH's own: the step, on the screen)
;     HELLO / IDE -r -k                     (run: -k waits for a key, so the program's output can be read)
;   IDE keeps where it was (the file chosen, the last build) in /_IDE.DAT (hidden). -b n: the build ended with
;   $? = n - IDE reads /_IDE.OUT and keeps its first mistake, a line "NAME.EXT [line ]n: words" (CC, SC and ASM
;   all say it so), or else its last line. MAKE -o /_IDE.OUT adds each command's output to the file.
;   IDE started by its own script (-r) empties K_SHHOOK before the next job, as LC does: that script is at its
;   end, so the next one starts afresh instead of inside it.
;
; Memory: the code from $3000 (to $5DFF); the files $5E00 (96 x 16), their dates $7700 (96 x 4); IDE.CFG $6400; the state $6500
;   (/_IDE.DAT); K's script, or T's functions $6600; the script $6B00; a line of /_IDE.OUT $7900; the key ring $7A00;
;   the variables $7B00.
        CPU     1802
        INCL    "ltos.inc"
        INCL    "kapi.inc"
        INCL    "out/ksyms.inc"

FT      EQU     5E00H           ; the files: [name (11), size (2), its kind (1), 2 spare] each
FTSZ    EQU     16
FTMAX   EQU     96
FD      EQU     7700H           ; each file's date and time: DDATE DTIME (big-endian, 4), as FT's order
SB      EQU     6B00H           ; the script being written (page-aligned; the end of BB's room: one or the other)
ST      EQU     6500H           ; the state (/_IDE.DAT):
S_MAG   EQU     ST              ;  'I','D'
S_CUR   EQU     ST + 2          ;  the file chosen
S_TOP   EQU     ST + 3          ;  the list's top row
S_BST   EQU     ST + 4          ;  the last build: 0 none, 1 worked, 2 failed
S_ERRL  EQU     ST + 5          ;  the mistake's line (text, 6), "" none
S_ERRF  EQU     ST + 11         ;  its file (text, 40)
S_ERRM  EQU     ST + 51         ;  its words, or the output's last line (text, 66)
S_CNM   EQU     ST + 117        ;  the chosen file's name (11): found again by it (a save can move it in the folder)
S_T0    EQU     ST + 128        ;  the build's start: its second, minute, hour (3)
S_TV    EQU     ST + 131        ;  1: S_T0 holds a build's start; 2: S_BTM holds the last build's seconds
S_BTM   EQU     ST + 132        ;  (2) the seconds the last build took (it worked)
S_ORD   EQU     ST + 196        ;  the order: 0 by name, 1 newest first (the last byte: G and IDE keep it)
S_PTS   EQU     ST + 136        ;  a program in parts: how full each is, as text (6 each): the main part, part 1 ... 9
STSZ    EQU     197
CFGB    EQU     6400H           ; IDE.CFG (255 bytes at most)
LB      EQU     7900H           ; a line of /_IDE.OUT (127 + 0; page-aligned)
LBMAX   EQU     127
NROW    EQU     18              ; list rows on the screen (rows 3-20)
KUP     EQU     80H             ; RKEY's codes
KDN     EQU     81H
KRT     EQU     82H
KLT     EQU     83H
KPGUP   EQU     84H
KPGDN   EQU     85H
KHOME   EQU     86H
KEND    EQU     87H
K_MKF   EQU     1               ; a file's kind: MAKEFILE
K_MK    EQU     2               ;  .MK
K_C     EQU     3               ;  .C
K_SC    EQU     4               ;  .SC
K_ASM   EQU     5               ;  .ASM
K_BAS   EQU     6               ;  .BAS
K_H     EQU     7               ;  .H
RING    EQU     7A00H
VARS    EQU     7B00H           ; 0 at the start:
RHEAD   EQU     7B00H           ;  (RHEAD, RTAIL in this order)
RTAIL   EQU     7B01H
NF      EQU     7B02H           ;  the files listed
HASMF   EQU     7B03H           ;  1: a MAKEFILE here
RES     EQU     7B04H           ;  1: IDE -r (back from a job)
KWT     EQU     7B05H           ;  1: -k, a key first
BFL     EQU     7B06H           ;  1: -b n
BSTAT   EQU     7B07H           ;  n's first digit
MSGP    EQU     7B08H           ;  (2) row 22's message, 0: none
SREM    EQU     7B0AH           ;  (2) GETB: the bytes left in DATBUF
SPTR    EQU     7B0CH           ;  (2) and where
LBN     EQU     7B0EH           ;  the line's length
GOTE    EQU     7B0FH           ;  1: a mistake found in the output
OLDC    EQU     7B10H           ;  the row chosen before a move
NFN     EQU     7B12H           ;  T: the functions found
FCUR    EQU     7B13H           ;  T: the one chosen
DBGF    EQU     7B14H           ;  1: D's build (CC -g, then IDE -r -b $? -d n)
DFL     EQU     7B15H           ;  1: -d [n] - DBG next, if the build worked
DLN     EQU     7B16H           ;  D's line, as text (5 + 0); "" main()
GMODE   EQU     7B1CH           ;  1: the chooser lists folders (G), 0: functions (T)
NMORE   EQU     7B1DH           ;  1: the folder has more files than FT holds
ORDCH   EQU     7B1EH           ;  1: S changed the order (saved at ^Q)
LNT     EQU     7BE8H           ;  T: the line's number as 5 digits, a 0 (6)
BLDF    EQU     7B11H           ;  1: the job is a build
ASKF    EQU     7B1FH           ;  row 22 asks "move to /BIN?": 1 it is new there, 2 /BIN has one (0: not asked)
N11     EQU     7B20H           ;  an 11-byte name
NAMEB   EQU     7B30H           ;  IDE name: the name typed (64)
RUNC    EQU     7B70H           ;  IDE.CFG's RUN= (64)
TB      EQU     7BB0H           ;  a name as text (16)
INB     EQU     7BC0H           ;  A's name typed (40)
SEC     EQU     7BEEH           ;  the clock (RTCGET): SEC MIN HOUR DAY MON YY
MIN     EQU     7BEFH
HOUR    EQU     7BF0H
DAY     EQU     7BF1H
MON     EQU     7BF2H
YY      EQU     7BF3H
MVF     EQU     7BF4H           ;  1: -m (back from the move)
BIGS    EQU     7BF5H           ;  1: the script is at BB, not SB (K's)
VEND    EQU     7BF6H
OT      EQU     6600H           ; T: the functions, [the line's number (6), its text (34)] each
OTSZ    EQU     40
OTMAX   EQU     18
MBUF    EQU     6600H           ; (the same place, T not in use:) ASKMV's question (80)
BB      EQU     6600H           ; (the same place too:) K's script (1.5 KB: 96 lines of 11 at most, and COMPALL's own ~450: verify_ide 13)
BNAM    EQU     6680H           ;  the program built, NAME.PRG or NAME.STL (13)
BPTH    EQU     6690H           ;  /BIN/ and it (18)

        ORG     PRGORG - 6
        DW      PRGORG, PEND - PRGORG, START
        ORG     PRGORG
        DB      'VER:1.0',0
START:  LOAD    RD, 032DH       ; built for this kernel? (it uses the kernel's routines directly)
        LDA     RD
        XRI     HIGH(KS_STAMPV)
        LBNZ    OLD
        LDN     RD
        XRI     LOW(KS_STAMPV)
        LBNZ    OLD
        SEP     R4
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
        LOAD    RD, ST
        LDI     STSZ
        PLO     RC
ZS:     LDI     0
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        BNZ     ZS
; ---- the words typed: -r -k -b n, or a name
AR1:    SEP     R4
        DW      K_SKIPSP
        LDN     RF
        BZ      AR9
        XRI     '-'
        BNZ     AR5
        INC     RF
        LDA     RF
        ANI     0DFH
        XRI     'R'
        BNZ     AR2
        LOAD    RD, RES
        BR      AR4
AR2:    XRI     'R' XOR 'K'
        BNZ     AR3
        LOAD    RD, KWT
        BR      AR4
AR3:    XRI     'K' XOR 'B'
        BNZ     AR3D
        LOAD    RD, BFL
        LDI     1
        STR     RD
        SEP     R4
        DW      K_SKIPSP
        LDN     RF
        BZ      AR1
        LDA     RF              ; $?'s first digit (LOAD uses D: kept in RC.0)
        PLO     RC
        LOAD    RD, BSTAT
        GLO     RC
        STR     RD
        BR      AR6
AR3D:   XRI     'B' XOR 'M'     ; -m: back from the move to /BIN
        BNZ     AR3M
        LOAD    RD, MVF
        BR      AR4
AR3M:   XRI     'M' XOR 'D'     ; -d [n]: the debug build's end - DBG -i [-b n] next, if it worked
        LBNZ    USE
        LOAD    RD, DFL
        LDI     1
        STR     RD
        SEP     R4
        DW      K_SKIPSP
        LOAD    RD, DLN
        LDI     5
        PLO     RC
AR3E:   LDN     RF
        SMI     '0'
        BNF     AR3F
        SMI     10
        BDF     AR3F
        LDA     RF
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        BNZ     AR3E
AR3F:   LDI     0
        STR     RD
        BR      AR1
AR4:    LDI     1
        STR     RD
AR6:    LDN     RF              ; to the word's end
        BZ      AR1
        XRI     ' '
        BZ      AR1
        INC     RF
        BR      AR6
AR5:    LOAD    RD, NAMEB       ; a name: kept (the list starts on it)
        LDI     63
        PLO     RC
AR5A:   LDN     RF
        BZ      AR5B
        XRI     ' '
        BZ      AR5B
        LDA     RF
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        LBZ     USE
        BR      AR5A
AR5B:   LDI     0
        STR     RD
        BR      AR1
; ---- back from a job: the state as it was; the build's output read
AR9:    SEP     R4              ; the state kept (IDE alone: only its order - the last byte)
        DW      LDSTATE
        LOAD    RD, RES
        LDN     RD
        LBNZ    AR9B
        LOAD    RD, ST
        LDI     STSZ - 1
        PLO     RC
AR9Z:   LDI     0
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        LBNZ    AR9Z
AR9B:   LOAD    RD, BFL
        LDN     RD
        BZ      AR9C
        SEP     R4
        DW      READOUT
        SEP     R4
        DW      BTIME
AR9C:   LOAD    RD, KWT         ; -k: a key first (the program's output stays to be read)
        LDN     RD
        BZ      AR9D
        SEP     R4
        DW      TPIN
        DB      0DH,0AH,1BH,'[7m',' IDE: a key to go back ',1BH,'[0m',0
        SEP     R4
        DW      GETK
AR9D:   LOAD    RD, NAMEB       ; IDE name: start on it; back from a job: on the one chosen before (LIST needs to know)
        LDN     RD
        BZ      AR9K
        LOAD    RF, NAMEB
        LOAD    RD, N11
        SEP     R4
        DW      K_PARSE
        LOAD    RC, S_CNM
        LDI     0
        STR     RC
        BDF     AR9K            ; (not a name)
        LOAD    RD, N11
        LDI     11
        PLO     RB
AR9N:   LDA     RD
        STR     RC
        INC     RC
        DEC     RB
        GLO     RB
        BNZ     AR9N
AR9K:
        SEP     R4              ; (over 5 seconds at 1.75 MHz; the first screen clears it)
        DW      K_PIN
        DB      'Starting up...',0
        SEP     R4
        DW      LIST
        SEP     R4
        DW      READCFG
        LOAD    RD, S_CNM
        LDN     RD
        BZ      AR9F
        LOAD    RC, N11
        LDI     11
        PLO     RB
AR9M:   LDA     RD
        STR     RC
        INC     RC
        DEC     RB
        GLO     RB
        BNZ     AR9M
        SEP     R4
        DW      FINDN
AR9F:   LOAD    RD, S_CUR       ; the file chosen: still in the list; the top: it on the screen
        LDN     RD
        STR     R2
        LOAD    RD, NF
        LDN     RD
        SD
        BNF     AR9J
        LOAD    RD, S_CUR
        LDI     0
        STR     RD
AR9J:   SEP     R4
        DW      TOPFIX
        LOAD    RD, DFL         ; -d: the build worked - DBG
        LDN     RD
        BNZ     AR9G
        SEP     R4              ; B worked: move it to /BIN?  -m: moved?
        DW      ASKMV
        BR      DRAW
AR9G:
        LOAD    RD, S_BST
        LDN     RD
        XRI     1
        LBZ     DBGGO
; ==== the screen, and the keys
DRAW:   SEP     R4
        DW      DRAWALL
LOOP:   SEP     R4
        DW      RKEY
        PLO     RC
        LOAD    RD, MSGP        ; a message: gone with the next key
        LDA     RD
        LBZ     LP0
        DEC     RD
        LDI     0
        STR     RD
        INC     RD
        STR     RD
        SEP     R4
        DW      TPIN
        DB      1BH,'[22;1H',1BH,'[K',0
LP0:    LOAD    RD, ASKF        ; "move to /BIN?" was asked: Y; any other key, its own job
        LDN     RD
        BZ      LP1
        PLO     RB
        LDI     0
        STR     RD
        GLO     RC
        ANI     0DFH
        XRI     'Y'
        LBZ     MOVEB
LP1:    GLO     RC              ; a letter, small or capital (Craig 2026-12-30: plain letters, as TODO's and LTPLAN's)
        SMI     'a'
        BNF     LP2
        SMI     26
        BDF     LP2
        GLO     RC
        ANI     0DFH
        PLO     RC
LP2:    GLO     RC
        XRI     KUP
        LBZ     KYUP
        GLO     RC
        XRI     10H             ; ^P
        LBZ     KYUP
        GLO     RC
        XRI     KDN
        LBZ     KYDN
        GLO     RC
        XRI     0EH             ; ^N
        LBZ     KYDN
        GLO     RC
        XRI     0DH             ; Enter
        LBZ     EDIT
        GLO     RC
        XRI     'E'
        LBZ     EDIT
        GLO     RC
        XRI     'B'
        LBZ     BUILD
        GLO     RC
        XRI     'R'
        LBZ     RUN
        GLO     RC
        XRI     'D'
        LBZ     DEBUG
        GLO     RC
        XRI     'J'
        LBZ     JUMP
        GLO     RC
        XRI     'O'
        LBZ     OUTPUT
        GLO     RC
        XRI     'A'
        LBZ     NEWF
        GLO     RC
        XRI     0CH             ; ^L
        LBZ     DRAW
        GLO     RC
        XRI     'F'
        LBZ     LAYOUT
        GLO     RC
        XRI     'T'
        LBZ     FUNCS
        GLO     RC
        XRI     'G'
        LBZ     GFOLD
        GLO     RC
        XRI     'K'
        LBZ     COMPALL
        GLO     RC
        XRI     'S'
        LBZ     SORTK
        GLO     RC
        XRI     KPGDN
        LBZ     KYPGD
        GLO     RC
        XRI     KPGUP
        LBZ     KYPGU
        GLO     RC
        XRI     KHOME
        LBZ     KYHOM
        GLO     RC
        XRI     KEND
        LBZ     KYEND
        GLO     RC
        XRI     '?'
        BZ      KEYS
        GLO     RC
        XRI     0BH             ; ^K, as ?
        BZ      KEYS
        GLO     RC
        XRI     11H             ; ^Q
        LBZ     QUIT
        LBR     LOOP
; ---- ? (^K): every key
KEYS:   SEP     R4
        DW      TPIN
        DB      1BH,'[0m',1BH,'[2J',1BH,'[H',1BH,'[7m IDE - every key ',1BH,'[0m',0DH,0AH,0DH,0AH
        DB      ' Up Down PgUp PgDn Home End   choose a file',0DH,0AH,0DH,0AH
        DB      ' E or Enter  edit it (NANO: ^Q comes back here)',0DH,0AH
        DB      ' A   a new file',0DH,0AH
        DB      ' B   build it (or a MAKEFILE)',0DH,0AH
        DB      ' J   jump to the first mistake',0DH,0AH
        DB      ' O   the build',27H,'s whole output',0DH,0AH
        DB      ' R   run it',0DH,0AH
        DB      ' D   debug it',0DH,0AH,0DH,0AH
        DB      ' K   compile all: C, SC, ASM',0DH,0AH
        DB      ' F   lay the file out (CFMT)',0DH,0AH
        DB      ' T   its functions: Enter goes there',0DH,0AH
        DB      ' G   another folder',0DH,0AH
        DB      ' S   the order: by name, or newest first',0DH,0AH
        DB      ' ^L  draw the screen again',0DH,0AH,0DH,0AH
        DB      ' ^Q  leave      Esc  drops a question, or goes back',0DH,0AH,0DH,0AH
        DB      ' Any key: back.',0
        SEP     R4
        DW      RKEY
        LBR     DRAW
QUIT:   LOAD    RD, ORDCH       ; S used: the order kept for next time
        LDN     RD
        BZ      QU1
        SEP     R4
        DW      SAVEST
QU1:    SEP     R4
        DW      TPIN
        DB      1BH,'[0m',1BH,'[2J',1BH,'[H',1BH,'[?25h',0
        SEP     R5
; SAVEST: the state -> /_IDE.DAT (DF = 1: not saved)
SAVEST: LOAD    RD, S_MAG
        LDI     'I'
        STR     RD
        INC     RD
        LDI     'D'
        STR     RD
        LOAD    RF, SDATN
        LOAD    RA, ST
        LOAD    RC, STSZ
        LBR     SAVEH
; ---- S: the other order (by name / newest first); the file chosen stays chosen
SORTK:  LDI     0
        PLO     R9              ; R9.0 = 1: a file was chosen (its name in N11)
        SEP     R4
        DW      CURF
        BDF     SK1
        SEP     R4
        DW      FTENT
        LOAD    RC, N11
        LDI     11
        PLO     RB
SK0:    LDA     RD
        STR     RC
        INC     RC
        DEC     RB
        GLO     RB
        BNZ     SK0
        LDI     1
        PLO     R9
SK1:    LOAD    RD, S_ORD
        LDN     RD
        XRI     1
        STR     RD
        LOAD    RD, ORDCH
        LDI     1
        STR     RD
        SEP     R4
        DW      SORTF
        LOAD    RD, S_CUR
        LDI     0
        STR     RD
        LOAD    RD, S_TOP       ; (LOAD leaves its low byte in D)
        LDI     0
        STR     RD
        GLO     R9
        BZ      SK2
        SEP     R4
        DW      FINDN
SK2:    SEP     R4
        DW      TOPFIX
        LBR     DRAW
; ---- PgDn PgUp Home End: a page (18) down / up, the first / last file
KYPGD:  LOAD    RD, NF
        LDN     RD
        LBZ     LOOP
        SMI     1
        PLO     RC              ; RC.0: the last
        LOAD    RD, S_CUR
        LDN     RD
        ADI     NROW
        PHI     RC
        STR     R2
        GLO     RC
        SM
        BDF     KPG1            ; last >= it
        GLO     RC
        PHI     RC
KPG1:   GHI     RC
        STR     RD
        BR      KPGM
KYPGU:  LOAD    RD, S_CUR
        LDN     RD
        SMI     NROW
        BDF     KPU1
        LDI     0
KPU1:   STR     RD
        BR      KPGM
KYHOM:  LOAD    RD, S_CUR
        LDI     0
        STR     RD
        BR      KPGM
KYEND:  LOAD    RD, NF
        LDN     RD
        LBZ     LOOP
        SMI     1
        PLO     RC
        LOAD    RD, S_CUR
        GLO     RC
        STR     RD
KPGM:   SEP     R4
        DW      TOPFIX
        SEP     R4
        DW      DRLIST
        LBR     LOOP

; ---- Up / Down: the chosen row moves; the list scrolls when it must
KYUP:   LOAD    RD, S_CUR
        LDN     RD
        LBZ     LOOP
        SEP     R4
        DW      SAVOLD
        LOAD    RD, S_CUR
        LDN     RD
        SMI     1
        STR     RD
        LBR     KYMV
KYDN:   LOAD    RD, S_CUR
        LDN     RD
        ADI     1
        STR     R2
        LOAD    RD, NF
        LDN     RD
        SM
        LBNF    LOOP
        LBZ     LOOP
        SEP     R4
        DW      SAVOLD
        LOAD    RD, S_CUR
        LDN     RD
        ADI     1
        STR     RD
KYMV:   LOAD    RD, S_TOP
        LDN     RD
        PHI     R8
        SEP     R4
        DW      TOPFIX
        LOAD    RD, S_TOP       ; scrolled: all the rows again
        LDN     RD
        STR     R2
        GHI     R8
        XOR
        BZ      KYMV2
        SEP     R4
        DW      DRLIST
        LBR     LOOP
KYMV2:  LOAD    RD, OLDC
        LDN     RD
        PLO     R8
        SEP     R4
        DW      DRROW
        LOAD    RD, S_CUR
        LDN     RD
        PLO     R8
        SEP     R4
        DW      DRROW
        LBR     LOOP
SAVOLD: LOAD    RD, S_CUR
        LDN     RD
        PLO     RC
        LOAD    RD, OLDC
        GLO     RC
        STR     RD
        SEP     R5
; TOPFIX: S_TOP moved so that S_CUR is on the screen
TOPFIX: LOAD    RD, S_CUR
        LDN     RD
        PLO     RC
        LOAD    RD, S_TOP
        LDN     RD
        STR     R2
        GLO     RC
        SM
        BDF     TF1             ; CUR >= TOP
        GLO     RC
        STR     RD
        SEP     R5
TF1:    SMI     NROW            ; CUR - TOP >= NROW: TOP = CUR - NROW + 1
        BNF     TF9
        GLO     RC
        SMI     NROW - 1
        STR     RD
TF9:    SEP     R5

; ==== the jobs: a script, then SH /_IDE
; ---- Edit (Enter, E): NANO name / IDE -r
EDIT:   SEP     R4
        DW      CURF
        BDF     NOFILE
        XRI     K_BAS
        BZ      NOBAS
        LOAD    RA, SB
        SEP     R4
        DW      SPI
        DB      'NANO ',0
EDNAM:  SEP     R4              ; (A comes in here with the name in INB)
        DW      CURNM
ED2:    SEP     R4
        DW      SPI
        DB      0AH,'IDE -r',0AH,0
        LBR     GOJOB
NOBAS:  LOAD    RD, MSGP
        LDI     HIGH(MNOBAS)
        STR     RD
        INC     RD
        LDI     LOW(MNOBAS)
        STR     RD
        LBR     SHMSG
NOFILE: LOAD    RD, MSGP
        LDI     HIGH(MNOF)
        STR     RD
        INC     RD
        LDI     LOW(MNOF)
        STR     RD
        LBR     SHMSG
; ---- A: a new file - its name, then NANO
NEWF:   SEP     R4
        DW      TPIN
        DB      1BH,'[22;1H',1BH,'[K',1BH,'[?25h','New file (as HELLO.C; Esc: no): ',0
        SEP     R4
        DW      TYPED
        LBDF    NWNO
        GLO     RB
        LBZ     NWNO
        LOAD    RA, SB          ; NANO name / IDE -r
        SEP     R4
        DW      SPI
        DB      'NANO ',0
        LOAD    RF, INB
        SEP     R4
        DW      SPUT
        SEP     R4              ; IDE -r name: back on it
        DW      SPI
        DB      0AH,'IDE -r ',0
        LOAD    RF, INB
        SEP     R4
        DW      SPUT
        LDI     0AH
        STR     RA
        INC     RA
        LBR     GOJOB
NWNO:   SEP     R4
        DW      TPIN
        DB      1BH,'[?25l',1BH,'[22;1H',1BH,'[K',0
        LBR     LOOP
; TYPED: a line typed -> INB, 0-ended (39 at most), RB.0 its length. DF = 1: Esc
TYPED:  LOAD    RA, INB
        LDI     0
        PLO     RB
NW1:    SEP     R4
        DW      GETK
        PLO     RC
        XRI     1BH
        BZ      TYNO
        GLO     RC
        XRI     0DH
        BZ      NW5
        GLO     RC
        XRI     08H
        BZ      NW3
        GLO     RC
        XRI     7FH
        BZ      NW3
        GLO     RC              ; a character: kept (39 at most)
        SMI     21H
        BNF     NW1
        GLO     RC
        SMI     7FH
        BDF     NW1
        GLO     RB
        XRI     39
        BZ      NW1
        GLO     RC
        STR     RA
        INC     RA
        INC     RB
        GLO     RC
        SEP     R4
        DW      TXB
        BR      NW1
NW3:    GLO     RB              ; Backspace
        BZ      NW1
        DEC     RA
        DEC     RB
        SEP     R4
        DW      TPIN
        DB      08H,' ',08H,0
        BR      NW1
NW5:    LDI     0
        STR     RA
        SHR                     ; DF = 0
        SEP     R5
TYNO:   LDI     1
        SHR
        SEP     R5
; ---- K: compile all. The kind asked, then a script with a function for each kind and a line for each file:
;     E=0; G=0; W=
;     k() { ... }                       (each: the step said, the compiler's words to /_IDE.OUT, G or E counted)
;     c HELLO / s GUESS / a TOOL ...
;     echo "Compiled: $G, failed: $E$W" >> /_IDE.OUT / IDE -r -b $E
;   So Build: and J show the first mistake, and row 22 has the "Compiled:" line (READOUT).
COMPALL: SEP    R4
        DW      TPIN
        DB      1BH,'[22;1H',1BH,'[K',1BH,'[?25h','Compile all: C, SC, ASM, or Enter for all three (Esc: no): ',0
        SEP     R4
        DW      TYPED
        BDF     NWNO
        LOAD    RF, INB         ; past "*." or "."; then C, SC (or CS), ASM; nothing: all
CA1:    LDN     RF
        XRI     '*'
        BZ      CA2
        XRI     '*' XOR '.'
        BNZ     CA3
CA2:    INC     RF
        LBR     CA1
CA3:    LDN     RF
        BNZ     CA3A
        PLO     R9              ; R9.0: the kind wanted, 0 all
        LBR     CA6
CA3A:   LOAD    RD, CATAB       ; [its letters, 0, its kind] ..., 0
CA4:    LDN     RD
        LBZ     CABAD
        GHI     RF
        PHI     RA
        GLO     RF
        PLO     RA
CA4A:   LDN     RD
        BZ      CA5
        LDN     RA
        ANI     0DFH
        STR     R2
        LDN     RD
        XOR
        BNZ     CA4B
        INC     RA
        INC     RD
        BR      CA4A
CA4B:   LDA     RD              ; not this one: the next
        BNZ     CA4B
        INC     RD
        BR      CA4
CA5:    INC     RD              ; the letters match: the word ends there?
        LDN     RA
        BZ      CA5A
        INC     RD
        LBR     CA4
CA5A:   LDN     RD
        PLO     R9
CA6:    LOAD    RD, BLDF        ; (after TYPED: a build's own words on the screen, its time)
        LDI     1
        STR     RD
        LOAD    RD, BIGS
        LDI     1
        STR     RD
        LOAD    RA, BB
        SEP     R4
        DW      SPI
        DB      'ECHO IDE: compile all > /_IDE.OUT',0AH,'E=0; G=0; W=',0AH
        DB      'k() {',0AH,'E=$((E + 1)); W="$W $1"; echo "    $1 failed"',0AH,'}',0AH
        DB      'c() {',0AH,'echo CC $1 ...',0AH,'echo "== $1.C" >> /_IDE.OUT',0AH
        DB      'CC $1 >> /_IDE.OUT && ASM $1 >> /_IDE.OUT && G=$((G + 1)) || k $1.C',0AH,'}',0AH
        DB      'b() {',0AH,'echo $1 $2 ...',0AH,'echo "== $2.$1" >> /_IDE.OUT',0AH
        DB      '$1 $2 >> /_IDE.OUT && G=$((G + 1)) || k $2.$1',0AH,'}',0AH
        DB      's() { b SC $1; }',0AH,'a() { b ASM $1; }',0AH,0
        LDI     0
        PLO     R8              ; the file; R8.1: 1 one written
        PHI     R8
CA7:    GLO     R8
        STR     R2
        LOAD    RD, NF
        LDN     RD
        SD
        LBDF    CA9
        SEP     R4
        DW      FTENT
        GLO     RD              ; its kind: C SC ASM only, and the one wanted
        ADI     13
        PLO     RC
        GHI     RD
        PHI     RC
        LDN     RC
        PLO     RB
        XRI     K_C
        BZ      CA7C
        XRI     K_C XOR K_SC
        BZ      CA7S
        XRI     K_SC XOR K_ASM
        LBNZ    CA8
        LDI     'a'
        BR      CA7K
CA7C:   LDI     'c'
        BR      CA7K
CA7S:   LDI     's'
CA7K:   STR     RA              ; (written; kept only if RA moves past it)
        GLO     R9
        BZ      CA7W
        STR     R2
        GLO     RB
        XOR
        LBNZ    CA8
CA7W:   INC     RA
        LDI     ' '
        STR     RA
        INC     RA
        GLO     R9              ; (NM2T uses R9.1 only)
        LDI     0
        SEP     R4
        DW      NM2T
        LDI     0AH
        STR     RA
        INC     RA
        LDI     1
        PHI     R8
CA8:    INC     R8
        LBR     CA7
CA9:    GHI     R8
        LBZ     CANONE
        SEP     R4
        DW      SPI
        DB      'echo "Compiled: $G, failed: $E$W',0
        LOAD    RD, NMORE       ; the folder has more than the list holds: said
        LDN     RD
        BZ      CA9A
        SEP     R4
        DW      SPI
        DB      ' (the 96 listed only)',0
CA9A:   SEP     R4
        DW      SPI
        DB      '" >> /_IDE.OUT',0AH,'IDE -r -b $E',0AH,0
        LBR     GOJOB
CABAD:  LOAD    RD, MSGP
        LDI     HIGH(MCABAD)
        STR     RD
        INC     RD
        LDI     LOW(MCABAD)
        STR     RD
        BR      CAMSG
CANONE: LOAD    RD, MSGP
        LDI     HIGH(MCANON)
        STR     RD
        INC     RD
        LDI     LOW(MCANON)
        STR     RD
        LOAD    RD, BIGS
        LDI     0
        STR     RD
        LOAD    RD, BLDF
        LDI     0
        STR     RD
CAMSG:  SEP     R4
        DW      TPIN
        DB      1BH,'[?25l',0
        LBR     SHMSG
CATAB:  DB      'C',0,K_C,'SC',0,K_SC,'CS',0,K_SC,'ASM',0,K_ASM,0
; ---- J: go to the build's mistake - NANO +n file / IDE -r
JUMP:   LOAD    RD, S_ERRL
        LDN     RD
        BZ      NOERR
        LOAD    RA, SB
        SEP     R4
        DW      SPI
        DB      'NANO +',0
        LOAD    RF, S_ERRL
        SEP     R4
        DW      SPUT
        LDI     ' '
        STR     RA
        INC     RA
        LOAD    RF, S_ERRF
        SEP     R4
        DW      SPUT
        LBR     ED2
NOERR:  LOAD    RD, MSGP
        LDI     HIGH(MNOERR)
        STR     RD
        INC     RD
        LDI     LOW(MNOERR)
        STR     RD
        LBR     SHMSG
; ---- O: the build's output - TYPE /_IDE.OUT / IDE -r -k
OUTPUT: LOAD    RA, SB
        SEP     R4
        DW      SPI
        DB      'TYPE /_IDE.OUT',0AH,'IDE -r -k',0AH,0
        LBR     GOJOB
; ---- B: build - MAKE, or by the file's kind; the output to /_IDE.OUT, then IDE -r -b $?
BUILD:  LOAD    RD, BLDF        ; (GOJOB: "building" said)
        LDI     1
        STR     RD
        LOAD    RA, SB
        SEP     R4
        DW      SPI
        DB      'ECHO IDE build > /_IDE.OUT',0AH,0
        LOAD    RD, HASMF       ; a MAKEFILE: MAKE
        LDN     RD
        BZ      BU1
        SEP     R4
        DW      SPI
        DB      'MAKE',0
        BR      BUMK
BU1:    SEP     R4
        DW      CURF
        LBDF    NOFILE
        PLO     R7
        XRI     K_MK            ; X.MK: MAKE -f X.MK
        BNZ     BU2
        SEP     R4
        DW      SPI
        DB      'MAKE -f ',0
        LDI     1
        SEP     R4
        DW      CURNM1
BUMK:   SEP     R4
        DW      SPI
        DB      ' -o /_IDE.OUT >> /_IDE.OUT',0
        LBR     BU9
BU2:    GLO     R7
        XRI     K_C             ; X.C: CC X >> /_IDE.OUT && ASM X >> /_IDE.OUT, each step said first (echo)
        LBNZ    BU3
        SEP     R4
        DW      SPI
        DB      'echo ',0
        SEP     R4
        DW      WCC
        SEP     R4
        DW      SPI
        DB      ' ...',0AH,0
        SEP     R4
        DW      WCC
        SEP     R4
        DW      SPI
        DB      ' >> /_IDE.OUT && echo ASM ',0
        SEP     R4
        DW      CURBASE
        SEP     R4
        DW      SPI
        DB      ' ... && ASM ',0
        SEP     R4
        DW      CURBASE
        LBR     BU8
; WCC: "CC name" (D: "CC -g name") -> RA
WCC:    SEP     R4
        DW      SPI
        DB      'CC ',0
        LOAD    RD, DBGF
        LDN     RD
        LBZ     CURBASE
        SEP     R4
        DW      SPI
        DB      '-g ',0
        LBR     CURBASE
BU3:    GLO     R7
        XRI     K_SC
        BNZ     BU4
        SEP     R4
        DW      SPI
        DB      'echo SC ',0
        SEP     R4
        DW      CURBASE
        SEP     R4
        DW      SPI
        DB      ' ...',0AH,'SC ',0
        LBR     BU7
BU4:    GLO     R7
        XRI     K_ASM
        LBNZ    NOBLD
        SEP     R4
        DW      SPI
        DB      'echo ASM ',0
        SEP     R4
        DW      CURBASE
        SEP     R4
        DW      SPI
        DB      ' ...',0AH,'ASM ',0
BU7:    SEP     R4
        DW      CURBASE
BU8:    SEP     R4
        DW      SPI
        DB      ' >> /_IDE.OUT',0
BU9:    SEP     R4
        DW      SPI
        DB      0AH,'IDE -r -b $?',0
        LOAD    RD, DBGF        ; D: -d [n]
        LDN     RD
        BZ      BU9A
        SEP     R4
        DW      SPI
        DB      ' -d ',0
        LOAD    RF, DLN
        SEP     R4
        DW      SPUT
BU9A:   LDI     0AH
        STR     RA
        INC     RA
        LBR     GOJOB
; ---- Y after a build: the program to /BIN - [RM /BIN/X.PRG] / the parts, if any: for N in 1 2; do RM /LIB/X$N.OVL >
;   NUL; MV X$N.OVL /LIB; done / MV X.PRG /BIN / IDE -r -m      (RB.0: ASKF, 2 = /BIN has one)
MOVEB:  LOAD    RA, SB
        GLO     RB
        XRI     2
        BNZ     MB1
        SEP     R4
        DW      SPI
        DB      'RM ',0
        LOAD    RF, BPTH
        SEP     R4
        DW      SPUT
        LDI     0AH
        STR     RA
        INC     RA
MB1:    LOAD    RD, S_PTS       ; in parts?
        LDN     RD
        LBZ     MB5
        SEP     R4
        DW      SPI
        DB      'for N in',0
        LOAD    RD, S_PTS + 6
        LDI     '1'
        PLO     RC
MB2:    LDN     RD
        BZ      MB3
        LDI     ' '
        STR     RA
        INC     RA
        GLO     RC
        STR     RA
        INC     RA
MB3:    GLO     RD              ; (S_PTS is inside one page)
        ADI     6
        PLO     RD
        INC     RC
        GLO     RC
        XRI     '9' + 1
        BNZ     MB2
        SEP     R4
        DW      SPI
        DB      '; do RM /LIB/',0
        SEP     R4
        DW      BSTEM
        SEP     R4
        DW      SPI
        DB      '$N.OVL > NUL; MV ',0
        SEP     R4
        DW      BSTEM
        SEP     R4
        DW      SPI
        DB      '$N.OVL /LIB; done',0AH,0
MB5:    SEP     R4
        DW      SPI
        DB      'MV ',0
        LOAD    RF, BNAM
        SEP     R4
        DW      SPUT
        SEP     R4
        DW      SPI
        DB      ' /BIN',0AH,'IDE -r -m',0AH,0
        LBR     GOJOB
; BSTEM: BNAM up to its '.' -> RA
BSTEM:  LOAD    RF, BNAM
BST1:   LDA     RF
        XRI     '.'
        LBZ     SP9
        XRI     '.'
        STR     RA
        INC     RA
        BR      BST1
; ASKMV: back from B, and it worked: the question for row 22 (MSGP, ASKF), if the program is a .PRG or .STL in this
;   folder and this is not /BIN.  Back from the move (-m): how it went, on row 22.
ASKMV:  LOAD    RD, MVF
        LDN     RD
        BNZ     AM1
        LOAD    RD, BFL
        LDN     RD
        BZ      AM9
        LOAD    RD, S_BST
        LDN     RD
        XRI     1
        BNZ     AM9
AM1:    LOAD    RF, S_ERRM      ; "Saved NAME.PRG: ..." -> BNAM (a path: not asked)
        LOAD    RD, SSAVED
        SEP     R4
        DW      HEADIS
        BDF     AM9
        LOAD    RA, BNAM
        LDI     13
        PLO     RB
AM2:    LDA     RF
        BZ      AM9
        XRI     ':'
        BZ      AM3
        XRI     ':' XOR '/'
        BZ      AM9
        XRI     '/'
        STR     RA
        INC     RA
        DEC     RB
        GLO     RB
        BNZ     AM2
AM9:    SEP     R5
AM3:    STR     RA              ; (D = 0)
        LOAD    RF, BNAM
        SEP     R4
        DW      AMFIND
        PLO     RB
        LOAD    RD, MVF
        LDN     RD
        LBZ     AM4
        LOAD    RA, MBUF        ; -m: gone from here = moved
        LOAD    RF, BNAM
        SEP     R4
        DW      SPUT
        GLO     RB
        LBZ     AM3A
        SEP     R4
        DW      SPI
        DB      ' could not be moved: it is still in this folder.',0
        LBR     AM8
AM3A:   SEP     R4
        DW      SPI
        DB      ' is in /BIN now: it runs from any folder.',0
        LBR     AM8
AM4:    GLO     RB              ; not here: not asked
        XRI     1
        LBNZ    AM9
        LOAD    RD, N11 + 8     ; a .PRG or a .STL
        LDN     RD
        XRI     'P'
        BZ      AM5
        XRI     'P' XOR 'S'
        LBNZ    AM9
AM5:    LOAD    RA, BPTH
        SEP     R4
        DW      SPI
        DB      '/BIN/',0
        LOAD    RF, BNAM
        SEP     R4
        DW      SPUT
        LDI     0
        STR     RA
        LOAD    RD, S_PTS       ; in parts: /LIB must be there for them
        LDN     RD
        BZ      AM6
        LOAD    RF, SLIBX
        LOAD    RD, N11
        SEP     R4
        DW      K_PARSE
        LBDF    AM9
AM6:    LOAD    RF, BPTH
        SEP     R4
        DW      AMFIND
        PLO     RB
        XRI     0FFH            ; no /BIN
        LBZ     AM9
        LOAD    RD, KS_WDIR     ; this folder is /BIN
        LOAD    RC, KS_CWD
        LDA     RD
        STR     R2
        LDA     RC
        XOR
        BNZ     AM7
        LDN     RD
        STR     R2
        LDN     RC
        XOR
        LBZ     AM9
AM7:    LOAD    RA, MBUF
        GLO     RB
        LBZ     AM7N
        XRI     1
        LBNZ    AM7P
        SEP     R4              ; there: replace it?
        DW      SPI
        DB      '/BIN has a ',0
        LOAD    RF, BNAM
        SEP     R4
        DW      SPUT
        SEP     R4
        DW      SPI
        DB      ' already. Replace it with this one? (Y/N)',0
        LDI     2
        LBR     AM7A
AM7P:   SEP     R4              ; there, and protected (or a folder): not asked, said
        DW      SPI
        DB      '/BIN has a ',0
        LOAD    RF, BNAM
        SEP     R4
        DW      SPUT
        SEP     R4
        DW      SPI
        DB      ' already, and it is protected: this one stays here.',0
        BR      AM8
AM7N:   SEP     R4
        DW      SPI
        DB      'Move ',0
        LOAD    RF, BNAM
        SEP     R4
        DW      SPUT
        SEP     R4
        DW      SPI
        DB      ' to /BIN, to run it from any folder? (Y/N)',0
        LDI     1
AM7A:   PLO     RC
        LOAD    RD, ASKF
        GLO     RC
        STR     RD
AM8:    LDI     0
        STR     RA
        LOAD    RD, MSGP
        LDI     HIGH(MBUF)
        STR     RD
        INC     RD
        LDI     LOW(MBUF)
        STR     RD
        SEP     R5
; AMFIND: RF -> a name or path: D = 0 not there, 1 a file, 2 protected or a folder, $FF no such folder (WDIR: its folder)
AMFIND: LOAD    RD, N11
        SEP     R4
        DW      K_PARSE
        LDI     0FFH
        BDF     AF9
        LOAD    RD, N11
        SEP     R4
        DW      KS_FINDN
        LDI     0
        BDF     AF9
        LOAD    RD, KS_DATTR
        LDN     RD
        ANI     11H
        BZ      AF1
        LDI     2
        SEP     R5
AF1:    LDI     1
AF9:    SEP     R5
; ---- D: debug - the line to stop at asked; a build with CC -g (a MAKEFILE: MAKE, as its lines say), then
;   IDE -r -b $? -d n: if it worked, IDE starts DBG -i [-b n] name (DBG ends with IDE -r -k)
DEBUG:  LOAD    RD, HASMF
        LDN     RD
        LBNZ    DB1
        SEP     R4
        DW      CURF
        LBDF    NOFILE
        PLO     R7
        XRI     K_C
        BZ      DB1
        GLO     R7
        XRI     K_ASM
        BZ      DB1
        GLO     R7
        XRI     K_MK
        BZ      DB1
        LOAD    RD, MSGP
        LDI     HIGH(MNODBG)
        STR     RD
        INC     RD
        LDI     LOW(MNODBG)
        STR     RD
        LBR     SHMSG
DB1:    SEP     R4
        DW      TPIN
        DB      1BH,'[22;1H',1BH,'[K',1BH,'[?25h','Debug: stop at line (Enter: main(); Esc: no): ',0
        LOAD    RA, DLN
        LDI     0
        PLO     RB
DB2:    SEP     R4
        DW      GETK
        PLO     RC
        XRI     1BH
        LBZ     NWNO
        GLO     RC
        XRI     0DH
        BZ      DB5
        GLO     RC
        XRI     08H
        BZ      DB3
        GLO     RC
        XRI     7FH
        BZ      DB3
        GLO     RC              ; a digit: kept (5 at most)
        SMI     '0'
        BNF     DB2
        SMI     10
        BDF     DB2
        GLO     RB
        XRI     5
        BZ      DB2
        GLO     RC
        STR     RA
        INC     RA
        INC     RB
        GLO     RC
        SEP     R4
        DW      TXB
        BR      DB2
DB3:    GLO     RB              ; Backspace
        BZ      DB2
        DEC     RA
        DEC     RB
        SEP     R4
        DW      TPIN
        DB      08H,' ',08H,0
        BR      DB2
DB5:    LDI     0
        STR     RA
        LOAD    RD, DBGF
        LDI     1
        STR     RD
        LBR     BUILD
; DBGGO: (IDE -r -d, the build worked) DBG -i [-b n] name - IDE.CFG's RUN= (a program and its words), else the
;   file chosen - run at once, not in a script (DBG cannot be: SH's buffers are where it lives)
DBGGO:  LOAD    RA, SB
        SEP     R4
        DW      SPI
        DB      'DBG -i ',0
        LOAD    RD, DLN
        LDN     RD
        BZ      DG1
        SEP     R4
        DW      SPI
        DB      '-b ',0
        LOAD    RF, DLN
        SEP     R4
        DW      SPUT
        LDI     ' '
        STR     RA
        INC     RA
DG1:    LOAD    RD, RUNC
        LDN     RD
        LBZ     DG2
        LOAD    RF, RUNC
        SEP     R4
        DW      SPUT
        LBR     DG3
DG2:    SEP     R4
        DW      CURF
        LBDF    DRAW
        SEP     R4
        DW      CURBASE
DG3:    LDI     0
        STR     RA
        LOAD    RF, SDATN       ; the state (the build worked) kept for IDE -r -k
        LOAD    RA, ST
        LOAD    RC, STSZ
        SEP     R4
        DW      SAVEH
        LBDF    JOBERR
        LOAD    RD, K_SHHOOK    ; (IDE -r's script ends here)
        LDI     0
        STR     RD
        LOAD    RF, SB
        LOAD    RD, KS_LINE
DG4:    LDA     RF
        STR     RD
        INC     RD
        BNZ     DG4
        SEP     R4
        DW      TPIN
        DB      1BH,'[0m',1BH,'[2J',1BH,'[1;1H',1BH,'[?25h',0
        LBR     K_EXEC
NOBLD:  LOAD    RD, MSGP
        LDI     HIGH(MNOBLD)
        STR     RD
        INC     RD
        LDI     LOW(MNOBLD)
        STR     RD
        BR      SHMSG
; ---- R: run - IDE.CFG's RUN=, else by the file's kind; then IDE -r -k
RUN:    LOAD    RA, SB
        LOAD    RD, RUNC
        LDN     RD
        BZ      RU1
        LOAD    RF, RUNC
        SEP     R4
        DW      SPUT
        BR      RU9
RU1:    SEP     R4
        DW      CURF
        LBDF    NOFILE
        PLO     R7
        XRI     K_BAS           ; X.BAS: RCBASIC (it has no name to take: LOAD "X.BAS" there)
        BNZ     RU2
        SEP     R4
        DW      SPI
        DB      'echo ',27H,'Rc/Basic: LOAD ',22H,0
        LDI     1
        SEP     R4
        DW      CURNM1
        SEP     R4
        DW      SPI
        DB      22H,' then RUN',27H,0AH,'RCBASIC',0
        BR      RU9
RU2:    GLO     R7
        XRI     K_H
        BZ      NORUN
        GLO     R7
        XRI     K_MKF
        BZ      NORUN
        SEP     R4              ; X.C X.ASM X.SC X.MK: X (its .PRG or .STL)
        DW      CURBASE
RU9:    SEP     R4
        DW      SPI
        DB      0AH,'IDE -r -k',0AH,0
        LBR     GOJOB
NORUN:  LOAD    RD, MSGP
        LDI     HIGH(MNORUN)
        STR     RD
        INC     RD
        LDI     LOW(MNORUN)
        STR     RD
SHMSG:  SEP     R4
        DW      DRMSG
        LBR     LOOP

; ---- F: lay out the file (CFMT -w name), then IDE -r -k (what CFMT said, read)
LAYOUT: SEP     R4
        DW      CURF
        LBDF    NOFILE
        PLO     R7
        SEP     R4
        DW      ISC
        LBDF    NOLAY
        LOAD    RA, SB
        SEP     R4
        DW      SPI
        DB      'CFMT -w ',0
        SEP     R4
        DW      CURNM
        SEP     R4
        DW      SPI
        DB      0AH,'IDE -r -k',0AH,0
        LBR     GOJOB
NOLAY:  LOAD    RD, MSGP
        LDI     HIGH(MNOLAY)
        STR     RD
        INC     RD
        LDI     LOW(MNOLAY)
        STR     RD
        LBR     SHMSG
; ISC: R7.0 = a kind: DF = 0 if it is .C .SC or .H
ISC:    GLO     R7
        XRI     K_C
        BZ      IS0
        GLO     R7
        XRI     K_SC
        BZ      IS0
        GLO     R7
        XRI     K_H
        BZ      IS0
        LDI     1
        SHR
        SEP     R5
IS0:    ADI     0
        SEP     R5

; ---- T: the file's functions (a line starting void, u16, int or u8, with a '(' and no ';' at its end): one
;   chosen, Enter: NANO +line name; Esc: back
FUNCS:  LOAD    RD, GMODE
        LDI     0
        STR     RD
        SEP     R4
        DW      CURF
        LBDF    NOFILE
        PLO     R7
        SEP     R4
        DW      ISC
        BDF     NOLAY
        LOAD    RD, NFN
        LDI     0
        STR     RD
        LOAD    RD, FCUR
        LDI     0
        STR     RD
        LOAD    RD, LNT         ; line 00000
        LDI     5
        PLO     RC
FU0:    LDI     '0'
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        BNZ     FU0
        LDI     0
        STR     RD
        LOAD    RD, KS_CWD      ; the file, in this folder
        LOAD    RC, KS_WDIR
        LDA     RD
        STR     RC
        INC     RC
        LDN     RD
        STR     RC
        LOAD    RD, S_CUR
        LDN     RD
        PLO     R8
        SEP     R4
        DW      FTENT
        SEP     R4
        DW      KS_FINDN
        LBDF    FUNONE
        SEP     R4
        DW      KS_FOPEN
        LOAD    RD, SREM
        LDI     0
        STR     RD
        INC     RD
        STR     RD
FU1:    SEP     R4
        DW      RDLINE
        LBDF    FU9
        LOAD    RD, LNT + 4     ; the line's number + 1
FU2:    LDN     RD
        XRI     '9'
        BNZ     FU3
        LDI     '0'
        STR     RD
        DEC     RD
        BR      FU2
FU3:    LDN     RD
        ADI     1
        STR     RD
        LOAD    RD, NFN         ; full: no more
        LDN     RD
        XRI     OTMAX
        LBZ     FU9
        LOAD    RC, FNWD        ; it starts with one of the words?
FU4:    LDN     RC
        BZ      FU1
        LOAD    RD, LB
FU5:    LDA     RC
        LBZ     FU6             ; the word matched
        STR     R2
        LDA     RD
        XOR
        BZ      FU5
FU5A:   LDA     RC              ; not this one: the next
        BNZ     FU5A
        LBR     FU4
FU6:    LDA     RD              ; a '(' in it, and not ';' last
        LBZ     FU1
        XRI     '('
        LBNZ    FU6
        LOAD    RD, LBN
        LDN     RD
        SMI     1               ; (LB is page-aligned: its last byte, LB + LBN - 1)
        PLO     RD
        LDI     HIGH(LB)
        PHI     RD
        LDN     RD
        XRI     ';'
        LBZ     FU1
        LOAD    RD, NFN         ; kept: its number, its text (33 at most)
        LDN     RD
        PLO     R8
        ADI     1
        STR     RD
        SEP     R4
        DW      OTENT
        LOAD    RF, LNT
        LDI     6
        PLO     RC
FU7:    LDA     RF
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        BNZ     FU7
        LOAD    RF, LB
        LDI     33
        PLO     RC
FU8:    LDA     RF
        STR     RD
        LBZ     FU1
        INC     RD
        DEC     RC
        GLO     RC
        BNZ     FU8
        LDI     0
        STR     RD
        LBR     FU1
FU9:    LOAD    RD, NFN
        LDN     RD
        LBZ     FUNONE
; the list drawn; the keys
FUDRAW: SEP     R4
        DW      TPIN
        DB      1BH,'[0m',1BH,'[?25l',1BH,'[2J',1BH,'[1;1H',1BH,'[7m',' IDE  the ',0
        LOAD    RD, GMODE
        LDN     RD
        BNZ     FUDG
        SEP     R4
        DW      TPIN
        DB      'functions in ',0
        LOAD    RA, TB
        SEP     R4
        DW      CURNM
        LDI     0
        STR     RA
        LOAD    R8, TB
        SEP     R4
        DW      TSTR
        BR      FUDH
FUDG:   SEP     R4              ; G: the folder (the root: /)
        DW      TPIN
        DB      'folders in ',0
        SEP     R4
        DW      KS_WHERE
        GHI     RF
        PHI     R8
        GLO     RF
        PLO     R8
        LDN     R8
        BNZ     FUDG1
        LDI     '/'
        SEP     R4
        DW      TXB
FUDG1:  SEP     R4
        DW      TSTR
FUDH:   SEP     R4
        DW      TPIN
        DB      ' ',1BH,'[0m',1BH,'[24;1H',1BH,'[7mEnter',1BH,'[0m ',0
        LOAD    RD, GMODE
        LDN     RD
        LBNZ    FUDH2
        SEP     R4
        DW      TPIN
        DB      'NANO on its line',0
        LBR     FUDH3
FUDH2:  SEP     R4
        DW      TPIN
        DB      'go there',0
FUDH3:  SEP     R4
        DW      TPIN
        DB      '  ',1BH,'[7mUp Down',1BH,'[0m Choose  ',1BH,'[7mEsc',1BH,'[0m Back',0
        LDI     0
        PLO     R8
FUD1:   SEP     R4
        DW      FUROW
        INC     R8
        GLO     R8
        STR     R2
        LOAD    RD, NFN
        LDN     RD
        XOR
        BNZ     FUD1
FUK:    SEP     R4
        DW      RKEY
        PLO     RC
        XRI     1BH
        LBZ     DRAW
        GLO     RC
        XRI     11H
        LBZ     QUIT
        GLO     RC
        XRI     0DH
        LBZ     FUGO
        LOAD    RD, FCUR
        LDN     RD
        PLO     R8
        GLO     RC
        XRI     KUP
        BZ      FUUP
        GLO     RC
        XRI     10H
        BZ      FUUP
        GLO     RC
        XRI     KDN
        BZ      FUDN
        GLO     RC
        XRI     0EH
        LBNZ    FUK
FUDN:   GLO     R8
        ADI     1
        STR     R2
        LOAD    RD, NFN
        LDN     RD
        XOR
        LBZ     FUK
        LDN     R2
        BR      FUMV
FUUP:   GLO     R8
        LBZ     FUK
        SMI     1
FUMV:   PLO     RC              ; (LOAD uses D: the new one in RC.0)
        LOAD    RD, FCUR
        GLO     RC
        STR     RD
        SEP     R4              ; the old row, then the new
        DW      FUROW
        LOAD    RD, FCUR
        LDN     RD
        PLO     R8
        SEP     R4
        DW      FUROW
        LBR     FUK
FUGO:   LOAD    RD, GMODE
        LDN     RD
        LBNZ    GFGO
        LOAD    RA, SB          ; NANO +n name / IDE -r
        SEP     R4
        DW      SPI
        DB      'NANO +',0
        LOAD    RD, FCUR
        LDN     RD
        PLO     R8
        SEP     R4
        DW      OTENT
        GHI     RD
        PHI     RF
        GLO     RD
        PLO     RF
FUG1:   LDN     RF              ; (its leading 0s left out)
        XRI     '0'
        BNZ     FUG2
        INC     RF
        BR      FUG1
FUG2:   SEP     R4
        DW      SPUT
        LDI     ' '
        STR     RA
        INC     RA
        SEP     R4
        DW      CURNM
        LBR     ED2
; ---- G: the folders here (with / and .., not at the root) in T's chooser; Enter: CD there, then IDE -r
GFOLD:  LOAD    RD, GMODE
        LDI     1
        STR     RD
        LOAD    RD, NFN
        LDI     0
        STR     RD
        LOAD    RD, FCUR
        LDI     0
        STR     RD
        SEP     R4              ; (before DOPEN: it walks the folders itself)
        DW      KS_WHERE
        LDN     RF
        BZ      GF1
        LOAD    RF, SROOT
        SEP     R4
        DW      GADD
        LOAD    RF, SUP
        SEP     R4
        DW      GADD
GF1:    LOAD    RD, KS_CWD
        LOAD    RC, KS_WDIR
        LDA     RD
        STR     RC
        INC     RC
        LDN     RD
        STR     RC
        LOAD    RD, KS_PAT
        LDI     11
        PLO     RC
GF2:    LDI     '?'
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        BNZ     GF2
        SEP     R4
        DW      KS_DOPEN
GF3:    SEP     R4
        DW      KS_DNEXT
        LBDF    GF9
        LOAD    RD, KS_DATTR    ; a folder, not hidden or system; not . or ..
        LDN     RD
        ANI     16H
        XRI     10H
        BNZ     GF3
        LDN     RF
        XRI     '.'
        BZ      GF3
        GHI     RF
        PHI     RD
        GLO     RF
        PLO     RD
        LOAD    RA, TB
        LDI     1
        SEP     R4
        DW      NM2T
        LDI     0
        STR     RA
        LOAD    RF, TB
        SEP     R4
        DW      GADD
        LBR     GF3
GF9:    LOAD    RD, NFN
        LDN     RD
        LBNZ    FUDRAW
        LOAD    RD, MSGP
        LDI     HIGH(MNODIR)
        STR     RD
        INC     RD
        LDI     LOW(MNODIR)
        STR     RD
        LBR     DRAW
; GFGO: CD to the folder chosen, then IDE -r there - nothing of this folder's kept (no file, no build)
GFGO:   LOAD    RD, ST
        LDI     STSZ - 1        ; (the order kept)
        PLO     RC
GFG1:   LDI     0
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        BNZ     GFG1
        LOAD    RD, NF
        LDI     0
        STR     RD
        LOAD    RA, SB
        SEP     R4
        DW      SPI
        DB      'CD ',0
        LOAD    RD, FCUR
        LDN     RD
        PLO     R8
        SEP     R4
        DW      OTENT
        GLO     RD
        ADI     6
        PLO     RF
        GHI     RD
        ADCI    0
        PHI     RF
        SEP     R4
        DW      SPUT
        SEP     R4
        DW      SPI
        DB      0AH,'IDE -r',0AH,0
        LBR     GOJOB
; GADD: RF -> a name (0 after it) -> a new chooser row (full: left out)
GADD:   LOAD    RD, NFN
        LDN     RD
        PLO     R8
        XRI     OTMAX
        LBZ     GA9
        GLO     R8
        ADI     1
        STR     RD
        SEP     R4
        DW      OTENT           ; its number: 5 spaces (FUROW prints it, then the name)
        LDI     5
        PLO     RC
GA0:    LDI     ' '
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        BNZ     GA0
        STR     RD
        INC     RD
        LDI     13
        PLO     RC
GA1:    LDA     RF
        STR     RD
        BZ      GA9
        INC     RD
        DEC     RC
        GLO     RC
        BNZ     GA1
        LDI     0
        STR     RD
GA9:    SEP     R5
FUNONE: LOAD    RD, MSGP
        LDI     HIGH(MNOFN)
        STR     RD
        INC     RD
        LDI     LOW(MNOFN)
        STR     RD
        LBR     DRAW
; FUROW: function R8.0's row (3 on): "  line  text", the chosen one reversed (R8 kept)
FUROW:  GLO     R8
        ADI     3
        PHI     R9
        LDI     1
        PLO     R9
        GHI     R8
        STXD
        GLO     R8
        STXD
        SEP     R4
        DW      GOTO
        IRX
        LDXA
        PLO     R8
        LDX
        PHI     R8
        LOAD    RD, FCUR
        LDN     RD
        STR     R2
        GLO     R8
        XOR
        BNZ     FR1
        SEP     R4
        DW      TPIN
        DB      1BH,'[7m',0
FR1:    GHI     R8
        STXD
        GLO     R8
        STXD
        SEP     R4
        DW      OTENT
        GHI     RD
        PHI     R8
        GLO     RD
        PLO     R8
        SEP     R4
        DW      TPIN
        DB      '  ',0
        LDI     4               ; the number, 5 wide (0s as spaces)
        PLO     RB
FR2:    LDN     R8
        XRI     '0'
        BNZ     FR3
        INC     R8
        LDI     ' '
        SEP     R4
        DW      TXB
        DEC     RB
        GLO     RB
        BNZ     FR2
FR3:    SEP     R4
        DW      TSTR
        SEP     R4
        DW      TPIN
        DB      '  ',0
        SEP     R4
        DW      TSTR
        SEP     R4
        DW      TPIN
        DB      '  ',1BH,'[0m',0
        IRX
        LDXA
        PLO     R8
        LDX
        PHI     R8
        SEP     R5
; OTENT: R8.0 = a function's number -> RD = its entry in OT (40 each: 32 + 8)
OTENT:  GLO     R8
        SHL
        SHL
        SHL
        PLO     RD              ; x 8
        GLO     R8
        SHL
        SHL
        SHL
        SHL
        SHL                     ; x 32's low byte
        STR     R2
        GLO     RD
        ADD
        PLO     RD
        LDI     0               ; its carry
        ADCI    0
        PHI     RD
        GLO     R8              ; x 32's high byte: R8.0 / 8
        SHR
        SHR
        SHR
        STR     R2
        GHI     RD
        ADD
        ADI     HIGH(OT)
        PHI     RD
OE9:    SEP     R5

; ---- GOJOB: the script (SB to RA) -> /_IDE.SH, the state -> /_IDE.DAT, both hidden; then SH /_IDE
GOJOB:  LDI     0
        STR     RA
        GLO     RA              ; RC = the script's bytes (SB and BB are page-aligned)
        PLO     RC
        GHI     RA
        PHI     RC
        LOAD    RA, SB
        LOAD    RD, BIGS
        LDN     RD
        BZ      GJ00
        LOAD    RA, BB
GJ00:   GHI     RA
        STR     R2
        GHI     RC
        SM
        PHI     RC
        LOAD    RF, SSHN
        SEP     R4
        DW      SAVEH
        LBDF    JOBERR
        LOAD    RD, S_MAG
        LDI     'I'
        STR     RD
        INC     RD
        LDI     'D'
        STR     RD
        SEP     R4              ; the chosen file's name, kept
        DW      CURF
        LBDF    GJ1
        SEP     R4
        DW      FTENT
        LOAD    RC, S_CNM
        LDI     11
        PLO     RB
GJ0:    LDA     RD
        STR     RC
        INC     RC
        DEC     RB
        GLO     RB
        BNZ     GJ0
GJ1:    LOAD    RD, BLDF        ; a build: its start, from the clock (none: no time shown)
        LDN     RD
        LBZ     GJ1B
        LOAD    RD, S_TV
        LDI     0
        STR     RD
        SEP     R4
        DW      RTCGET
        BDF     GJ1B
        LOAD    RF, SEC
        LOAD    RD, S_T0
        LDA     RF
        STR     RD
        INC     RD
        LDA     RF
        STR     RD
        INC     RD
        LDA     RF
        STR     RD
        INC     RD
        LDI     1
        STR     RD              ; (S_TV)
GJ1B:   LOAD    RF, SDATN
        LOAD    RA, ST
        LOAD    RC, STSZ
        SEP     R4
        DW      SAVEH
        LBDF    JOBERR
        LOAD    RD, RES         ; IDE -r (its script's last line): that script ends here
        LDN     RD
        BZ      GJ2
        LOAD    RD, K_SHHOOK
        LDI     0
        STR     RD
GJ2:    LOAD    RF, SRUN        ; LINE = SH /_IDE; the screen cleared, the cursor shown; run
        LOAD    RD, KS_LINE
GJ3:    LDA     RF
        STR     RD
        INC     RD
        BNZ     GJ3
        SEP     R4
        DW      TPIN
        DB      1BH,'[0m',1BH,'[2J',1BH,'[1;1H',1BH,'[?25h',0
        LOAD    RD, BLDF        ; a build: said, as it can take minutes
        LDN     RD
        BZ      GJ5
        SEP     R4
        DW      TPIN
        DB      'IDE: building - the output goes to /_IDE.OUT (O shows it) ...',0DH,0AH,0
GJ5:    LBR     K_EXEC
JOBERR: LOAD    RD, MSGP
        LDI     HIGH(MJOBE)
        STR     RD
        INC     RD
        LDI     LOW(MJOBE)
        STR     RD
        LBR     SHMSG

; ==== the files
; LIST: the files in this folder with a kind IDE knows -> FT, NF; HASMF
LIST:   LOAD    RD, KS_CWD
        LOAD    RC, KS_WDIR
        LDA     RD
        STR     RC
        INC     RC
        LDN     RD
        STR     RC
        LOAD    RD, KS_PAT
        LDI     11
        PLO     RC
LI0:    LDI     '?'
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        BNZ     LI0
        SEP     R4
        DW      KS_DOPEN
LI1:    SEP     R4
        DW      KS_DNEXT
        LBDF    LI9
        LOAD    RD, KS_DATTR    ; folders: not listed
        LDN     RD
        ANI     10H
        LBNZ    LI1
        SEP     R4              ; RF -> the entry: its kind (0: not one IDE lists)
        DW      KINDOF
        LBZ     LI1
        PLO     R9
        LOAD    RD, NF          ; full: no more (but said: row 21) - only the file chosen (NANO's save can move it to
        LDN     RD              ;   the folder's end), in the last one's place
        XRI     FTMAX
        BNZ     LI1A
        LOAD    RD, NMORE
        LDI     1
        STR     RD
        GHI     RF
        PHI     RA
        GLO     RF
        PLO     RA
        LOAD    RD, S_CNM
        LDI     11
        PLO     RB
LI1B:   LDA     RA
        STR     R2
        LDA     RD
        XOR
        LBNZ    LI1
        DEC     RB
        GLO     RB
        BNZ     LI1B
        LOAD    RD, NF
        LDI     FTMAX - 1
        STR     RD
LI1A:   GLO     R9
        PLO     R9
        XRI     K_MKF
        BNZ     LI2
        LOAD    RD, HASMF
        LDI     1
        STR     RD
LI2:    LOAD    RD, NF
        LDN     RD
        PLO     R8
        SEP     R4
        DW      FTENT           ; RD -> its place
        LDI     11
        PLO     RC
LI3:    LDA     RF
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        BNZ     LI3
        LOAD    RF, KS_DSIZE    ; the size (big-endian): over 65,535 shown as 65,535
        LDA     RF
        BNZ     LI4
        LDA     RF
        BNZ     LI4
        LDA     RF
        STR     RD
        INC     RD
        LDN     RF
        STR     RD
        BR      LI5
LI4:    LDI     0FFH
        STR     RD
        INC     RD
        STR     RD
LI5:    INC     RD
        GLO     R9
        STR     RD
        SEP     R4              ; its date and time -> FD (R8.0 = NF still)
        DW      FDENT
        LOAD    RF, KS_DDATE
        LDA     RF
        STR     RC
        INC     RC
        LDN     RF
        STR     RC
        INC     RC
        LOAD    RF, KS_DTIME
        LDA     RF
        STR     RC
        INC     RC
        LDN     RF
        STR     RC
        LOAD    RD, NF
        LDN     RD
        ADI     1
        STR     RD
        LBR     LI1
LI9:    SEP     R4
        DW      HIDA
        LBR     SORTF
; HIDA: a .ASM with a .C of the same name here is CC's output: left out of the list (FT, NF)
HIDA:   LDI     0
        PLO     R8              ; R8.0: i
HA1:    GLO     R8
        STR     R2
        LOAD    RD, NF
        LDN     RD
        SD
        LBDF    HA9             ; i >= NF: done
        SEP     R4
        DW      FTENT
        GHI     RD
        PHI     RF              ; RF -> entry i
        PHI     RA
        GLO     RD
        PLO     RF
        ADI     13
        PLO     RA
        LDN     RA
        XRI     K_ASM
        LBNZ    HA8
        LDI     0
        PLO     R9              ; R9.0: j
HA2:    GLO     R9
        STR     R2
        LOAD    RD, NF
        LDN     RD
        SD
        LBDF    HA8             ; no .C for it
        GLO     R8
        PHI     R9
        GLO     R9
        PLO     R8
        SEP     R4
        DW      FTENT           ; RD -> entry j
        GHI     R9
        PLO     R8
        GHI     RD
        PHI     RA
        GLO     RD
        ADI     13
        PLO     RA
        LDN     RA
        XRI     K_C
        LBNZ    HA4
        GHI     RF
        PHI     RA
        GLO     RF
        PLO     RA
        LDI     8
        PLO     RC
HA3:    LDA     RA
        STR     R2
        LDA     RD
        XOR
        BNZ     HA4
        DEC     RC
        GLO     RC
        LBNZ    HA3
        GLO     RF              ; the same name: the entries after i moved down one
        ADI     FTSZ
        PLO     RA
        GHI     RF
        ADCI    0
        PHI     RA
HA5:    LDA     RA
        STR     RF
        INC     RF
        GHI     RA
        XRI     HIGH(FT + FTMAX * FTSZ)
        BNZ     HA5
        SEP     R4              ; and its date: the ones after it down one
        DW      FDENT
HA6:    LDA     RD
        STR     RC
        INC     RC
        GLO     RD
        XRI     LOW(FD + FTMAX * 4)
        BNZ     HA6
        GHI     RD
        XRI     HIGH(FD + FTMAX * 4)
        BNZ     HA6
        LOAD    RD, NF
        LDN     RD
        SMI     1
        STR     RD
        LBR     HA1             ; i again: the next one is there now
HA4:    INC     R9
        LBR     HA2
HA8:    INC     R8
        LBR     HA1
HA9:    SEP     R5
; SORTF: FT (and FD) in order - a MAKEFILE first, then by name (S_ORD 0) or newest first (1, then by name).
;   An insertion sort of swaps of neighbours.
SORTF:  LOAD    RD, NF
        LDN     RD
        SMI     2
        BNF     SO9
        LDI     1
        PHI     R8              ; R8.1: i
SO1:    LOAD    RD, NF
        GHI     R8
        STR     R2
        LDN     RD
        SM
        BZ      SO9             ; i = NF: done
        GHI     R8
        PLO     R8              ; R8.0: j
SO2:    GLO     R8
        BZ      SO8
        DEC     R8              ; j - 1 (R8.0 > 0: R8.1 kept)
        SEP     R4
        DW      SGT
        BNF     SO8             ; j - 1 before j: in order
        SEP     R4
        DW      SSWAP
        BR      SO2
SO8:    GHI     R8
        ADI     1
        PHI     R8
        BR      SO1
SO9:    SEP     R5
; SGT: R8.0 = x -> DF = 1: file x goes after file x + 1. R8 kept.
SGT:    SEP     R4
        DW      FTENT
        SEP     R4
        DW      FTPAIR          ; RF -> x, RA -> x + 1
        GLO     RF
        ADI     13
        PLO     RC
        GHI     RF
        PHI     RC
        LDN     RC
        PLO     RB              ; RB.0: x's kind
        GLO     RA
        ADI     13
        PLO     RC
        GHI     RA
        PHI     RC
        LDN     RC
        PHI     RB              ; RB.1: x + 1's
        GLO     RB
        XRI     K_MKF
        BZ      SG0             ; a MAKEFILE first
        GHI     RB
        XRI     K_MKF
        BZ      SG1
        LOAD    RD, S_ORD
        LDN     RD
        BZ      SGN
        SEP     R4              ; newest first: the dates (an older one after)
        DW      FDENT
        LDI     4
        PLO     RB
SGD:    LDA     RC
        STR     R2
        LDA     RD
        SM                      ; x + 1's - x's: DF = 1 (x + 1 newer) when it differs
        BNZ     SGR
        DEC     RB
        GLO     RB
        BNZ     SGD
SGN:    LDI     11              ; by name
        PLO     RB
SGM:    LDA     RF
        STR     R2
        LDA     RA
        SD                      ; x's - x + 1's: DF = 1 (x after) when it differs
        BNZ     SGR
        DEC     RB
        GLO     RB
        BNZ     SGM
SG0:    LDI     0
        SHR
        SEP     R5
SG1:    LDI     1
        SHR
SGR:    SEP     R5
; SSWAP: R8.0 = x: files x and x + 1 change places (FT and FD). R8 kept.
SSWAP:  SEP     R4
        DW      FTENT
        SEP     R4
        DW      FTPAIR
        LDI     FTSZ
        PLO     RB
SW1:    LDN     RF
        PLO     RC
        LDN     RA
        STR     RF
        GLO     RC
        STR     RA
        INC     RF
        INC     RA
        DEC     RB
        GLO     RB
        BNZ     SW1
        SEP     R4
        DW      FDENT
        LDI     4
        PLO     RB
SW2:    LDN     RC
        PLO     RA
        LDN     RD
        STR     RC
        GLO     RA
        STR     RD
        INC     RC
        INC     RD
        DEC     RB
        GLO     RB
        LBNZ    SW2
        SEP     R5
; FDENT: R8.0 = a file's number -> RC = its date in FD, RD = the next one's
FDENT:  GLO     R8              ; (FD is page-aligned)
        SHL
        PLO     RC
        LDI     0
        SHLC
        PHI     RC              ; x 2 ...
        GLO     RC
        SHL
        PLO     RC
        GHI     RC
        SHLC
        ADI     HIGH(FD)
        PHI     RC              ; ... x 4
        GLO     RC
        ADI     4
        PLO     RD
        GHI     RC
        ADCI    0
        PHI     RD
        SEP     R5
; FTPAIR: RD -> an entry: RF = it, RA = the next one (FTSZ on: it can be in the next page)
FTPAIR: GLO     RD
        PLO     RF
        ADI     FTSZ
        PLO     RA
        GHI     RD
        PHI     RF
        ADCI    0
        PHI     RA
        SEP     R5
; FINDN: the file named in N11 (11 bytes) -> S_CUR (not there: S_CUR as it was)
FINDN:  LDI     0
        PLO     R8
FN1:    GLO     R8
        STR     R2
        LOAD    RD, NF
        LDN     RD
        SD
        BDF     FN9
        SEP     R4
        DW      FTENT
        LOAD    RC, N11
        LDI     11
        PLO     RB
FN2:    LDA     RD
        STR     R2
        LDA     RC
        XOR
        BNZ     FN3
        DEC     RB
        GLO     RB
        BNZ     FN2
        LOAD    RD, S_CUR
        GLO     R8
        STR     RD
FN9:    SEP     R5
FN3:    INC     R8
        BR      FN1
; KINDOF: RF -> an entry's 11-byte name -> D = its kind (Z: none). RF kept.
KINDOF: GHI     RF
        PHI     RA
        GLO     RF
        PLO     RA
        LOAD    RC, MFNM        ; MAKEFILE
        LDI     11
        PLO     RB
KO1:    LDA     RA
        STR     R2
        LDA     RC
        XOR
        BNZ     KO3
        DEC     RB
        GLO     RB
        BNZ     KO1
        LDI     K_MKF
        SEP     R5
KO3:    LOAD    RC, EXTT        ; its extension against EXTT: [3 bytes, its kind] each
KO4:    LDN     RC
        LBZ     KO9
        GLO     RF
        ADI     8
        PLO     RA
        GHI     RF
        ADCI    0
        PHI     RA
        LDI     3
        PHI     RB
        LDI     0
        PLO     RB              ; RB.0: 1 a byte differs
KO5:    LDA     RA
        STR     R2
        LDA     RC
        XOR
        BZ      KO6
        LDI     1
        PLO     RB
KO6:    GHI     RB
        SMI     1
        PHI     RB
        LBNZ    KO5
        LDA     RC              ; its kind
        PHI     RB
        GLO     RB
        LBNZ    KO4
        GHI     RB
        SEP     R5
KO9:    LDI     0
        SEP     R5
; FTENT: R8.0 = a file's number -> RD = its entry in FT
FTENT:  GLO     R8
        SHL
        SHL
        SHL
        SHL
        PLO     RD
        GLO     R8
        SHR
        SHR
        SHR
        SHR
        ADI     HIGH(FT)
        PHI     RD
        SEP     R5
; CURF: the file chosen: DF = 1 none; else DF = 0, D = its kind, R8.0 = its number
CURF:   LOAD    RD, NF
        LDN     RD
        BZ      CF9
        LOAD    RD, S_CUR
        LDN     RD
        PLO     R8
        SEP     R4
        DW      FTENT
        GLO     RD
        ADI     13
        PLO     RD
        LDN     RD
        PLO     RC
        LDI     0
        SHR
        GLO     RC
        SEP     R5
CF9:    LDI     1
        SHR
        SEP     R5
; CURNM: the chosen file's name (NAME.EXT) to RA.  CURBASE: its name alone (NAME).  CURNM1: D = 1 / 0 as those.
CURNM:  LDI     1
        BR      CURNM1
CURBASE: LDI    0
CURNM1: PHI     R9
        LOAD    RD, S_CUR
        LDN     RD
        PLO     R8
        SEP     R4
        DW      FTENT
        GHI     R9
; NM2T: RD -> an 11-byte name -> its text at RA (no 0 after it); D = 1: NAME.EXT, 0: NAME
NM2T:   PHI     R9
        LDI     8
        PLO     RC
NT1:    LDA     RD
        XRI     ' '
        BZ      NT2
        XRI     ' '
        STR     RA
        INC     RA
NT2:    DEC     RC
        GLO     RC
        LBNZ    NT1
        GHI     R9
        LBZ     NT9
        LDN     RD
        XRI     ' '
        LBZ     NT9
        LDI     '.'
        STR     RA
        INC     RA
        LDI     3
        PLO     RC
NT3:    LDA     RD
        XRI     ' '
        BZ      NT4
        XRI     ' '
        STR     RA
        INC     RA
NT4:    DEC     RC
        GLO     RC
        BNZ     NT3
NT9:    SEP     R5
; SPI: the text after the call -> RA.  SPUT: the text at RF -> RA.  (No 0 after it.)
SPI:    LDA     R6
        LBZ     SP9
        STR     RA
        INC     RA
        BR      SPI
SPUT:   LDA     RF
        LBZ     SP9
        STR     RA
        INC     RA
        LBR     SPUT
SP9:    SEP     R5

; ==== the state and IDE.CFG
; LDSTATE: /_IDE.DAT -> ST (if it is there and IDE's)
LDSTATE: LOAD   RF, SDATN
        LOAD    RD, N11
        SEP     R4
        DW      K_PARSE
        BDF     LS9
        LOAD    RD, N11
        SEP     R4
        DW      KS_FINDN
        BDF     LS9
        LOAD    RD, KS_DSIZE + 2
        LDA     RD
        BNZ     LS9
        LDN     RD
        XRI     STSZ
        BNZ     LS9
        SEP     R4              ; (hidden: K_LOADF would not find it - FOPEN, byte by byte)
        DW      KS_FOPEN
        LOAD    RD, SREM
        LDI     0
        STR     RD
        INC     RD
        STR     RD
        LOAD    RA, ST
LS2:    SEP     R4
        DW      GETBS
        BDF     LS3
        STR     RA
        INC     RA
        GLO     RA
        XRI     LOW(ST + STSZ)
        BNZ     LS2
LS3:    LOAD    RD, S_MAG       ; not IDE's: nothing kept
        LDA     RD
        XRI     'I'
        BNZ     LS8
        LDN     RD
        XRI     'D'
        BZ      LS9
LS8:    LOAD    RD, ST
        LDI     STSZ
        PLO     RC
LS8A:   LDI     0
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        BNZ     LS8A
LS9:    SEP     R5
; READCFG: IDE.CFG here (if any): RUN=command -> RUNC
READCFG: LOAD   RF, SCFGN
        LOAD    RD, N11
        SEP     R4
        DW      K_PARSE
        LBDF    RC9
        LOAD    RD, N11
        SEP     R4
        DW      KS_FINDN
        LBDF    RC9
        LOAD    RD, KS_DSIZE    ; 255 bytes at most (K_LOADF would stop IDE at a bigger one)
        LDA     RD
        LBNZ    RC9
        LDA     RD
        LBNZ    RC9
        LDA     RD
        LBNZ    RC9
        LOAD    RF, SCFGN
        LOAD    RA, CFGB
        LOAD    RC, 255
        SEP     R4
        DW      K_LOADF
        GLO     RC              ; a 0 after it
        PLO     RA
        LDI     HIGH(CFGB)
        PHI     RA
        LDI     0
        STR     RA
        LOAD    RA, CFGB
RC1:    LDN     RA              ; each line: RUN= ?
        LBZ     RC9
        XRI     'R'
        LBNZ    RC5
        INC     RA
        LDN     RA
        XRI     'U'
        LBNZ    RC5
        INC     RA
        LDN     RA
        XRI     'N'
        LBNZ    RC5
        INC     RA
        LDN     RA
        XRI     '='
        LBNZ    RC5
        INC     RA
        LOAD    RD, RUNC
        LDI     63
        PLO     RC
RC2:    LDN     RA
        BZ      RC3
        XRI     0DH
        BZ      RC3
        XRI     0DH XOR 0AH
        BZ      RC3
        LDA     RA
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        BNZ     RC2
RC3:    LDI     0
        STR     RD
        SEP     R5
RC5:    LDN     RA              ; to the next line
        LBZ     RC9
        LDA     RA
        XRI     0AH
        BNZ     RC5
        LBR     RC1
RC9:    SEP     R5

; ==== the build's output: /_IDE.OUT's first mistake (if it failed), else its last line
; BTIME: back from a build that worked - the seconds since its start (S_T0) -> S_BTM, S_TV = 2; else S_TV = 0.
;   Up to 18 hours (more: 65,535), across midnight too.
BTIME:  LOAD    RD, S_TV
        LDN     RD
        XRI     1
        LBNZ    BT8
        LOAD    RD, S_BST
        LDN     RD
        XRI     1
        LBNZ    BT8
        SEP     R4
        DW      RTCGET
        LBDF    BT8
        LOAD    RF, S_T0
        LOAD    RD, SEC
        LDA     RF              ; the seconds: s2 - s1 (below 0: + 60, a minute borrowed)
        STR     R2
        LDA     RD
        SM
        PLO     RC
        LDI     0
        PLO     RB
        GLO     RC
        ANI     80H
        BZ      BS1
        GLO     RC
        ADI     60
        PLO     RC
        LDI     1
        PLO     RB
BS1:    LDA     RF              ; the minutes: m2 - m1 - borrowed
        STR     R2
        LDA     RD
        SM
        STR     R2
        GLO     RB
        SD
        PHI     RC
        LDI     0
        PLO     RB
        GHI     RC
        ANI     80H
        BZ      BS2
        GHI     RC
        ADI     60
        PHI     RC
        LDI     1
        PLO     RB
BS2:    LDA     RF              ; the hours: h2 - h1 - borrowed (below 0: + 24, across midnight)
        STR     R2
        LDA     RD
        SM
        STR     R2
        GLO     RB
        SD
        PLO     RB
        ANI     80H
        BZ      BS3
        GLO     RB
        ADI     24
        PLO     RB
BS3:    GLO     RB
        SMI     19
        LBDF    BTBIG
        GLO     RC              ; R7 = s + 60 m + 3600 h
        PLO     R7
        LDI     0
        PHI     R7
BS4:    GHI     RC
        LBZ     BS5
        GLO     R7
        ADI     60
        PLO     R7
        GHI     R7
        ADCI    0
        PHI     R7
        GHI     RC
        SMI     1
        PHI     RC
        LBR     BS4
BS5:    GLO     RB
        BZ      BS6
        GLO     R7
        ADI     LOW(3600)
        PLO     R7
        GHI     R7
        ADCI    HIGH(3600)
        PHI     R7
        DEC     RB
        BR      BS5
BTBIG:  LDI     0FFH
        PHI     R7
        PLO     R7
BS6:    LOAD    RD, S_BTM
        GHI     R7
        STR     RD
        INC     RD
        GLO     R7
        STR     RD
        LOAD    RD, S_TV
        LDI     2
        STR     RD
        SEP     R5
BT8:    LOAD    RD, S_TV
        LDI     0
        STR     RD
        SEP     R5
READOUT: LOAD   RD, S_BST       ; worked or failed, by $?
        LDI     1
        STR     RD
        LOAD    RD, BSTAT
        LDN     RD
        XRI     '0'
        BZ      RO0
        LOAD    RD, S_BST
        LDI     2
        STR     RD
RO0:    LOAD    RD, S_ERRL      ; nothing yet (LOAD leaves its low byte in D: 0 each time)
        LDI     0
        STR     RD
        LOAD    RD, S_ERRF
        LDI     0
        STR     RD
        LOAD    RD, S_ERRM
        LDI     0
        STR     RD
        SEP     R4
        DW      PTCLR
        LOAD    RF, SOUTN
        LOAD    RD, N11
        SEP     R4
        DW      K_PARSE
        LBDF    RO9
        LOAD    RD, N11
        SEP     R4
        DW      KS_FINDN
        LBDF    RO9
        SEP     R4
        DW      KS_FOPEN
        LOAD    RD, SREM
        LDI     0
        STR     RD
        INC     RD
        STR     RD
RO1:    SEP     R4              ; a line -> LB (LBN)
        DW      RDLINE
        LBDF    RO9
        LOAD    RD, LBN         ; empty: passed over
        LDN     RD
        BZ      RO1
        LOAD    RF, LB          ; K's last line: row 22 (its programs' parts not shown)
        LOAD    RD, SCOMP
        SEP     R4
        DW      HEADIS
        BDF     RO2
        SEP     R4
        DW      PTCLR
        LOAD    RF, LB
        LOAD    RD, MBUF
        LDI     79
        PLO     RC
RO1A:   LDA     RF
        STR     RD
        INC     RD
        BZ      RO1B
        DEC     RC
        GLO     RC
        BNZ     RO1A
        STR     RD
RO1B:   LOAD    RD, MSGP
        LDI     HIGH(MBUF)
        STR     RD
        INC     RD
        LDI     LOW(MBUF)
        STR     RD
        BR      RO3
RO2:    SEP     R4              ; a part's size: kept in S_PTS
        DW      PARTLN
        BNF     RO1
RO3:    LOAD    RD, GOTE        ; a mistake kept already: nothing more
        LDN     RD
        BNZ     RO1
        LOAD    RD, S_BST       ; it failed: a mistake's line?
        LDN     RD
        XRI     2
        BNZ     RO5
        SEP     R4
        DW      ISERR
        LBNF    RO1
RO5:    LOAD    RF, LB          ; the last line, as words
        LOAD    RD, S_ERRM
        LDI     65
        PLO     RC
RO6:    LDA     RF
        STR     RD
        LBZ     RO1
        INC     RD
        DEC     RC
        GLO     RC
        BNZ     RO6
        LDI     0
        STR     RD
        LBR     RO1
RO9:    SEP     R5
; PTCLR: S_PTS empty
PTCLR:  LOAD    RD, S_PTS
        LDI     60
        PLO     RC
PTC1:   LDI     0
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        BNZ     PTC1
        SEP     R5
; PARTLN: LB ASM's "The main part: n of 11264 ..." or (after one) "Saved NAMEd.OVL: n of 4096 ..."? n -> S_PTS, DF = 0
PARTLN: LOAD    RF, LB
        LOAD    RD, SMPART
        SEP     R4
        DW      HEADIS
        LBDF    PL1
        SEP     R4
        DW      PTCLR
        LOAD    RD, S_PTS
        LBR     PL4
PL1:    LOAD    RD, S_PTS
        LDN     RD
        LBZ     PLNO
        LOAD    RF, LB          ; ("Part 1....", ASM at work: not the last line's words)
        LOAD    RD, SPART
        SEP     R4
        DW      HEADIS
        LBNF    PL9
        LOAD    RF, LB
        LOAD    RD, SSAVED
        SEP     R4
        DW      HEADIS
        LBDF    PLNO
PL2:    LDA     RF              ; to its '.', the digit before it
        BZ      PLNO
        XRI     '.'
        LBNZ    PL2
        DEC     RF
        DEC     RF
        LDA     RF
        INC     RF
        SMI     '1'
        BNF     PLNO
        SMI     9
        BDF     PLNO
        ADI     10              ; (1-9)
        STR     R2              ; RD = S_PTS + 6 x it
        SHL
        ADD
        SHL
        ADI     LOW(S_PTS)
        PLO     RB
        LDI     HIGH(S_PTS)
        PHI     RB
        LOAD    RD, SPOVL
        SEP     R4
        DW      HEADIS
        BDF     PLNO
        GHI     RB
        PHI     RD
        GLO     RB
        PLO     RD
PL4:    LDI     5               ; the digits
        PLO     RC
PL5:    LDN     RF
        SMI     '0'
        BNF     PL6
        SMI     10
        BDF     PL6
        LDA     RF
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        BNZ     PL5
PL6:    LDI     0
        STR     RD
PL9:    ADI     0               ; DF = 0
        SEP     R5
PLNO:   LDI     1
        SHR
        SEP     R5
; HEADIS: the text at RF starts with the one at RD? DF = 0, RF past it; else DF = 1
HEADIS: LDN     RD
        BZ      HI9
        LDA     RD
        STR     R2
        LDA     RF
        XOR
        BZ      HEADIS
        BR      PLNO
HI9:    ADI     0
        SEP     R5
SCOMP:  DB      'Compiled: ',0
SMPART: DB      'The main part: ',0
SPART:  DB      'Part ',0
SPOVL:  DB      'OVL: ',0
; DRPARTS: the build worked, a program in parts: rows 9 up, "Parts: main  9120 of 11264", "       1     3120 of 4096"
DRPARTS: LOAD   RD, S_BST
        LDN     RD
        XRI     1
        LBNZ    DP9
        LOAD    R8, S_PTS
        LDN     R8
        LBZ     DP9
        SEP     R4
        DW      TPIN
        DB      1BH,'[9;42H','Parts: main  ',0
        LDI     HIGH(11264)
        SEP     R4
        DW      DPN
        LDI     10              ; R9: the row, the column
        PHI     R9
        LDI     '1'
        PHI     R7              ; the part
DP1:    LOAD    R8, S_PTS       ; its size, if there is one
        GHI     R7
        SMI     '0'
        STR     R2
        SHL
        ADD
        SHL
        STR     R2
        GLO     R8
        ADD
        PLO     R8
        LDN     R8
        LBZ     DP2
        GHI     R7
        STXD
        GHI     R9
        STXD
        GLO     R8
        STXD
        LDI     49
        PLO     R9
        SEP     R4
        DW      GOTO
        IRX
        LDXA
        PLO     R8
        LDXA
        PHI     R9
        LDX
        PHI     R7
        LDI     HIGH(S_PTS)
        PHI     R8
        GHI     R7
        SEP     R4
        DW      TXB
        SEP     R4
        DW      TPIN
        DB      '     ',0
        GHI     R7
        STXD
        GHI     R9
        STXD
        LDI     0
        SEP     R4
        DW      DPN
        IRX
        LDXA
        ADI     1
        PHI     R9
        LDX
        PHI     R7
DP2:    GHI     R7
        ADI     1
        PHI     R7
        XRI     '9' + 1
        LBNZ    DP1
DP9:    SEP     R5
; DPN: the size at R8, right in 5 columns, " of 11264" (D not 0) or " of 4096"
DPN:    STXD
        GHI     R8
        PHI     RF
        GLO     R8
        PLO     RF
        LDI     5
        PLO     R7
DPN1:   LDA     RF
        BZ      DPN2
        DEC     R7
        BR      DPN1
DPN2:   GLO     R7
        BZ      DPN3
        DEC     R7
        LDI     ' '
        SEP     R4
        DW      TXB
        BR      DPN2
DPN3:   SEP     R4
        DW      TSTR
        IRX
        LDX
        BZ      DPN4
        SEP     R4
        DW      TPIN
        DB      ' of 11264',0
        SEP     R5
DPN4:   SEP     R4
        DW      TPIN
        DB      ' of 4096',0
        SEP     R5
; ISERR: LB "NAME.EXT [line ]n: words"? DF = 1: no; DF = 0: S_ERRF S_ERRL S_ERRM set, GOTE = 1
ISERR:  LOAD    RF, LB
        LDI     0
        PLO     RB              ; RB.0: a '.' in the name
IE1:    LDA     RF
        LBZ     IENO
        XRI     ' '
        BZ      IE2
        XRI     ' ' XOR '.'
        BNZ     IE1A
        INC     RB
IE1A:   XRI     '.' XOR ':'
        LBZ     IENO
        BR      IE1
IE2:    GLO     RB
        LBZ     IENO
        GHI     RF              ; RA = the number (after "line " if it is there)
        PHI     RA
        GLO     RF
        PLO     RA
        LOAD    RD, SLINE
IE3:    LDN     RD
        BZ      IE4
        LDA     RA
        STR     R2
        LDA     RD
        XOR
        BZ      IE3
        GHI     RF
        PHI     RA
        GLO     RF
        PLO     RA
IE4:    GHI     RA              ; RC = the digits' start
        PHI     RC
        GLO     RA
        PLO     RC
        LDI     0
        PLO     RB
IE5:    LDN     RA
        SMI     '0'
        BNF     IE6
        SMI     10
        BDF     IE6
        INC     RA
        INC     RB
        GLO     RB
        XRI     6
        LBZ     IENO
        LBR     IE5
IE6:    GLO     RB              ; digits, then ':'
        LBZ     IENO
        LDN     RA
        XRI     ':'
        LBNZ    IENO
        LDI     0
        STR     RA
        INC     RA
        LOAD    RD, S_ERRL      ; the line
IE7:    LDA     RC
        STR     RD
        INC     RD
        BNZ     IE7
        DEC     RF              ; the file: LB up to its space
        LDI     0
        STR     RF
        LOAD    RF, LB
        LOAD    RD, S_ERRF
        LDI     39
        PLO     RC
IE8:    LDA     RF
        STR     RD
        BZ      IE9
        INC     RD
        DEC     RC
        GLO     RC
        BNZ     IE8
        LDI     0
        STR     RD
IE9:    LDN     RA              ; the words: after ": "
        XRI     ' '
        BNZ     IE10
        INC     RA
IE10:   LOAD    RD, S_ERRM
        LDI     65
        PLO     RC
IE11:   LDA     RA
        STR     RD
        BZ      IE12
        INC     RD
        DEC     RC
        GLO     RC
        BNZ     IE11
        LDI     0
        STR     RD
IE12:   LOAD    RD, GOTE
        LDI     1
        STR     RD
        ADI     0               ; DF = 0
        SEP     R5
IENO:   LDI     1
        SHR
        SEP     R5
; GETBS: GETB, RA and RB kept (FREAD uses them)
GETBS:  GHI     RA
        STXD
        GLO     RA
        STXD
        GHI     RB
        STXD
        GLO     RB
        STXD
        SEP     R4
        DW      GETB
        PLO     RE
        IRX
        LDXA
        PLO     RB
        LDXA
        PHI     RB
        LDXA
        PLO     RA
        LDX
        PHI     RA
        GLO     RE
        SEP     R5
; RDLINE: the open file's next line -> LB, 0-ended, LBN its length (CR left out, cut at LBMAX). DF = 1 at the end.
RDLINE: LOAD    RA, LB
        LDI     0
        PLO     RB
        PHI     RB              ; RB.1: 1 when a byte came
RL1:    SEP     R4
        DW      GETBS
        BDF     RL8
        PLO     RC
        LDI     1
        PHI     RB
        GLO     RC
        XRI     0AH
        BZ      RL9
        GLO     RC
        XRI     0DH
        BZ      RL1
        GLO     RB
        XRI     LBMAX
        BZ      RL1
        GLO     RC
        STR     RA
        INC     RA
        INC     RB
        BR      RL1
RL8:    GHI     RB              ; the end: a last line without LF counts
        BZ      RLEND
RL9:    LDI     0
        STR     RA
        LOAD    RD, LBN
        GLO     RB
        STR     RD
        ADI     0               ; DF = 0
        SEP     R5
RLEND:  LDI     1
        SHR
        SEP     R5

; ==== drawing
; DRAWALL: the whole screen
DRAWALL: SEP    R4
        DW      TPIN
        DB      1BH,'[0m',1BH,'[?25l',1BH,'[2J',1BH,'[1;1H',1BH,'[7m',' IDE  ',0
        SEP     R4              ; the folder (the root: /)
        DW      KS_WHERE
        GHI     RF
        PHI     R8
        GLO     RF
        PLO     R8
        LDN     R8
        BNZ     DA1
        LDI     '/'
        SEP     R4
        DW      TXB
DA1:    SEP     R4
        DW      TSTR
        LOAD    RD, HASMF
        LDN     RD
        LBZ     DA2
        SEP     R4
        DW      TPIN
        DB      '   (MAKEFILE)',0
DA2:    LOAD    RD, S_ORD       ; the order
        LDN     RD
        BNZ     DA2N
        SEP     R4
        DW      TPIN
        DB      '   by name',0
        LBR     DA2E
DA2N:   SEP     R4
        DW      TPIN
        DB      '   newest first',0
DA2E:   SEP     R4
        DW      TPIN
        DB      ' ',1BH,'[0m',0
        SEP     R4
        DW      DRLIST
        SEP     R4              ; the last build
        DW      TPIN
        DB      1BH,'[3;42H','Build: ',0
        LOAD    RD, S_BST
        LDN     RD
        BNZ     DA3
        SEP     R4
        DW      TPIN
        DB      'not yet (B)',0
        LBR     DA6
DA3:    XRI     1
        LBNZ    DA4
        SEP     R4
        DW      TPIN
        DB      'worked',0
        LOAD    RD, S_TV        ; and how long it took
        LDN     RD
        XRI     2
        BNZ     DA5
        SEP     R4
        DW      TPIN
        DB      1BH,'[4;42H','Time:  ',0
        LOAD    RD, S_BTM
        LDA     RD
        PHI     R7
        LDN     RD
        PLO     R7
        XRI     1
        STR     R2
        GHI     R7
        OR
        PLO     R9              ; R9.0 = 0: 1 second
        SEP     R4
        DW      PNUM
        SEP     R4
        DW      TPIN
        DB      ' second',0
        GLO     R9
        BZ      DA5
        LDI     's'
        SEP     R4
        DW      TXB
        BR      DA5
DA4:    SEP     R4
        DW      TPIN
        DB      1BH,'[7m','FAILED',1BH,'[0m',0
DA5:    LOAD    RD, S_ERRF      ; the mistake: its file and line
        LDN     RD
        LBZ     DA5A
        SEP     R4
        DW      TPIN
        DB      1BH,'[5;42H',0
        LOAD    R8, S_ERRF
        SEP     R4
        DW      TSTR
        SEP     R4
        DW      TPIN
        DB      ' line ',0
        LOAD    R8, S_ERRL
        SEP     R4
        DW      TSTR
        SEP     R4
        DW      TPIN
        DB      ':  (J goes there)',0
DA5A:   SEP     R4              ; it worked, "Saved NAME: n bytes ...": Saved: and Size: rows
        DW      DRSAVED
        LBNF    DA6
        LOAD    R8, S_ERRM      ; its words (or the last line), 38 a row, 2 rows
        LDI     6
        PHI     R9
        SEP     R4
        DW      DRWRAP
        LDI     7
        PHI     R9
        SEP     R4
        DW      DRWRAP
DA6:    SEP     R4
        DW      DRPARTS
        SEP     R4
        DW      DRMSG
        SEP     R4
        DW      TPIN
        DB      1BH,'[23;1H'
        DB      1BH,'[7m E ',1BH,'[0m Edit  ',1BH,'[7m B ',1BH,'[0m Build  ',1BH,'[7m R ',1BH,'[0m Run  '
        DB      1BH,'[7m D ',1BH,'[0m Debug  ',1BH,'[7m J ',1BH,'[0m Mistake  ',1BH,'[7m O ',1BH,'[0m Output  '
        DB      1BH,'[7m F ',1BH,'[0m Lay out'
        DB      1BH,'[24;1H'
        DB      1BH,'[7m A ',1BH,'[0m New ',1BH,'[7m K ',1BH,'[0m Compile all ',1BH,'[7m T ',1BH,'[0m Functions '
        DB      1BH,'[7m G ',1BH,'[0m Folder ',1BH,'[7m S ',1BH,'[0m Sort ',1BH,'[7m ? ',1BH,'[0m Keys '
        DB      1BH,'[7m ^Q ',1BH,'[0m Quit',0
        SEP     R5
; DRSAVED: the build worked and its last line is "Saved NAME: words." (ASM, SC, CC): row 6 "Saved: NAME", row 7
;   "Size:  words" (no full stop), DF = 0; else nothing drawn, DF = 1
DRSAVED: LOAD   RD, S_BST
        LDN     RD
        XRI     1
        LBNZ    DS8
        LOAD    RF, S_ERRM
        LOAD    RD, SSAVED
DS1:    LDN     RD              ; "Saved " ?
        LBZ     DS2
        LDA     RD
        STR     R2
        LDA     RF
        XOR
        BZ      DS1
        BR      DS8
DS2:    GHI     RF              ; R8 = the name; a ':' after it?
        PHI     R8
        GLO     RF
        PLO     R8
DS3:    LDA     RF
        BZ      DS8
        XRI     ':'
        BNZ     DS3
        SEP     R4
        DW      TPIN
        DB      1BH,'[6;42H','Saved: ',0
        LDI     31              ; (to column 79)
        PHI     R7
DS4:    LDN     R8
        XRI     ':'
        BZ      DS5
        GHI     R7
        BZ      DS4A
        SMI     1
        PHI     R7
        LDN     R8
        SEP     R4
        DW      TXB
DS4A:   INC     R8
        BR      DS4
DS5:    INC     R8              ; past ": "
        LDN     R8
        XRI     ' '
        BNZ     DS6
        INC     R8
DS6:    SEP     R4
        DW      TPIN
        DB      1BH,'[7;42H','Size:  ',0
        LDI     32              ; (to column 80)
        PHI     R7
DS7:    LDA     R8
        BZ      DS9
        PLO     R7
        XRI     '.'             ; the full stop at the end: left out
        BNZ     DS7A
        LDN     R8
        BZ      DS9
DS7A:   GLO     R7
        SEP     R4
        DW      TXB
        GHI     R7
        SMI     1
        PHI     R7
        BNZ     DS7
DS9:    ADI     0               ; DF = 0
        SEP     R5
DS8:    LDI     1
        SHR
        SEP     R5
; DRWRAP: R8 -> text: up to 38 of it at row R9.1, column 42; R8 past them
DRWRAP: LDN     R8
        BZ      DW9
        LDI     42
        PLO     R9
        SEP     R4
        DW      GOTO
        LDI     38
        PHI     R7
DW1:    LDN     R8
        BZ      DW9
        INC     R8
        SEP     R4
        DW      TXB
        GHI     R7
        SMI     1
        PHI     R7
        BNZ     DW1
DW9:    SEP     R5
; DRMSG: row 22's message (MSGP), if any
DRMSG:  LOAD    RD, MSGP
        LDA     RD
        PHI     R8
        LDN     RD
        PLO     R8
        GHI     R8
        BZ      DM9
        SEP     R4
        DW      TPIN
        DB      1BH,'[22;1H',1BH,'[K',0
        SEP     R4
        DW      TSTR
DM9:    SEP     R5
; DRLIST: the list's rows (3-20)
DRLIST: LDI     0
        PHI     R8
DL1:    LOAD    RD, S_TOP
        LDN     RD
        STR     R2
        GHI     R8
        ADD
        PLO     R8
        SEP     R4
        DW      DRROW
        GHI     R8
        ADI     1
        PHI     R8
        XRI     NROW
        LBNZ    DL1
; DRMORE: row 2 - how many above the screen; row 21 - how many below (or: the folder has more than FT holds)
DRMORE: SEP     R4
        DW      TPIN
        DB      1BH,'[2;1H',1BH,'[K',0
        LOAD    RD, S_TOP
        LDN     RD
        BZ      DM2
        SEP     R4
        DW      TPIN
        DB      '  ... ',0
        LOAD    RD, S_TOP
        LDN     RD
        SEP     R4
        DW      PNUM8
        SEP     R4
        DW      TPIN
        DB      ' more above',0
DM2:    SEP     R4
        DW      TPIN
        DB      1BH,'[21;1H',1BH,'[K',0
        LOAD    RD, S_TOP
        LDN     RD
        ADI     NROW
        STR     R2
        LOAD    RD, NF
        LDN     RD
        SM                      ; NF - (TOP + 18)
        BNF     DM3
        BZ      DM3
        STXD
        SEP     R4
        DW      TPIN
        DB      '  ... ',0
        IRX
        LDX
        SEP     R4
        DW      PNUM8
        SEP     R4
        DW      TPIN
        DB      ' more below (Down, PgDn)',0
        SEP     R5
DM3:    LOAD    RD, NMORE
        LDN     RD
        BZ      DM4
        SEP     R4
        DW      TPIN
        DB      '  ... and more: IDE lists 96 files at most',0
DM4:    SEP     R5
; DRROW: file R8.0's row (if it is on the screen): "  NAME.EXT      1234", the chosen one reversed
;   (R8.1 kept). None there: the row cleared (left half). No files: a word on row 3.
DRROW:  GLO     R8              ; on the screen?
        STR     R2
        LOAD    RD, S_TOP
        LDN     RD
        SD
        LBNF    DR9
        SMI     NROW
        LBDF    DR9
        ADI     NROW + 3        ; its row
        PHI     R9
        LDI     1
        PLO     R9
        GHI     R8
        STXD
        GLO     R8
        STXD
        SEP     R4
        DW      GOTO
        IRX
        LDXA
        PLO     R8
        LDX
        PHI     R8
        LOAD    RD, NF          ; a file there?
        LDN     RD
        STR     R2
        GLO     R8
        SM
        LBNF    DR2
        GLO     R8              ; none at all: say so on the first row; past the files: blank
        LBNZ    DR1
        SEP     R4
        DW      TPIN
        DB      '  (none here: A makes one, G a folder)',0
        SEP     R5
DR1:    SEP     R4
        DW      TPIN
        DB      '                                        ',0
        SEP     R5
DR2:    LOAD    RD, S_CUR       ; the chosen one: reversed
        LDN     RD
        STR     R2
        GLO     R8
        XOR
        BNZ     DR3
        SEP     R4
        DW      TPIN
        DB      1BH,'[7m','> ',0
        BR      DR4
DR3:    SEP     R4
        DW      TPIN
        DB      '  ',0
DR4:    GHI     R8
        STXD
        GLO     R8
        STXD
        SEP     R4
        DW      FTENT           ; its name, padded to 14
        LOAD    RA, TB
        LDI     1
        SEP     R4
        DW      NM2T
        GLO     RA
        SMI     LOW(TB)
        PLO     RB
DR5:    GLO     RB
        XRI     14
        BZ      DR6
        LDI     ' '
        STR     RA
        INC     RA
        INC     RB
        BR      DR5
DR6:    LDI     0
        STR     RA
        LOAD    R8, TB
        SEP     R4
        DW      TSTR
        IRX                     ; its size, 6 wide
        LDXA
        PLO     R8
        LDX
        PHI     R8
        GHI     R8
        STXD
        GLO     R8
        STXD
        SEP     R4
        DW      FTENT
        GLO     RD
        ADI     11
        PLO     RD
        LDA     RD
        PHI     R7
        LDN     RD
        PLO     R7
        SEP     R4
        DW      PAD6
        SEP     R4
        DW      PNUM
        SEP     R4
        DW      TPIN
        DB      ' bytes ',1BH,'[0m','    ',0
        IRX
        LDXA
        PLO     R8
        LDX
        PHI     R8
DR9:    SEP     R5
; PAD6: spaces before R7 so that it fills 6 columns (R7 kept)
PAD6:   LOAD    RC, P6T
P61:    LDA     RC
        PHI     RB
        LDA     RC
        PLO     RB
        GHI     RB
        BNZ     P62
        GLO     RB
        BZ      P69
P62:    GLO     RB              ; R7 >= it: no more spaces
        STR     R2
        GLO     R7
        SM
        GHI     RB
        STR     R2
        GHI     R7
        SMB
        BDF     P69
        LDI     ' '
        SEP     R4
        DW      TXB
        BR      P61
P69:    SEP     R5
P6T:    DW      10000, 1000, 100, 10, 0
; GOTO: the cursor to row R9.1, column R9.0
GOTO:   LDI     1BH
        SEP     R4
        DW      TXB
        LDI     '['
        SEP     R4
        DW      TXB
        GHI     R9
        SEP     R4
        DW      PNUM8
        LDI     ';'
        SEP     R4
        DW      TXB
        GLO     R9
        SEP     R4
        DW      PNUM8
        LDI     'H'
        SEP     R4
        DW      TXB
        SEP     R5

; ==== SAVEH: RC bytes at RA -> the file named at RF (a path), replacing it, then hidden. DF = 1: not saved
;   (K_PARSE uses RC: RA, RC and RF kept on the stack meanwhile) - LC's (lcov4.asm)
SAVEH:  GHI     RF
        STXD
        GLO     RF
        STXD
        GHI     RA
        STXD
        GLO     RA
        STXD
        GHI     RC
        STXD
        GLO     RC
        STXD
        LOAD    RD, N11
        SEP     R4
        DW      K_PARSE
        IRX                     ; RC, RA back (RF stays on the stack)
        LDXA
        PLO     RC
        LDXA
        PHI     RC
        LDXA
        PLO     RA
        LDX
        PHI     RA
        LBDF    SH9
        LOAD    RD, N11
        SEP     R4
        DW      K_SAVER
        LBDF    SH9
        IRX                     ; found again, its hidden bit set (DIR -h shows it)
        LDXA
        PLO     RF
        LDX
        PHI     RF
        LOAD    RD, N11
        SEP     R4
        DW      K_PARSE
        BDF     SHOK
        LOAD    RD, N11
        SEP     R4
        DW      KS_FINDN
        BDF     SHOK
        GLO     RF
        ADI     11
        PLO     RF
        GHI     RF
        ADCI    0
        PHI     RF
        LDN     RF
        ORI     02H
        STR     RF
        LOAD    RD, KS_DSEC
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        SEP     R4
        DW      KS_DIRWR
        SEP     R5              ; (DF as DIRWR left it)
SH9:    IRX                     ; (RF off the stack)
        IRX
        LDI     1
        SHR
        SEP     R5
SHOK:   ADI     0
        SEP     R5

USE:    SEP     R4
        DW      K_PIN
        DB      'Usage: IDE [name]   (in a project'
        DB      27H,'s folder: HELP IDE)',0DH,0AH,0
        LOAD    RD, K_STAT
        LDI     1
        STR     RD
        SEP     R5
OLD:    SEP     R4
        DW      K_PIN
        DB      'Not for this kernel - install LTOS again.',0DH,0AH,0
        SEP     R5

MFNM:   DB      'MAKEFILE   '
EXTT:   DB      'MK ',K_MK,'C  ',K_C,'SC ',K_SC,'ASM',K_ASM,'BAS',K_BAS,'H  ',K_H,0
SLINE:  DB      'line ',0
SSAVED: DB      'Saved ',0
FNWD:   DB      'void ',0,'u16 ',0,'int ',0,'u8 ',0,0
SSHN:   DB      '/_IDE.SH',0
SDATN:  DB      '/_IDE.DAT',0
SLIBX:  DB      '/LIB/X',0
SOUTN:  DB      '/_IDE.OUT',0
SCFGN:  DB      'IDE.CFG',0
SRUN:   DB      'SH /_IDE',0
MNOF:   DB      'No file chosen: A makes one.',0
MNOBAS: DB      'A .BAS file is Rc/Basic',27H,'s own form, not text: R runs it (LOAD in Rc/Basic).',0
MNOERR: DB      'No mistake to go to: B builds, and the first mistake is kept.',0
MNOBLD: DB      'Nothing to build: B makes a .C .SC .ASM or .MK (or a MAKEFILE here).',0
MCABAD: DB      'Compile all what? C, SC or ASM, or Enter for all three.',0
MCANON: DB      'No such file here to compile.',0
MNOLAY: DB      'F and T are for a .C .SC or .H file.',0
MNODIR: DB      'No folders here.',0
SROOT:  DB      '/',0
SUP:    DB      '..',0
MNOFN:  DB      'No functions found (a line starting void, u16, int or u8, with a ( in it).',0
MNODBG: DB      'D debugs a .C or .ASM file, or a MAKEFILE project (HELP IDE).',0
MNORUN: DB      'Nothing to run: IDE.CFG with RUN=command says what R runs.',0
MJOBE:  DB      '/_IDE.SH or /_IDE.DAT could not be written (the card full?).',0

        INCL    "getb.inc"
        INCL    "rtcget.inc"
        INCL    "ttyio.inc"
PEND:
        END
