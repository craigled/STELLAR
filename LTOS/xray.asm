; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; xray.asm - XRAY.PRG: XRAY [lesson | name] - the inside of an 1802 on the screen while a small raw program runs in it in
;   slow motion. For learning the 1802.
;
; The program does not run on the Elf2K's own 1802: XRAY is a simulated 1802 (every one of the 255 instructions, the
; interrupt too), with 2 KB of memory of its own, $0000-$07FF (the "sandbox", at SBOX). It cannot reach LTOS or the card.
; OUT goes to lights on the screen, INP reads the switches, EF1-EF4 are the keys 1-4. The Elf2K's IN button (EF4) and its
; switches (INP 4) are read too: when one changes, EF4 or the switches here change (POLLIN), so the keys and S still work.
; With O, or XRAY -o, the last byte sent by OUT is on the Elf2K's LEDs (OUT 4) and Q on its Q light (SYNCO). A register that points
; outside the sandbox stops the program with a message, before anything is read or written.
;
; Each instruction is two beats, as in the chip: FETCH (M(R(P)) -> I, N; R(P) + 1), then EXECUTE. After each beat what it
; touched is drawn: green the instruction, cyan a byte read, yellow what changed; under it the rule and this time's numbers.
;
;   State ($7B00 up): the chip is VARS+0 .. +47 (the registers first, high byte first), so one step back (B) is a copy of 48
;   bytes: HIST keeps the last 16, HU the byte of memory each of them wrote over. The rest of the page is this beat's
;   (what was read, written, touched) and the screen's.
;   RA.1 = the page of VARS always: LDI Vxx / PLO RA / LDN RA reads a variable (Vxx: its place in the page).
;   An instruction's code runs at the main level (reached by LBR) and ends with SEP R4 / DW SAY / its text: SAY keeps where the
;   text is (it is written out later, if the screen is on) and goes to XDONE. A bad address: TRAP, from any depth.
;   Low-level output uses RC RD RF only; R7 = an address or a 16-bit value, R8 R9 RB the caller's.
; Only the kernel's fixed calls are used (kapi.inc): XRAY.PRG runs on any LTOS from 0.5 on. verify_xray.py checks it against
; cpu1802.py, instruction by instruction.
        CPU     1802
        INCL    "ltos.inc"
        INCL    "kapi.inc"
        INCL    "out/ksyms.inc" ; (only for the menu's lists, with their kernel only: KSOK)
NLESS   EQU     9               ; the lessons in XRAYL.OVL

SBOX    EQU     6400H           ; the sandbox: $0000 there
SBHI    EQU     64H
SBN     EQU     08H             ; its pages
HIST    EQU     7700H           ; 16 x 48: the chip before each of the last 16 instructions
RING    EQU     7A00H           ; the keys (ttykey.inc)
LESBN   EQU     170             ; the most bytes in a lesson's record (xray_gen.py checks)
RSH     EQU     7A80H           ; what the screen shows: the registers, 16 x 5 (high, low, P / X marks, M(R), colour)
FSH     EQU     7AD0H           ;  the fields, 2 bytes each (value, colour)
VARS    EQU     7B00H
MSH     EQU     7B80H           ;  the memory window, 64 x 2 (byte, colour)
; ---- the chip (48 bytes: a history record)
VD      EQU     20H
VDF     EQU     21H
VP      EQU     22H
VX      EQU     23H
VT      EQU     24H
VIE     EQU     25H
VQ      EQU     26H
VOUT    EQU     27H             ; the last byte sent by OUT
VPORT   EQU     28H             ;  and its port
VCNT    EQU     29H             ; the instructions done: 5 digits
VHALT   EQU     2EH             ; 1: IDL
; ---- this beat
VOP     EQU     30H
VLEN    EQU     31H             ; the instruction's bytes
VIPC    EQU     32H             ; where it is (2)
VPH     EQU     34H             ; 0: a fetch next, 1: an execute
VSTG    EQU     35H             ; on the screen: 0 nothing done, 1 a fetch, 2 an execute
VRF     EQU     36H             ; (from here to VBEND: 0 at a beat's start) 1: a byte read
VRA     EQU     37H             ;  where (2)
VRV     EQU     39H             ;  what
VWF     EQU     3AH             ; 1: a byte written
VWA     EQU     3BH
VWV     EQU     3DH
VAO     EQU     3EH             ; the ALU: its sign (0: not used)
VAA     EQU     3FH
VAB     EQU     40H
VAR     EQU     41H
VAC     EQU     42H             ;  the carry in (for the ones with one)
VTD     EQU     43H             ; 1: D written
VTDF    EQU     44H             ; 1: DF written
VTO     EQU     45H             ; 1: an OUT
VBUS    EQU     46H             ; the bus picture: 0 none, 1 D <- memory, 2 ALU <-, 3 P's register <-, 4 OUT <-, 5 X,P <-,
                                ;  6 D -> memory, 7 T ->, 8 IN ->, 9 a register's half -> D, 10 D -> a half
VCI     EQU     47H             ; a branch's condition (CONDT)
VOLD    EQU     48H             ; D, P, X as they were
VOLP    EQU     49H
VOLX    EQU     4AH
VBEND   EQU     4BH
VT1     EQU     4BH             ; registers written (0FFH: none)
VT2     EQU     4CH
VSRC    EQU     4DH             ; the register that pointed, or was read
VERR    EQU     4EH             ; the register in use, for TRAP
VXT     EQU     4FH             ; the instruction's text (2)
; ---- the program and the screen
VSPD    EQU     51H             ; 1-9
VRUN    EQU     52H
VFE     EQU     53H             ; 1: the fetch shown as a beat of its own
VEF     EQU     54H             ; EF1-EF4: bits 0-3
VSW     EQU     55H             ; the switches
VWB     EQU     56H             ; the memory window's address (2)
VLA     EQU     58H             ; the listing's 7 addresses (14)
VLC     EQU     66H             ;  the row shown as the present one
VHN     EQU     67H             ; records in HIST
VHP     EQU     68H             ;  the next one's number
VSIL    EQU     69H             ; 1: running to VBK, nothing drawn
VBK     EQU     6AH             ; (2)
VAT     EQU     6CH             ; the colour in force
VLES    EQU     6DH             ; the lesson, 0: a file
VMS     EQU     6EH             ; a message (2; 0: none)
VRH     EQU     70H             ; the key ring's (RHEAD, RTAIL)
VRT     EQU     71H
VSTK    EQU     72H             ; R2 at the main level (2)
VLASTM  EQU     74H             ; the memory window's last cell drawn
VALUS   EQU     75H             ; 1: the ALU's rows are on the screen
VMSS    EQU     76H             ; 1: a message is
VTIX    EQU     77H             ; silent: steps to the next count shown
VF1     EQU     78H             ; a field's scratch
VFD     EQU     7FH             ; 1: the fetch's words of this instruction are on the screen
RHEAD   EQU     VARS + VRH
RTAIL   EQU     VARS + VRT
; colours (SETA)
CNORM   EQU     0
CGRN    EQU     1               ; the instruction
CCYN    EQU     2               ; read
CYEL    EQU     3               ; changed
CREV    EQU     4
CBLD    EQU     5
CRED    EQU     6
; RKEY's codes
KUP     EQU     80H
KDN     EQU     81H
KRT     EQU     82H
KLT     EQU     83H
KNO     EQU     84H
; in the texts: what is put in there (SHOWT)
T_N     EQU     80H             ; the register N, "R5"
T_P     EQU     81H             ;  P's (before)
T_X     EQU     82H             ;  X's (before)
T_A     EQU     83H             ; the address read or written
T_V     EQU     84H             ;  the byte
T_D     EQU     85H             ; D now
T_O     EQU     86H             ; D before
T_F     EQU     87H             ; DF
T_R     EQU     88H             ; register N's value now
T_PC    EQU     89H             ; the program counter now
T_I     EQU     8AH             ; the instruction's address
T_OP    EQU     8BH             ;  its opcode
T_M     EQU     8CH             ;  its name
T_PT    EQU     8DH             ; the port
T_S     EQU     8EH             ; the sum: A + B = R
T_Y     EQU     8FH             ; the carry in words
T_XR    EQU     90H             ; X's register now
T_NL    EQU     91H             ; the second line
T_C     EQU     92H             ; a branch's condition
T_T     EQU     93H             ; T
T_SR    EQU     94H             ; where the ALU's byte came from
T_XN    EQU     95H             ; X now
T_PN    EQU     96H             ; P now
T_Q     EQU     97H             ; Q

; the phrases the texts share (WTAB)
W_DDQ   EQU     0A0H
W_TB    EQU     0A1H
W_GDF   EQU     0A2H
W_CI    EQU     0A3H
W_DST   EQU     0A4H
W_JMP   EQU     0A5H
W_SK    EQU     0A6H
W_SOD   EQU     0A7H
W_XP    EQU     0A8H
W_BT    EQU     0A9H
W_HR    EQU     0AAH
W_OPL   EQU     0ABH
W_IS    EQU     0ACH
W_BEC   EQU     0ADH
W_MOV   EQU     0AEH
W_DDF   EQU     0AFH
W_PTS   EQU     0B0H
W_REG   EQU     0B1H
W_BYT   EQU     0B2H
W_COP   EQU     0B3H

        ORG     PRGORG - 6
        DW      PRGORG, INITE - PRGORG, PRGORG
        ORG     PRGORG
; (the start-up code, the menu and the lessons are /LIB/XRAY.OVL (one file would be too big for LTOS's system bundle): INIT
; loads it where the sandbox will be, and the file or the lesson goes over it)
        LBR     INIT
; LSN: the guided lesson named at NAMEB. GUIDE: XRAYG.OVL (xrayg.asm) into the sandbox from $0100, and to it.
; a lesson's name (NAMEB; RF at the 0 after it) with no / in it: /LESSONS/XRAY/ before it
LSN:    GLO     RF
        PLO     R8
        GHI     RF
        PHI     R8
LS1:    GLO     R8
        XRI     LOW(NAMEB)
        BZ      LS2             ; (NAMEB: at a page's start)
        DEC     R8
        LDN     R8
        XRI     '/'
        BZ      GUIDE
        BR      LS1
LS2:    GLO     RF              ; the name moved up, its end first
        ADI     LSPN
        PLO     RD
        GHI     RF
        PHI     RD
LS3:    LDN     RF
        STR     RD
        DEC     RD
        GLO     RF
        XRI     LOW(NAMEB)
        BZ      LS4
        DEC     RF
        BR      LS3
LS4:    LOAD    R8, LSPT
        LOAD    RF, NAMEB
        LDI     LSPN
        PLO     RC
LS5:    LDA     R8
        STR     RF
        INC     RF
        DEC     RC
        GLO     RC
        BNZ     LS5
GUIDE:  LOAD    RF, GUFN
        LOAD    RA, SBOX + 100H
        LOAD    RC, 700H
        BR      GU3
; PICK: lesson D: XRAYL.OVL (xrayl.asm) into the sandbox, and to it.
PICK:   STR     R2
        LDI     VLES
        PLO     RA
        LDN     R2
        STR     RA
        LOAD    RF, PKFN
        LOAD    RA, SBOX
        LOAD    RC, 800H
GU3:    GHI     RA
        STXD
        SEP     R4
        DW      K_LOADF
        LDI     HIGH(VARS)
        PHI     RA
        IRX
        LDX
        PHI     RD
        LDI     0
        PLO     RD
        LDA     RD              ; is it this XRAY's?
        XRI     HIGH(INITE)
        BNZ     GU2
        LDN     RD
        XRI     LOW(INITE)
        BNZ     GU2
        GHI     RD
        XRI     HIGH(SBOX)
        LBZ     SBOX + 2
        XRI     SBHI XOR 77H    ; (HIST; HIGH(..) XOR HIGH(..) would be HIGH of it all)
        LBZ     HIST + 2
        LBR     SBOX + 102H
GU2:    SEP     R4
        DW      K_PIN
        DB      '/LIB/XRAY*.OVL: not of this XRAY. Update LTOS.',0DH,0AH,0
        LBR     FAIL
PKFN:   DB      '/LIB/XRAYL.OVL',0
GUFN:   DB      '/LIB/XRAYG.OVL',0
LSPT:   DB      '/LESSONS/XRAY/'
LSPN    EQU     14
; a file: a .LSN is a guided lesson; else loaded, and is it a raw one?
FILE:   LOAD    R8, NAMEB
DF1:    LOAD    R9, DEFX
DF2:    LDA     R8
        LBZ     DF9
        ORI     20H
        STR     R2
        LDN     R9
        XOR
        LBNZ    DF1
        INC     R9
        LDN     R9
        LBNZ    DF2
        LDN     R8
        LBNZ    DF1
        GLO     R8
        PLO     RF
        GHI     R8
        PHI     RF
        LBR     LSN
DEFX:   DB      '.lsn',0
DF9:    SEP     R4
        DW      LOADP
        LOAD    RF, SBOX        ; 30 00 at the start: an LTOS program's header (as raw code, a jump to itself)
        LDA     RF
        XRI     30H
        LBNZ    BEGIN
        LDN     RF
        LBNZ    BEGIN
        SEP     R4
        DW      K_PIN
        DB      'That is an LTOS program. XRAY needs a raw one: ORG 0, then',0DH,0AH
        DB      '  ASM -o NAME.BIN NAME',0DH,0AH,0
FAIL:   LOAD    RD, K_STAT
        LDI     1
        STR     RD
        SEP     R5
; a lesson: from here, as its code goes over PICK
GOLES:  SEP     R4
        DW      LOADP
        LBR     BEGIN
; ==== the program into the sandbox (0 round it), the chip as at power-on: every register 0
LOADP:  LOAD    RF, SBOX
        LOAD    RC, 800H
LO1:    LDI     0
        STR     RF
        INC     RF
        DEC     RC
        GHI     RC
        BNZ     LO1
        GLO     RC
        BNZ     LO1
        LDI     0
        PLO     RA
        LDI     30H
        PLO     RC
LO2:    LDI     0
        STR     RA
        INC     RA
        DEC     RC
        GLO     RC
        BNZ     LO2
        LDI     VCNT
        PLO     RA
        LDI     5
        PLO     RC
LO3:    LDI     '0'
        STR     RA
        INC     RA
        DEC     RC
        GLO     RC
        BNZ     LO3
        LDI     VLES
        PLO     RA
        LDN     RA
        BZ      LO5
        LOAD    R8, LESB        ; a lesson: title 0, about 0, bytes (1), the code
        SEP     R4
        DW      SKIPT
        SEP     R4
        DW      SKIPT
        LDA     R8
        PLO     RC
        PLO     RB
        LOAD    RF, SBOX
LO4:    LDA     R8
        STR     RF
        INC     RF
        DEC     RC
        GLO     RC
        BNZ     LO4
        PHI     RC
        GLO     RB
        PLO     RC
        LBR     LO6
LO5:    LOAD    RF, NAMEB       ; a file (none, or too big: the kernel says so and ends XRAY)
        LOAD    RA, SBOX
        LOAD    RC, 800H
        SEP     R4
        DW      K_LOADF
LO6:    LDI     HIGH(VARS)
        PHI     RA
        LOAD    RF, VTOP
        GHI     RC
        STR     RF
        INC     RF
        GLO     RC
        STR     RF
; RESET: what the RESET button does: X, P, Q, R0 = 0, IE = 1. The other registers, D, and memory stay as they are.
RESET:  LDI     0
        PLO     RA
        STR     RA
        INC     RA
        STR     RA
        LDI     VP
        PLO     RA
        LDI     0
        STR     RA
        INC     RA
        STR     RA
        LDI     VQ
        PLO     RA
        LDI     0
        STR     RA
        LDI     VHALT
        PLO     RA
        LDI     0
        STR     RA
        LDI     VIE
        PLO     RA
        LDI     1
        STR     RA
        LDI     VHN
        PLO     RA
        LDI     0
        STR     RA
        LDI     VRUN
        PLO     RA
        LDI     0
        STR     RA
; STILL: nothing done yet at this place: no beat on the screen, the instruction at the program counter next
STILL:  LDI     VPH
        PLO     RA
        LDI     0
        STR     RA
        INC     RA
        STR     RA              ; (VSTG)
        SEP     R4
        DW      CLRB
        LDI     VP
        PLO     RA
        LDN     RA
        SEP     R4
        DW      GR
        LDI     VIPC
        PLO     RA
        GHI     R7
        STR     RA
        INC     RA
        GLO     R7
        STR     RA
        SEP     R4              ; (its opcode, for the I and N boxes)
        DW      PEEK
        LBR     SETOP
; SKIPT: R8 past a text.
SKIPT:  LDA     R8
        BNZ     SKIPT
        SEP     R5
; ==== the screen on, then the main loop
BEGIN:  LDI     HIGH(VARS)
        PHI     RA
        LDI     VWB
        PLO     RA
        LDI     0
        STR     RA
        INC     RA
        STR     RA
        LDI     VLES            ; a lesson: what it is about, as the first message
        PLO     RA
        LDN     RA
        BZ      BG1
        LOAD    R8, LESB
        SEP     R4
        DW      SKIPT
        BR      BG2
BG1:    LOAD    R8, M_FILE
BG2:    SEP     R4
        DW      SETMS
        SEP     R4
        DW      FRAME
LOOP:   LDI     VSTK            ; (R2 as at the start: TRAP comes from any depth)
        PLO     RA
        LDA     RA
        PHI     R2
        LDN     RA
        PLO     R2
        SEP     R4
        DW      SYNCO
        LDI     VSIL
        PLO     RA
        LDN     RA
        LBNZ    SILENT
        SEP     R4
        DW      UPDATE
        LDI     VRUN
        PLO     RA
        LDN     RA
        BZ      KEYW
        SEP     R4              ; running: this speed's wait, cut short by a key
        DW      PAUSE
        LBNF    BEAT
KEYW:   SEP     R4              ; no key yet: the real button and switches; a change is shown
        DW      KEYIN
        BDF     KW0
        SEP     R4
        DW      RXWAIT
        SEP     R4
        DW      POLLIN
        BDF     LOOP
        BR      KEYW
KW0:    SEP     R4
        DW      RKEY
        SMI     'a'
        BNF     KW1
        SMI     26
        BDF     KW1
        GLO     RC
        SMI     20H
        PLO     RC
KW1:    LOAD    R8, 0
        SEP     R4
        DW      SETMS
        LOAD    R8, KEYT
KW2:    LDA     R8
        BZ      LOOP
        STR     R2
        GLO     RC
        XOR
        BZ      KW3
        INC     R8
        INC     R8
        BR      KW2
KW3:    LDA     R8
        PHI     R9
        LDN     R8
        PLO     R9
        LOAD    R8, KWJ + 1
        GHI     R9
        STR     R8
        INC     R8
        GLO     R9
        STR     R8
KWJ:
        LBR     LOOP            ;L (its address is put in: always long)
KEYT:   DB      1BH
        DW      QUIT
        DB      ' '
        DW      KSTEP
        DB      0DH
        DW      KSTEP
        DB      KRT
        DW      KSTEP
        DB      KDN
        DW      KSTEP
        DB      KLT
        DW      KBACK
        DB      KUP
        DW      KBACK
        DB      'B'
        DW      KBACK
        DB      'R'
        DW      KRUN
        DB      '+'
        DW      KFAST
        DB      '='
        DW      KFAST
        DB      '-'
        DW      KSLOW
        DB      'F'
        DW      KFE
        DB      'G'
        DW      KGO
        DB      'M'
        DW      KMEM
        DB      'E'
        DW      KEDIT
        DB      'S'
        DW      KSW
        DB      'I'
        DW      KINT
        DB      '0'
        DW      KRES
        DB      'L'
        DW      KLOAD
        DB      'T'
        DW      KTYPE
        DB      '1'
        DW      KEF1
        DB      '2'
        DW      KEF2
        DB      '3'
        DW      KEF3
        DB      '4'
        DW      KEF4
        DB      '?'
        DW      KHELP
        DB      'H'
        DW      KHELP
        DB      'O'
        DW      KHW
        DB      'W'
        DW      KSAVE
        DB      0CH
        DW      KDRAW
        DB      0
; PAUSE: the time between two beats at this speed; DF = 1: a key came
PAUSE:  LDI     VSPD
        PLO     RA
        LDN     RA
        ADI     LOW(SPDT - 1)
        PLO     RF
        LDI     HIGH(SPDT - 1)
        ADCI    0
        PHI     RF
        LDN     RF
        PLO     R9
PA1:    SEP     R4
        DW      POLLIN
        SEP     R4
        DW      RXPOLL
        SEP     R4
        DW      KEYIN
        BDF     PA9
        GLO     R9
        BZ      PA9
        DEC     R9
        SEP     R4
        DW      RXWAIT
        BR      PA1
PA9:    SEP     R5
SPDT:   DB      150,90,55,33,20,11,5,2,0 ; x ~20 ms, after the drawing
; KEYIN: DF = 1: a key in the ring
KEYIN:  LDI     VRH
        PLO     RA
        LDA     RA
        STR     R2
        LDN     RA
        XOR
        BZ      KI9
        SMI     0
        SEP     R5
KI9:    ADI     0
        SEP     R5
; SETMS: the message R8 (0: none)
SETMS:  LDI     VMS
        PLO     RA
        GHI     R8
        STR     RA
        INC     RA
        GLO     R8
        STR     RA
        SEP     R5
; ==== the keys
QUIT:   SEP     R4
        DW      HWOFF
        SEP     R4
        DW      TPIN
        DB      1BH,'[0m',1BH,'[2J',1BH,'[H',0
        LBR     K_MAIN
KSTEP:  LDI     VRUN
        PLO     RA
        LDN     RA
        LBZ     BEAT
        LDI     0               ; running: stop here
        STR     RA
        LBR     LOOP
KRUN:   LDI     VRUN
        PLO     RA
        LDN     RA
        XRI     1
        STR     RA
        LBZ     LOOP
        LBR     BEAT
KFAST:  LDI     VSPD
        PLO     RA
        LDN     RA
        XRI     9
        LBZ     LOOP
        LDN     RA
        ADI     1
        STR     RA
        LBR     LOOP
KSLOW:  LDI     VSPD
        PLO     RA
        LDN     RA
        SMI     1
        LBZ     LOOP
        STR     RA
        LBR     LOOP
KFE:    LDI     VFE
        PLO     RA
        LDN     RA
        XRI     1
        STR     RA
        BZ      KF0
        LOAD    R8, M_FE1
        BR      KMSG
KF0:    LOAD    R8, M_FE0
KMSG:   SEP     R4
        DW      SETMS
        LBR     LOOP
KEF1:   LDI     1
        BR      KEF
KEF2:   LDI     2
        BR      KEF
KEF3:   LDI     4
        BR      KEF
KEF4:   LDI     8
KEF:    STR     R2
        LDI     VEF
        PLO     RA
        LDN     RA
        XOR
        STR     RA
        LBR     LOOP
KHW:    SEP     R4              ; the real lights: on, or off (and dark)
        DW      HWOFF
        LOAD    RF, VHW
        LDN     RF
        XRI     1
        STR     RF
        BZ      KH0
        LOAD    R8, M_HW1
        LBR     KMSG
KH0:    LOAD    R8, M_HW0
        LBR     KMSG
; HWOFF: the real lights dark, if they are in use
HWOFF:  LOAD    RF, VHW
        LDN     RF
        BZ      HO9
        REQ
        LDI     0
        STR     R2
        OUT     4
        DEC     R2
HO9:    SEP     R5
KRES:   SEP     R4
        DW      RESET
        LOAD    R8, M_RES
        LBR     KMSG
KLOAD:  SEP     R4
        DW      LOADP
        BR      KDR1
KDRAW:  SEP     R4
        DW      FRAME
        LBR     LOOP
KDR1:   SEP     R4
        DW      NOLIST
        LOAD    R8, M_LOAD
        LBR     KMSG
KBACK:  LDI     VRUN
        PLO     RA
        LDI     0
        STR     RA
        LDI     VHN
        PLO     RA
        LDN     RA
        BZ      KB1
        SEP     R4
        DW      POPH
        LOAD    R8, M_BACK
        LBR     KMSG
KB1:    LOAD    R8, M_NOBK
        LBR     KMSG
; the parts at HIST (the steps back are gone then): the ? screen, saving
KHELP:  LOAD    RF, HPFN
        BR      KPART
KSAVE:  LOAD    RF, SVFN
KPART:  LDI     VHN
        PLO     RA
        LDI     0
        STR     RA
        LOAD    RA, HIST
        LOAD    RC, 300H
        LBR     GU3
SVFN:   DB      '/LIB/XRAYS.OVL',0
HPFN:   DB      '/LIB/XRAYH.OVL',0
; T: a guided lesson from its start
KTYPE:  LDI     VLES
        PLO     RA
        LDN     RA
        ANI     7FH
        SMI     10
        LBDF    GUIDE
        LOAD    R8, M_NOG
        LBR     KMSG
; an interrupt, as the chip does it: X and P into T, then P = 1, X = 2, IE = 0
KINT:   LDI     VPH
        PLO     RA
        LDN     RA
        LBNZ    KN1
        LDI     VIE
        PLO     RA
        LDN     RA
        LBZ     KN2
        SEP     R4
        DW      PUSHH
        SEP     R4
        DW      PACKXP
        PLO     RB
        LDI     VT
        PLO     RA
        GLO     RB
        STR     RA
        LDI     VP
        PLO     RA
        LDI     1
        STR     RA
        INC     RA
        LDI     2
        STR     RA
        LDI     VIE
        PLO     RA
        LDI     0
        STR     RA
        LDI     VHALT
        PLO     RA
        LDI     0
        STR     RA
        SEP     R4
        DW      STILL
        LOAD    R8, M_INT
        LBR     KMSG
KN1:    LOAD    R8, M_MID
        LBR     KMSG
KN2:    LOAD    R8, M_NOIE
        LBR     KMSG
; the ones with something to type
KSW:    SEP     R4
        DW      ASK
        DB      'The switches (one byte, in hex): ',0
        LBDF    LOOP
        SEP     R4
        DW      HEXIN
        LBDF    LOOP
        LDI     VSW
        PLO     RA
        GLO     R7
        STR     RA
        LBR     LOOP
KMEM:   SEP     R4
        DW      ASK
        DB      'Show memory at (hex): ',0
        LBDF    LOOP
        SEP     R4
        DW      HEXIN
        LBDF    LOOP
        SEP     R4
        DW      WINDOW
        LBR     LOOP
KGO:    SEP     R4
        DW      ASK
        DB      'Run quickly, without the pictures, to address (hex): ',0
        LBDF    LOOP
        SEP     R4
        DW      HEXIN
        LBDF    LOOP
        LDI     VBK
        PLO     RA
        GHI     R7
        STR     RA
        INC     RA
        GLO     R7
        STR     RA
        LDI     VSIL
        PLO     RA
        LDI     1
        STR     RA
        LDI     VRUN
        PLO     RA
        LDI     1
        STR     RA
        SEP     R4
        DW      AT
        DB      24,1
        SEP     R4
        DW      TPIN
        DB      1BH,'[0m',1BH,'[KRunning. Any key stops it.',0
        LBR     BEAT
KEDIT:  SEP     R4
        DW      ASK
        DB      'Put in memory: address, then bytes (hex): ',0
        LBDF    LOOP
        SEP     R4
        DW      HEXIN
        LBDF    LOOP
KE0:    SEP     R4
        DW      WINDOW
        LDI     VBK             ; (VBK: where this line starts)
        PLO     RA
        GHI     R7
        STR     RA
        INC     RA
        GLO     R7
        STR     RA
KE1:    GHI     R7              ; R9 = where
        PHI     R9
        GLO     R7
        PLO     R9
        SEP     R4
        DW      HEXIN
        BDF     KE2
        GHI     R9
        SMI     SBN
        BDF     KE2
        GHI     R9
        ADI     SBHI
        PHI     RD
        GLO     R9
        PLO     RD
        GLO     R7
        STR     RD
        INC     R9
        LOAD    RF, VTOP + 1    ; further than the program went?
        GLO     R9
        STR     R2
        LDN     RF
        SM
        DEC     RF
        GHI     R9
        STR     R2
        LDN     RF
        SMB
        BDF     KE1A
        LDN     R2
        STR     RF
        INC     RF
        GLO     R9
        STR     RF
KE1A:   GHI     R9
        PHI     R7
        GLO     R9
        PLO     R7
        BR      KE1
KE2:    LDI     VHN             ; no going back past it: the bytes kept there may be from before
        PLO     RA
        LDI     0
        STR     RA
        GHI     R9
        STXD
        GLO     R9
        STXD
        SEP     R4
        DW      NOLIST
        LDI     VPH             ; between instructions: the next one may be new
        PLO     RA
        LDN     RA
        BNZ     KE3
        SEP     R4
        DW      STILL
KE3:    IRX
        LDXA
        PLO     R7
        LDX
        PHI     R7
        SMI     SBN
        LBDF    LOOP            ; (the sandbox's end)
        LDI     VBK + 1         ; nothing on this line: done
        PLO     RA
        LDN     RA
        STR     R2
        GLO     R7
        XOR
        LBZ     LOOP
        LDI     VBK
        PLO     RA
        GHI     R7
        STR     RA
        INC     RA
        GLO     R7
        STR     RA
        SEP     R4
        DW      UPDATE
        LDI     VBK
        PLO     RA
        LDA     RA
        PHI     R7
        LDN     RA
        PLO     R7
        SEP     R4
        DW      ASKA
        DB      ' the next bytes, or Enter: ',0
        LBDF    LOOP
        LDI     VBK
        PLO     RA
        LDA     RA
        PHI     R7
        LDN     RA
        PLO     R7
        BR      KE0
; WINDOW: the memory window shows R7's 64 bytes (R7 kept)
WINDOW: GHI     R7
        ANI     SBN - 1
        PHI     R8
        LDI     VWB
        PLO     RA
        LDN     RA
        STR     R2
        GHI     R8
        XOR
        LBNZ    WI1
        INC     RA
        LDN     RA
        STR     R2
        GLO     R7
        ANI     0C0H
        XOR
        BZ      WI9
        DEC     RA
WI1:    GHI     R8
        STR     RA
        INC     RA
        GLO     R7
        ANI     0C0H
        STR     RA
NOMEM:  LOAD    RF, MSH + 1     ; every cell to be drawn again
        LDI     64
        PLO     RC
WI2:    LDI     0FFH
        STR     RF
        INC     RF
        INC     RF
        DEC     RC
        GLO     RC
        BNZ     WI2
WI9:    SEP     R5
; NOLIST: the listing made again
NOLIST: LDI     VLA
        PLO     RA
        LDI     0FFH
        STR     RA
        SEP     R5
; ASKA: ASK, with R7 before the text.
ASKA:   SEP     R4
        DW      AT
        DB      24,1
        SEP     R4
        DW      TPIN
        DB      1BH,'[0m',1BH,'[K',0
        SEP     R4
        DW      HX4
        BR      AK0
; ASK: the text after the call on the last row, then what is typed -> INL, a 0 after it, RB -> it. DF = 1: Esc.
ASK:    SEP     R4
        DW      AT
        DB      24,1
        SEP     R4
        DW      TPIN
        DB      1BH,'[0m',1BH,'[K',0
AK0:    LDA     R6
        BZ      AK1
        SEP     R4
        DW      TXB
        BR      AK0
AK1:    LOAD    R8, INL
        LDI     0
        PLO     R7              ; R7.0: its length
AK2:    SEP     R4
        DW      RKEY
        XRI     1BH
        BZ      AKESC
        GLO     RC
        XRI     0DH
        BZ      AK8
        GLO     RC
        XRI     08H
        BZ      AKB
        GLO     RC
        XRI     7FH
        BZ      AKB
        GLO     RC
        SMI     20H
        BNF     AK2
        GLO     RC
        ANI     80H
        BNZ     AK2
        GLO     R7
        XRI     25
        BZ      AK2
        GLO     RC
        STR     R8
        INC     R8
        INC     R7
        SEP     R4
        DW      TXB
        BR      AK2
AKB:    GLO     R7
        BZ      AK2
        DEC     R7
        DEC     R8
        SEP     R4
        DW      TPIN
        DB      8,' ',8,0
        BR      AK2
AK8:    LDI     0
        STR     R8
        SEP     R4
        DW      KEYS
        ADI     0               ; DF = 0
        LOAD    RB, INL
        SEP     R5
AKESC:  SEP     R4
        DW      KEYS
        SMI     0
        SEP     R5
; HEXIN: a hex number at RB -> R7, RB past it. DF = 1: none.
HEXIN:  LDN     RB
        XRI     ' '
        BNZ     HI1
        INC     RB
        BR      HEXIN
HI1:    LDI     0
        PHI     R7
        PLO     R7
        PLO     RC              ; RC.0: digits
HI2:    LDN     RB
        SMI     '0'
        BNF     HI8
        SMI     10
        BDF     HI3
        ADI     10
        BR      HI5
HI3:    LDN     RB
        ANI     0DFH
        SMI     'A'
        BNF     HI8
        SMI     6
        BDF     HI8
        ADI     16
HI5:    PHI     RC
        LDI     4               ; R7 x 16
        PLO     RD
HI6:    GLO     R7
        SHL
        PLO     R7
        GHI     R7
        SHLC
        PHI     R7
        DEC     RD
        GLO     RD
        BNZ     HI6
        GHI     RC
        STR     R2
        GLO     R7
        OR
        PLO     R7
        INC     RC
        INC     RB
        BR      HI2
HI8:    GLO     RC
        BZ      HI9
        ADI     0
        SEP     R5
HI9:    SMI     0
        SEP     R5
; ==== running with the screen off: to VBK, a key, or the end
SILENT: LDI     VRUN
        PLO     RA
        LDN     RA
        LBZ     SL8
        LDI     VP
        PLO     RA
        LDN     RA
        SEP     R4
        DW      GR
        LDI     VBK
        PLO     RA
        LDA     RA
        STR     R2
        GHI     R7
        XOR
        BNZ     SL1
        LDN     RA
        STR     R2
        GLO     R7
        XOR
        BNZ     SL1
        LDI     VPH
        PLO     RA
        LDN     RA
        BZ      SL8
SL1:    SEP     R4
        DW      RXPOLL
        SEP     R4
        DW      KEYIN
        BDF     SL7
        LDI     VTIX            ; the count, now and then
        PLO     RA
        LDN     RA
        ADI     1
        ANI     7FH
        STR     RA
        BNZ     BEAT
        SEP     R4
        DW      TITLEC
        BR      BEAT
SL7:    SEP     R4
        DW      RKEY
SL8:    LDI     VSIL
        PLO     RA
        LDI     0
        STR     RA
        LDI     VRUN
        PLO     RA
        LDI     0
        STR     RA
        SEP     R4
        DW      NOLIST
        SEP     R4
        DW      KEYS
        LBR     LOOP
; ==== one beat: a fetch, or an execute (or both: F)
BEAT:   LDI     VHALT
        PLO     RA
        LDN     RA
        BZ      BT1
        LDI     VRUN
        PLO     RA
        LDI     0
        STR     RA
        LOAD    R8, M_IDLE
        LBR     KMSG
BT1:    LDI     VPH
        PLO     RA
        LDN     RA
        BNZ     EXEC
; ---- FETCH: M(R(P)) -> I, N; R(P) + 1
        SEP     R4
        DW      PUSHH
        SEP     R4
        DW      CLRB
        LDI     VP
        PLO     RA
        LDN     RA
        SEP     R4
        DW      GR
        LDI     VIPC
        PLO     RA
        GHI     R7
        STR     RA
        INC     RA
        GLO     R7
        STR     RA
        LDI     VERR
        PLO     RA
        LDI     VP
        PLO     RF
        LDI     HIGH(VARS)
        PHI     RF
        LDN     RF
        STR     RA
        SEP     R4
        DW      PEEK
        LBDF    TRAP
        SEP     R4
        DW      SETOP
        LDI     VP
        PLO     RA
        LDN     RA
        SEP     R4
        DW      INCR
        LDI     VPH
        PLO     RA
        LDI     1
        STR     RA
        INC     RA
        STR     RA              ; (VSTG)
        LDI     VFD             ; a new instruction: its fetch is not on the screen yet
        PLO     RA
        LDI     0
        STR     RA
        LDI     VSIL
        PLO     RA
        LDN     RA
        BNZ     EXEC
        LDI     VFE
        PLO     RA
        LDN     RA
        LBNZ    LOOP
; ---- EXECUTE
EXEC:   LDI     VPH
        PLO     RA
        LDI     0
        STR     RA
        INC     RA
        LDI     2
        STR     RA
        SEP     R4
        DW      CLRB
        LDI     VCNT + 4        ; one more instruction (5 digits)
        PLO     RA
XC1:    LDN     RA
        ADI     1
        STR     RA
        XRI     '9' + 1
        BNZ     XC2
        LDI     '0'
        STR     RA
        DEC     RA
        GLO     RA
        XRI     VCNT - 1
        BNZ     XC1
XC2:    LDI     VOP
        PLO     RA
        LDN     RA
        SHR
        SHR
        SHR
        SHR
        PLO     RB
        LOAD    R8, XTAB
; JUMP: to the RB.0-th address of the table at R8 (from the main level)
JUMP:   GLO     RB
        SHL
        STR     R2
        GLO     R8
        ADD
        PLO     R8
        GHI     R8
        ADCI    0
        PHI     R8
        LOAD    RF, JMP + 1
        LDA     R8
        STR     RF
        INC     RF
        LDN     R8
        STR     RF
JMP:
        LBR     JUMP            ;L (its address is put in: always long)
XTAB:   DW      X0,X1,X2,X3,X4,X5,X6,X7,X8,X9,XA,XB,XC,XD,XE,XF
; XDONE: after every instruction. A jump to itself: a running program stops here.
XDONE:  LDI     VOP
        PLO     RA
        LDN     RA
        XRI     30H
        BZ      XD1
        XRI     30H XOR 0C0H
        BNZ     XD3
XD1:    LDI     VP
        PLO     RA
        LDN     RA
        SEP     R4
        DW      GR
        LDI     VIPC
        PLO     RA
        LDA     RA
        STR     R2
        GHI     R7
        XOR
        BNZ     XD3
        LDN     RA
        STR     R2
        GLO     R7
        XOR
        BNZ     XD3
        LDI     VRUN
        PLO     RA
        LDI     0
        STR     RA
        LOAD    R8, M_SELF
        SEP     R4
        DW      SETMS
XD3:    SEP     R4              ; the memory window to where the data was
        DW      FOLLOW
        LBR     LOOP
; SAY: the instruction's text is after the call
SAY:    LDI     VXT
        PLO     RA
        GHI     R6
        STR     RA
        INC     RA
        GLO     R6
        STR     RA
        LDI     VSTK
        PLO     RA
        LDA     RA
        PHI     R2
        LDN     RA
        PLO     R2
        BR      XDONE
; TRAP: the register VERR points outside: the instruction is taken back, and the program stops
TRAP:   LDI     VSTK
        PLO     RA
        LDA     RA
        PHI     R2
        LDN     RA
        PLO     R2
        LDI     VERR            ; "R5 holds 1234": put into the message (R7 = the address)
        PLO     RA
        LDN     RA
        SEP     R4
        DW      HDIG
        PLO     RB
        LOAD    R8, M_OUT + 1
        GLO     RB
        STR     R8
        LOAD    R8, M_OUTA
        GHI     R7
        SEP     R4
        DW      PUTX
        GLO     R7
        SEP     R4
        DW      PUTX
        LOAD    R8, M_OUT
TRP1:   SEP     R4
        DW      SETMS
        LDI     VRUN
        PLO     RA
        LDI     0
        STR     RA
        SEP     R4
        DW      POPH
        LBR     LOOP
PUTX:   PHI     RB              ; D in hex -> R8 up
        SHR
        SHR
        SHR
        SHR
        SEP     R4
        DW      HDIG
        STR     R8
        INC     R8
        GHI     RB
        ANI     0FH
        SEP     R4
        DW      HDIG
        STR     R8
        INC     R8
        SEP     R5
HDIG:   SMI     10
        BNF     HD1
        ADI     7
HD1:    ADI     3AH
        SEP     R5
; ==== the chip's parts
; CLRB: this beat's notes cleared; D, P and X as they are now kept
CLRB:   LDI     VRF
        PLO     RA
CB1:    LDI     0
        STR     RA
        INC     RA
        GLO     RA
        XRI     VBEND
        BNZ     CB1
        LDI     0FFH            ; VT1 VT2 VSRC
        STR     RA
        INC     RA
        STR     RA
        INC     RA
        STR     RA
        LDI     VD
        PLO     RA
        LDN     RA
        PLO     RF
        LDI     VP
        PLO     RA
        LDA     RA
        PHI     RF
        LDN     RA
        PLO     RD
        LDI     VOLD
        PLO     RA
        GLO     RF
        STR     RA
        INC     RA
        GHI     RF
        STR     RA
        INC     RA
        GLO     RD
        STR     RA
        SEP     R5
; SETOP: D = the opcode: kept, its length too
SETOP:  PLO     RB
        LDI     VOP
        PLO     RA
        GLO     RB
        STR     RA
        SEP     R4
        DW      LENOF
        PLO     RB
        LDI     VLEN
        PLO     RA
        GLO     RB
        STR     RA
        SEP     R5
; LENOF: D = an opcode -> its bytes, 1-3 (RF used)
LENOF:  PLO     RF
        ANI     0F0H
        XRI     30H
        LBZ     LN3
        XRI     30H XOR 0C0H
        LBZ     LNC
        XRI     0C0H XOR 70H
        BZ      LN7
        XRI     70H XOR 0F0H
        BNZ     LN1
        GLO     RF              ; F8-FD, FF: 2
        ANI     08H
        BZ      LN1
        GLO     RF
        XRI     0FEH
        BZ      LN1
LN2:    LDI     2
        SEP     R5
LN1:    LDI     1
        SEP     R5
LN3:    GLO     RF              ; (38, SKP: 1)
        XRI     38H
        BZ      LN1
        BR      LN2
LNC:    GLO     RF              ; C0-C3, C9-CB: 3
        ANI     04H
        BNZ     LN1
        GLO     RF
        XRI     0C8H
        BZ      LN1
        LDI     3
        SEP     R5
LN7:    GLO     RF              ; 7C 7D 7F: 2
        ANI     0CH
        XRI     0CH
        BNZ     LN1
        GLO     RF
        XRI     7EH
        BZ      LN1
        BR      LN2
; GR: D = a register's number -> R7 = what it holds. PR: R7 into register D.
GR:     SHL
        PLO     RA
        LDA     RA
        PHI     R7
        LDN     RA
        PLO     R7
        SEP     R5
PR:     SHL
        PLO     RA
        GHI     R7
        STR     RA
        INC     RA
        GLO     R7
        STR     RA
        SEP     R5
; NN: D = N, the opcode's low half. VAL: D = the variable whose place is D.
NN:     LDI     VOP
        PLO     RA
        LDN     RA
        ANI     0FH
        SEP     R5
VAL:    PLO     RA
        LDN     RA
        SEP     R5
; PEEK: D = the byte at R7, DF = 0; outside the sandbox: 0, DF = 1 (RF used)
PEEK:   GHI     R7
        SMI     SBN
        BDF     PK9
        GHI     R7
        ADI     SBHI            ; (no carry: DF = 0)
        PHI     RF
        GLO     R7
        PLO     RF
        LDN     RF
        SEP     R5
PK9:    LDI     0
        SEP     R5
; INCR, DECR: register D up or down by 1, and marked as written. TOUCH: the marking.
INCR:   PLO     RB
        SEP     R4
        DW      GR
        INC     R7
        BR      IR1
DECR:   PLO     RB
        SEP     R4
        DW      GR
        DEC     R7
IR1:    GLO     RB
SETR:   PLO     RB              ; (SETR: R7 into register D, marked)
        SEP     R4
        DW      PR
        GLO     RB
TOUCH:  PLO     RF
        LDI     VT1
        PLO     RA
        LDN     RA
        XRI     0FFH
        BZ      TC1
        LDN     RA
        STR     R2
        GLO     RF
        XOR
        BZ      TC9
        INC     RA
TC1:    GLO     RF
        STR     RA
TC9:    SEP     R5
; SOURCE: register D is the one that points, or is read (cyan)
SOURCE: PLO     RF
        LDI     VSRC
        PLO     RA
        GLO     RF
        STR     RA
        SEP     R5
; RDR: D = the byte that register D points at (R7 = its address)
RDR:    PLO     RB
        SEP     R4
        DW      SOURCE
        LDI     VERR
        PLO     RA
        GLO     RB
        STR     RA
        SEP     R4
        DW      GR
        SEP     R4
        DW      PEEK
        LBDF    TRAP
        PLO     RF
        LDI     VRF
        PLO     RA
        LDI     1
        STR     RA
        INC     RA
        GHI     R7
        STR     RA
        INC     RA
        GLO     R7
        STR     RA
        INC     RA
        GLO     RF
        STR     RA
        SEP     R5
; IMM: D = the instruction's next byte, R(P) past it
IMM:    LDI     VP
        PLO     RA
        LDN     RA
        SEP     R4
        DW      RDR
        PHI     RB
        LDI     VP
        PLO     RA
        LDN     RA
        SEP     R4
        DW      INCR
        GHI     RB
        SEP     R5
; WRR: RB.1 into the byte that register D points at; the old one kept for B
WRR:    PLO     RB
        SEP     R4
        DW      SOURCE
        LDI     VERR
        PLO     RA
        GLO     RB
        STR     RA
        SEP     R4
        DW      GR
        SEP     R4
        DW      PEEK
        LBDF    TRAP
        STXD                    ; (RF = the byte's real place)
        GHI     RB
        STR     RF
        LDI     VWF
        PLO     RA
        LDI     1
        STR     RA
        INC     RA
        GHI     R7
        STR     RA
        INC     RA
        GLO     R7
        STR     RA
        INC     RA
        GHI     RB
        STR     RA
        LDI     VHP
        PLO     RA
        LDN     RA
        SMI     1
        ANI     0FH
        SEP     R4
        DW      HUP
        LDI     1
        STR     R8
        INC     R8
        GHI     R7
        STR     R8
        INC     R8
        GLO     R7
        STR     R8
        INC     R8
        IRX
        LDX
        STR     R8
        SEP     R5
; the same for X's register, and P's
RDX:    LDI     VX
        SEP     R4
        DW      VAL
        LBR     RDR
WRX:    LDI     VX
        SEP     R4
        DW      VAL
        LBR     WRR
INCX:   LDI     VX
        SEP     R4
        DW      VAL
        LBR     INCR
INCP:   LDI     VP
        SEP     R4
        DW      VAL
        LBR     INCR
SETP:   LDI     VP
        SEP     R4
        DW      VAL
        LBR     SETR
; SETD: D into the chip's D. SETBUS: the bus picture D.
SETD:   PLO     RF
        LDI     VD
        PLO     RA
        GLO     RF
        STR     RA
        LDI     VTD
        PLO     RA
        LDI     1
        STR     RA
        SEP     R5
SETBUS: PLO     RF
        LDI     VBUS
        PLO     RA
        GLO     RF
        STR     RA
        SEP     R5
; PACKXP: D = X and P in one byte
PACKXP: LDI     VX
        PLO     RA
        LDN     RA
        SHL
        SHL
        SHL
        SHL
        STR     R2
        LDI     VP
        PLO     RA
        LDN     RA
        OR
        SEP     R5
; EFS: D = the EF lines, for the condition RB.0. A press of the real button that is over already is there until it has
; been looked at once (EF4: 7)
EFS:    SEP     R4
        DW      POLLIN
        LDI     VEF
        PLO     RA
        GLO     RB
        ANI     07H
        XRI     07H
        BNZ     EF9
        LOAD    RF, VINP
        LDN     RF
        STR     R2
        LDI     0
        STR     RF
        LDN     RA
        PHI     RF
        LDN     R2
        XRI     2
        BNZ     EF8
        GHI     RF
        ANI     07H
        STR     RA
EF8:    GHI     RF
        SEP     R5
EF9:    LDN     RA
        SEP     R5
; COND: DF = 1 if condition D (0 always, 1 Q, 2 D = 0, 3 DF, 4-7 EF1-EF4; + 8 the opposite; 16 IE) holds; kept for the text
COND:   PLO     RB
        LDI     VCI
        PLO     RA
        GLO     RB
        STR     RA
        XRI     16
        BZ      CNIE
        GLO     RB
        ANI     07H
        BZ      CNYES
        SMI     1
        BZ      CNQ
        SMI     1
        BZ      CND
        SMI     1
        BZ      CNDF
        SEP     R4              ; EF1-EF4 (RB.0 AND 7: 4-7)
        DW      EFS
        PHI     RF
        GLO     RB
        ANI     07H
        SMI     3
        PLO     RF
CN1:    GHI     RF
        SHR
        PHI     RF
        DEC     RF
        GLO     RF
        BNZ     CN1
        LDI     0
        ADCI    0
        BR      CN8
CNIE:   LDI     VIE
        PLO     RA
        LDN     RA
        SHR
        SEP     R5
CNYES:  LDI     1
        BR      CN8
CNQ:    LDI     VQ
        BR      CN7
CNDF:   LDI     VDF
CN7:    PLO     RA
        LDN     RA
        BR      CN8
CND:    LDI     VD
        PLO     RA
        LDN     RA
        BZ      CNYES
        LDI     0
CN8:    PLO     RF              ; RF.0: 1 = it holds; + 8: turned round
        GLO     RB
        ANI     08H
        BZ      CN9
        GLO     RF
        XRI     1
        PLO     RF
CN9:    GLO     RF
        SHR
        SEP     R5
; ---- the last 16 steps
; HISTP: R8 = record D (x 48). HUP: R8 = its memory note (x 4: 1 = a byte was written, where (2), the old byte)
HISTP:  STR     R2
        SHL
        ADD
        PLO     RF
        SHR
        SHR
        SHR
        SHR
        ADI     HIGH(HIST)
        PHI     R8
        GLO     RF
        SHL
        SHL
        SHL
        SHL
        PLO     R8
        SEP     R5
HUP:    SHL
        SHL
        ADI     LOW(HU)
        PLO     R8
        LDI     HIGH(HU)
        ADCI    0
        PHI     R8
        SEP     R5
PUSHH:  LDI     VHP
        PLO     RA
        LDN     RA
        PLO     RB
        ADI     1
        ANI     0FH
        STR     RA
        LDI     VHN
        PLO     RA
        LDN     RA
        XRI     16
        BZ      PH1
        LDN     RA
        ADI     1
        STR     RA
PH1:    GLO     RB
        SEP     R4
        DW      HUP
        LDI     0
        STR     R8
        GLO     RB
        SEP     R4
        DW      HISTP
        LDI     0
        PLO     RA
PH2:    LDA     RA
        STR     R8
        INC     R8
        GLO     RA
        XRI     30H
        BNZ     PH2
        SEP     R5
POPH:   LDI     VHN
        PLO     RA
        LDN     RA
        SMI     1
        STR     RA
        LDI     VHP
        PLO     RA
        LDN     RA
        SMI     1
        ANI     0FH
        STR     RA
        PLO     RB
        SEP     R4
        DW      HISTP
        LDI     0
        PLO     RA
PO1:    LDA     R8
        STR     RA
        INC     RA
        GLO     RA
        XRI     30H
        BNZ     PO1
        GLO     RB
        SEP     R4
        DW      HUP
        LDA     R8
        LBZ     STILL
        LDA     R8
        PHI     R7
        LDA     R8
        PLO     R7
        SEP     R4
        DW      PEEK            ; (RF = its real place)
        LDN     R8
        STR     RF
        SEP     R4
        DW      WINDOW
        SEP     R4
        DW      NOLIST
        LBR     STILL
; FOLLOW: the memory window to a byte of data written or read (not the instruction's own)
FOLLOW: LDI     VWF
        PLO     RA
        LDA     RA
        BNZ     FO1
        LDI     VRF
        PLO     RA
        LDA     RA
        BZ      FO9
        LDI     VSRC            ; read through P: the instruction itself
        PLO     RA
        LDN     RA
        STR     R2
        LDI     VOLP
        PLO     RA
        LDN     RA
        XOR
        BZ      FO9
        LDI     VRA
        PLO     RA
FO1:    LDA     RA
        PHI     R7
        LDN     RA
        PLO     R7
        LBR     WINDOW
FO9:    SEP     R5

; ==== the instructions. Each: its work, then SAY and its text (the rule, T_NL, this time's numbers).
X0:     SEP     R4
        DW      NN
        BZ      XIDL
        SEP     R4
        DW      RDR
        SEP     R4
        DW      SETD
        LDI     1
        SEP     R4
        DW      SETBUS
        SEP     R4
        DW      SAY
        DB      'LDN',W_COP,W_BT,T_N,W_PTS,' at into D.',T_NL
        DB      T_N,' = ',T_A,' and the',W_BYT,' at ',T_A,W_IS,W_SOD,0
XIDL:   LDI     VHALT
        PLO     RA
        LDI     1
        STR     RA
        SEP     R4
        DW      SAY
        DB      'IDL: the 1802 stops and waits for an interrupt.',T_NL
        DB      'Press I to give it one.',0
X1:     SEP     R4
        DW      NN
        SEP     R4
        DW      INCR
        SEP     R4
        DW      SAY
        DB      'INC adds 1 to a whole 16-bit ',W_REG,', without using D.',T_NL
        DB      T_N,' = ',T_R,W_DDF,0
X2:     SEP     R4
        DW      NN
        SEP     R4
        DW      DECR
        SEP     R4
        DW      SAY
        DB      'DEC takes 1 from a whole 16-bit ',W_REG,', without using D.',T_NL
        DB      T_N,' = ',T_R,W_DDF,0
X4:     SEP     R4
        DW      NN
        SEP     R4
        DW      RDR
        SEP     R4
        DW      SETD
        SEP     R4
        DW      NN
        SEP     R4
        DW      INCR
        LDI     1
        SEP     R4
        DW      SETBUS
        SEP     R4
        DW      SAY
        DB      'LDA',W_COP,W_BT,T_N,W_PTS,' at into D, then ',T_N,' + 1.',T_NL
        DB      W_TB,W_IS,W_SOD,' ',T_N,W_MOV,'on to ',T_R,'.',0
X5:     LDI     VD
        PLO     RA
        LDN     RA
        PHI     RB
        SEP     R4
        DW      NN
        SEP     R4
        DW      WRR
        LDI     6
        SEP     R4
        DW      SETBUS
        SEP     R4
        DW      SAY
        DB      'STR stores D in memory, where ',T_N,W_PTS,'.',T_NL
        DB      T_N,' = ',T_A,', so the',W_BYT,' at ',T_A,W_BEC,T_V,'.',0
; ---- 6N: IRX, OUT, INP
X6:     SEP     R4
        DW      NN
        BZ      XIRX
        XRI     8
        LBZ     X68
        ANI     8
        BZ      XINP            ; (69-6F: bit 3 was set)
        SEP     R4              ; OUT
        DW      RDX
        PHI     RB
        LDI     VOUT
        PLO     RA
        GHI     RB
        STR     RA
        SEP     R4
        DW      NN
        PLO     RF
        LDI     VPORT
        PLO     RA
        GLO     RF
        STR     RA
        LDI     VTO
        PLO     RA
        LDI     1
        STR     RA
        SEP     R4
        DW      INCX
        LDI     4
        SEP     R4
        DW      SETBUS
        SEP     R4
        DW      SAY
        DB      'OUT sends',W_BT,T_X,W_XP,' at to a port, then ',T_X,' + 1.',T_NL
        DB      W_TB,', ',T_V,', goes to port ',T_PT,'. ',T_X,' = ',T_XR,'.',0
XIRX:   SEP     R4
        DW      INCX
        SEP     R4
        DW      SAY
        DB      'IRX adds 1 to the ',W_REG,' that X names.',T_NL
        DB      'X names ',T_X,', so ',T_X,' = ',T_XR,'.',0
XINP:   SEP     R4
        DW      POLLIN
        LDI     VSW
        PLO     RA
        LDN     RA
        PHI     RB
        SEP     R4
        DW      WRX
        LDI     VSW
        SEP     R4
        DW      VAL
        SEP     R4
        DW      SETD
        LDI     8
        SEP     R4
        DW      SETBUS
        SEP     R4
        DW      SAY
        DB      'INP reads a port into memory, where ',T_X,W_XP,', and into D.',T_NL
        DB      'Port ',T_PT,' gives ',T_V,' (the switches): the',W_BYT,' at ',T_A,' and D are ',T_D,'.',0
X68:    LOAD    R8, M_68        ; not an 1802 instruction: taken back
        LBR     TRP1
; ---- 7N
X7:     SEP     R4
        DW      NN
        PLO     RB
        LOAD    R8, X7TAB
        LBR     JUMP
X7TAB:  DW      XRET,XDIS,XLDXA,XSTXD,XALU,XALU,XSHR,XALU,XSAV,XMARK,XREQ,XSEQ,XALU,XALU,XSHL,XALU
XRET:   SEP     R4
        DW      XPBACK
        LDI     1
        STR     RA
        SEP     R4
        DW      SAY
        DB      'RET ends an interrupt: X, P from where ',T_X,W_PTS,', ',T_X,' + 1, IE = 1.',T_NL
        DB      W_TB,W_IS,': X = ',T_XN,', P = ',T_PN,'.',0
XDIS:   SEP     R4
        DW      XPBACK
        LDI     0
        STR     RA
        SEP     R4
        DW      SAY
        DB      'DIS is RET with IE = 0: X, P from memory where ',T_X,W_PTS,', ',T_X,' + 1.',T_NL
        DB      W_TB,W_IS,': X = ',T_XN,', P = ',T_PN,'.',0
XPBACK: SEP     R4
        DW      RDX
        PHI     RB
        SEP     R4
        DW      INCX
        LDI     VP
        PLO     RA
        GHI     RB
        ANI     0FH
        STR     RA
        INC     RA
        GHI     RB
        SHR
        SHR
        SHR
        SHR
        STR     RA
        LDI     5
        SEP     R4
        DW      SETBUS
        LDI     VIE
        PLO     RA
        SEP     R5
XLDXA:  SEP     R4
        DW      RDX
        SEP     R4
        DW      SETD
        SEP     R4
        DW      INCX
        LDI     1
        SEP     R4
        DW      SETBUS
        SEP     R4
        DW      SAY
        DB      'LDXA',W_COP,W_BT,T_X,W_XP,' at into D, then ',T_X,' + 1.',T_NL
        DB      W_TB,W_IS,W_SOD,' ',T_X,W_MOV,'on to ',T_XR,'.',0
XSTXD:  LDI     VD
        SEP     R4
        DW      VAL
        PHI     RB
        SEP     R4
        DW      WRX
        LDI     VX
        SEP     R4
        DW      VAL
        SEP     R4
        DW      DECR
        LDI     6
        SEP     R4
        DW      SETBUS
        SEP     R4
        DW      SAY
        DB      'STXD stores D where ',T_X,W_XP,', then ',T_X,' - 1: a push on the stack.',T_NL
        DB      W_TB,W_BEC,T_V,'. ',T_X,W_MOV,'down to ',T_XR,'.',0
XSAV:   LDI     VT
        SEP     R4
        DW      VAL
        PHI     RB
        SEP     R4
        DW      WRX
        LDI     7
        SEP     R4
        DW      SETBUS
        SEP     R4
        DW      SAY
        DB      'SAV stores T (the X and P from before) where ',T_X,W_XP,'.',T_NL
        DB      W_TB,W_BEC,T_V,'.',0
XMARK:  SEP     R4
        DW      PACKXP
        PHI     RB
        LDI     VT
        PLO     RA
        GHI     RB
        STR     RA
        LDI     2
        SEP     R4
        DW      WRR
        LDI     VP              ; X = P
        PLO     RA
        LDA     RA
        STR     RA
        LDI     2
        SEP     R4
        DW      DECR
        LDI     7
        SEP     R4
        DW      SETBUS
        SEP     R4
        DW      SAY
        DB      'MARK keeps X and P in T and where R2',W_PTS,'; then X = P, and R2 - 1.',T_NL
        DB      'T = ',T_T,', also stored at ',T_A,'. X = ',T_XN,'.',0
XREQ:   LDI     0
        BR      XQ
XSEQ:   LDI     1
XQ:     PLO     RF
        LDI     VQ
        PLO     RA
        GLO     RF
        STR     RA
        LBZ     XQ0
        SEP     R4
        DW      SAY
        DB      'SEQ sets Q, the 1802\'s own output pin.',T_NL
        DB      'Q = 1: the Q light is on.',0
XQ0:    SEP     R4
        DW      SAY
        DB      'REQ resets Q, the 1802\'s own output pin.',T_NL
        DB      'Q = 0: the Q light is off.',0
; ---- 8N-BN: D and the halves of a register
X8:     SEP     R4
        DW      HALF
        GLO     R7
        SEP     R4
        DW      SETD
        SEP     R4
        DW      SAY
        DB      'GLO',W_COP,' the low',W_HR,' into D.',T_NL
        DB      T_N,' = ',T_R,W_SOD,0
X9:     SEP     R4
        DW      HALF
        GHI     R7
        SEP     R4
        DW      SETD
        SEP     R4
        DW      SAY
        DB      'GHI',W_COP,' the high',W_HR,' into D.',T_NL
        DB      T_N,' = ',T_R,W_SOD,0
HALF:   SEP     R4              ; R7 = register N
        DW      NN
        SEP     R4
        DW      SOURCE
        SEP     R4
        DW      NN
        SEP     R4
        DW      GR
        LDI     9
        LBR     SETBUS
XA:     SEP     R4
        DW      HALFD
        PLO     R7
        SEP     R4
        DW      NN
        SEP     R4
        DW      SETR
        SEP     R4
        DW      SAY
        DB      'PLO puts D into the low',W_HR,'. The high half stays.',T_NL
        DB      'D = ',T_D,', so ',T_N,' = ',T_R,'.',0
XB:     SEP     R4
        DW      HALFD
        PHI     R7
        SEP     R4
        DW      NN
        SEP     R4
        DW      SETR
        SEP     R4
        DW      SAY
        DB      'PHI puts D into the high',W_HR,'. The low half stays.',T_NL
        DB      'D = ',T_D,', so ',T_N,' = ',T_R,'.',0
HALFD:  SEP     R4              ; R7 = register N, D = D
        DW      NN
        SEP     R4
        DW      GR
        LDI     10
        SEP     R4
        DW      SETBUS
        LDI     VD
        LBR     VAL
; ---- DN, EN
XD:     SEP     R4
        DW      NN
        PLO     RF
        LDI     VP
        PLO     RA
        GLO     RF
        STR     RA
        SEP     R4
        DW      SAY
        DB      'SEP makes another ',W_REG,' the program counter: a jump, or a call.',T_NL
        DB      'P = ',T_PN,'. The next instruction is where ',T_N,W_PTS,', ',T_R,'. ',T_P,' waits.',0
XE:     SEP     R4
        DW      NN
        PLO     RF
        LDI     VX
        PLO     RA
        GLO     RF
        STR     RA
        SEP     R4
        DW      SAY
        DB      'SEX picks the ',W_REG,' that ADD, OUT, STXD and others point with.',T_NL
        DB      'X = ',T_XN,', so M(X) is the',W_BYT,' ',T_N,W_PTS,' at, at ',T_R,'.',0
; ---- 3N: short branches
X3:     SEP     R4
        DW      NN
        XRI     8
        BZ      XSKP
        LDI     VP
        SEP     R4
        DW      VAL
        SEP     R4
        DW      RDR             ; R7 = where the byte is: its page is the one jumped in
        PHI     R9
        LDI     3
        SEP     R4
        DW      SETBUS
        SEP     R4
        DW      NN
        SEP     R4
        DW      COND
        BNF     X3N
        GHI     R9
        PLO     R7
        SEP     R4
        DW      SETP
        SEP     R4
        DW      SAY
        DB      T_M,W_JMP,'a place in the same 256-byte page.',T_NL
        DB      W_DDQ,'Yes: the low half is ',T_V,', so ',T_P,' = ',T_PC,'.',0
X3N:    SEP     R4
        DW      INCP
        SEP     R4
        DW      SAY
        DB      T_M,W_JMP,'a place in the same 256-byte page.',T_NL
        DB      W_DDQ,'No jump: go on to ',T_PC,'.',0
XSKP:   SEP     R4
        DW      INCP
        SEP     R4
        DW      SAY
        DB      'SKP skips the next',W_BYT,'.',T_NL
        DB      T_P,W_MOV,'past it, to ',T_PC,'.',0
; ---- CN: long branches, long skips, NOP
XC:     SEP     R4
        DW      NN
        XRI     4
        BZ      XNOP
        SEP     R4
        DW      NN
        XRI     8
        BZ      XLSKP
        SEP     R4
        DW      NN
        ANI     4
        BNZ     XLSK
        SEP     R4              ; a long branch: the address, high byte first
        DW      IMM
        PHI     R9
        LDI     VP
        SEP     R4
        DW      VAL
        SEP     R4
        DW      RDR
        PLO     R9
        LDI     3
        SEP     R4
        DW      SETBUS
        SEP     R4
        DW      NN
        SEP     R4
        DW      COND
        BNF     XCN
        GHI     R9
        PHI     R7
        GLO     R9
        PLO     R7
        SEP     R4
        DW      SETP
        SEP     R4
        DW      SAY
        DB      T_M,W_JMP,'any address in memory.',T_NL
        DB      W_DDQ,'Yes: ',T_P,' = ',T_PC,'.',0
XCN:    SEP     R4
        DW      INCP
        SEP     R4
        DW      SAY
        DB      T_M,W_JMP,'any address in memory.',T_NL
        DB      W_DDQ,'No jump: go on to ',T_PC,'.',0
XNOP:   SEP     R4
        DW      SAY
        DB      'NOP does nothing. It takes 3 machine cycles: useful in timing.',0
XLSKP:  LDI     0
        BR      XLS1
XLSK:   SEP     R4              ; C5-C7: not Q, D, DF; CC: IE; CD-CF: Q, D, DF
        DW      NN
        ANI     0BH             ; (without the 4)
        XRI     8
        BNZ     XLS1
        LDI     16
XLS1:   SEP     R4
        DW      COND
        BNF     XLSN
        SEP     R4
        DW      INCP
        SEP     R4
        DW      INCP
        SEP     R4
        DW      SAY
        DB      T_M,W_SK,T_NL
        DB      W_DDQ,'Yes: ',T_P,W_MOV,'past them, to ',T_PC,'.',0
XLSN:   SEP     R4
        DW      SAY
        DB      T_M,W_SK,T_NL
        DB      W_DDQ,'No: go on to ',T_PC,'.',0
; ---- FN
XF:     SEP     R4
        DW      NN
        PLO     RB
        LOAD    R8, XFTAB
        LBR     JUMP
XFTAB:  DW      XLDX,XALU,XALU,XALU,XALU,XALU,XSHR,XALU,XLDI,XALU,XALU,XALU,XALU,XALU,XSHL,XALU
XLDX:   SEP     R4
        DW      RDX
        SEP     R4
        DW      SETD
        LDI     1
        SEP     R4
        DW      SETBUS
        SEP     R4
        DW      SAY
        DB      'LDX',W_COP,W_BT,T_X,W_XP,' at into D.',T_NL
        DB      T_X,' = ',T_A,' and the',W_BYT,' at ',T_A,W_IS,W_SOD,0
XLDI:   SEP     R4
        DW      IMM
        SEP     R4
        DW      SETD
        LDI     1
        SEP     R4
        DW      SETBUS
        SEP     R4
        DW      SAY
        DB      'LDI puts the',W_BYT,' after the opcode into D.',T_NL
        DB      'That',W_BYT,', at ',T_A,',',W_IS,W_SOD,' ',T_P,W_MOV,'past it, to ',T_PC,'.',0
; the ALU: F1-F5 F7 F9-FD FF, and with DF 74 75 77 7C 7D 7F. The low 3 bits: 1 OR 2 AND 3 XOR 4 + 5 M - D 7 D - M; 8: the
; next byte, not M(R(X))
XALU:   SEP     R4
        DW      NN
        ANI     8
        LBNZ    XU1
        SEP     R4
        DW      RDX
        BR      XU2
XU1:    SEP     R4
        DW      IMM
XU2:    PHI     R9              ; R9.1 = M, R9.0 = D
        LDI     VD
        SEP     R4
        DW      VAL
        PLO     R9
        LDI     2
        SEP     R4
        DW      SETBUS
        SEP     R4
        DW      NN
        ANI     7
        XRI     5               ; M - D: M first
        BNZ     XU3
        GLO     R9
        PLO     RF
        GHI     R9
        PLO     R9
        GLO     RF
        PHI     R9
XU3:    LDI     VAA             ; R9.0 = A, R9.1 = B
        PLO     RA
        GLO     R9
        STR     RA
        INC     RA
        GHI     R9
        STR     RA
        STR     R2              ; M(R2) = B (no call until the sum is done)
        LDI     VDF             ; the carry in: DF for 7N; for FN 0 (a sum) or 1 (a subtraction: no borrow)
        PLO     RA
        LDN     RA
        PLO     RF
        LDI     VOP
        PLO     RA
        LDN     RA
        ANI     80H
        BZ      XU4
        LDN     RA
        ANI     1               ; (FD, FF, F5, F7 are odd; FC, F4 even)
        PLO     RF
XU4:    LDN     RA
        ANI     7
        PHI     RF
        SMI     4
        BZ      XUADD
        BDF     XUSUB
        GHI     RF
        SMI     2
        BZ      XUAND
        BDF     XUXOR
        GLO     R9
        OR
        PHI     RF
        LDI     '|'
        BR      XULOG
XUAND:  GLO     R9
        AND
        PHI     RF
        LDI     '&'
        BR      XULOG
XUXOR:  GLO     R9
        XOR
        PHI     RF
        LDI     '^'
XULOG:  PLO     RF              ; RF.0 = the sign, RF.1 = the result
        LDI     VAO
        PLO     RA
        GLO     RF
        STR     RA
        LDI     VAR
        PLO     RA
        GHI     RF
        STR     RA
        SEP     R4
        DW      SETD
        BR      XUTXT
XUADD:  GLO     RF
        SHR                     ; DF = the carry in
        GLO     R9
        ADC
        PHI     RF
        LDI     '+'
        BR      XUDF
XUSUB:  GLO     RF
        SHR
        GLO     R9
        SMB
        PHI     RF
        LDI     '-'
XUDF:   STR     R2              ; (LDI and STR keep DF)
        LDI     0
        ADCI    0
        PLO     R9              ; R9.0 = DF after
        LDI     VAO
        PLO     RA
        LDN     R2
        STR     RA
        LDI     VAC
        PLO     RA
        GLO     RF
        STR     RA
        LDI     VAR
        PLO     RA
        GHI     RF
        STR     RA
        SEP     R4
        DW      SETD
XUSDF:  LDI     VDF
        PLO     RA
        GLO     R9
        STR     RA
        LDI     VTDF
        PLO     RA
        LDI     1
        STR     RA
XUTXT:  SEP     R4              ; the text: by the low 3 bits, 7N's after FN's
        DW      NN
        ANI     7
        PLO     RB
        LDI     VOP
        PLO     RA
        LDN     RA
        ANI     80H
        BNZ     XT1
        GLO     RB              ; 7N: 8, 9, 11
        ADI     4
        PLO     RB
XT1:    LOAD    R8, XUTAB
        LBR     JUMP
XUTAB:  DW      XUTXT,XOR1,XAND1,XXOR1,XADD1,XSD1,XUTXT,XSM1,XADC1,XSDB1,XUTXT,XSMB1
XOR1:   SEP     R4
        DW      SAY
        DB      T_M,': D = D OR ',T_SR,'. A bit is 1 if either one is.',T_NL
        DB      T_S,W_DST,0
XAND1:  SEP     R4
        DW      SAY
        DB      T_M,': D = D AND ',T_SR,'. A bit is 1 if both are.',T_NL
        DB      T_S,W_DST,0
XXOR1:  SEP     R4
        DW      SAY
        DB      T_M,': D = D XOR ',T_SR,'. A bit is 1 if they differ.',T_NL
        DB      T_S,W_DST,' (0 means they were equal.)',0
XADD1:  SEP     R4
        DW      SAY
        DB      T_M,': D = D + ',T_SR,'. DF is the carry.',T_NL,T_S,'. ',T_Y,0
XADC1:  SEP     R4
        DW      SAY
        DB      T_M,': D = D + ',T_SR,' + DF, the carry from before.',T_NL,T_S,'. ',T_Y,0
XSD1:   SEP     R4
        DW      SAY
        DB      T_M,': D = ',T_SR,' - D.',T_NL,T_S,'. ',T_Y,0
XSDB1:  SEP     R4
        DW      SAY
        DB      T_M,': D = ',T_SR,' - D, and 1 less if DF was 0.',T_NL,T_S,'. ',T_Y,0
XSM1:   SEP     R4
        DW      SAY
        DB      T_M,': D = D - ',T_SR,'.',T_NL,T_S,'. ',T_Y,0
XSMB1:  SEP     R4
        DW      SAY
        DB      T_M,': D = D - ',T_SR,', and 1 less if DF was 0.',T_NL,T_S,'. ',T_Y,0
; the shifts: 0 comes in (F6 FE), or DF (76 7E)
XSHR:   SEP     R4
        DW      SHIN            ; DF = what comes in, D = D
        SHRC
        PHI     RF
        LDI     '>'
        BR      XSH2
XSHL:   SEP     R4
        DW      SHIN
        SHLC
        PHI     RF
        LDI     '<'
XSH2:   STR     R2
        LDI     0
        ADCI    0
        PLO     R9
        LDI     VAO
        PLO     RA
        LDN     R2
        STR     RA
        LDI     VAR
        PLO     RA
        GHI     RF
        STR     RA
        SEP     R4
        DW      SETD
        LDI     VDF
        PLO     RA
        GLO     R9
        STR     RA
        LDI     VTDF
        PLO     RA
        LDI     1
        STR     RA
        LDI     VOP
        PLO     RA
        LDN     RA
        XRI     0F6H
        BZ      XSH3
        XRI     0F6H XOR 76H
        LBZ     XSH4
        XRI     76H XOR 0FEH
        LBZ     XSH5
        SEP     R4
        DW      SAY
        DB      'SHLC moves D left through DF: the old DF',W_CI,'right.',T_NL
        DB      T_O,W_BEC,T_D,'. The top bit',W_GDF,0
XSH3:   SEP     R4
        DW      SAY
        DB      'SHR moves',W_OPL,'right: D / 2. A 0',W_CI,'left.',T_NL
        DB      T_O,W_BEC,T_D,'. The lowest bit',W_GDF,0
XSH4:   SEP     R4
        DW      SAY
        DB      'SHRC moves D right through DF: the old DF',W_CI,'left.',T_NL
        DB      T_O,W_BEC,T_D,'. The lowest bit',W_GDF,0
XSH5:   SEP     R4
        DW      SAY
        DB      'SHL moves',W_OPL,'left: D x 2. A 0',W_CI,'right.',T_NL
        DB      T_O,W_BEC,T_D,'. The top bit',W_GDF,0
SHIN:   LDI     VOP
        PLO     RA
        LDN     RA
        ANI     80H
        BNZ     SI1
        LDI     VDF
        PLO     RA
        LDN     RA
SI0:    PLO     RF
        LDI     VAC
        PLO     RA
        GLO     RF
        STR     RA
        LDI     VD
        PLO     RA
        LDN     RA
        PHI     RF
        LDI     VAA
        PLO     RA
        GHI     RF
        STR     RA
        GLO     RF
        SHR
        GHI     RF
        SEP     R5
SI1:    LDI     0
        BR      SI0

; ==== the screen
; AT: the cursor to the row and column after the call. ATR8: to row R8.1, column R8.0.
AT:     LDA     R6
        PHI     R8
        LDA     R6
        PLO     R8
ATR8:   LDI     1BH
        SEP     R4
        DW      TXB
        LDI     '['
        SEP     R4
        DW      TXB
        GHI     R8
        SEP     R4
        DW      PD2
        LDI     ';'
        SEP     R4
        DW      TXB
        GLO     R8
        SEP     R4
        DW      PD2
        LDI     'H'
        LBR     TXB
; PD2: D (0-99) in decimal
PD2:    PLO     RC
        LDI     0
        PHI     RC
P21:    GLO     RC
        SMI     10
        BNF     P22
        PLO     RC
        GHI     RC
        ADI     1
        PHI     RC
        BR      P21
P22:    GHI     RC
        BZ      P23
        ADI     '0'
        SEP     R4
        DW      TXB
P23:    GLO     RC
        ADI     '0'
        LBR     TXB
; HX4: R7 in hex. HX2: D. HX1: D's low half.
HX4:    GHI     R7
        SEP     R4
        DW      HX2
        GLO     R7
HX2:    PLO     RC
        SHR
        SHR
        SHR
        SHR
        SEP     R4
        DW      HX1
        GLO     RC
HX1:    ANI     0FH
        SEP     R4
        DW      HDIG
        LBR     TXB
; BIN: D as 0011 1100
BIN:    PHI     RC
        LDI     8
        PLO     RC
BN1:    GLO     RC
        XRI     4
        BNZ     BN2
        LDI     ' '
        SEP     R4
        DW      TXB
BN2:    GHI     RC
        SHL
        PHI     RC
        LDI     '0'
        ADCI    0
        SEP     R4
        DW      TXB
        DEC     RC
        GLO     RC
        BNZ     BN1
        SEP     R5
; TPIN: the text after the call. TSTR: the text at R8.
TPIN:   LDA     R6
        BZ      TP9
        SEP     R4
        DW      TXB
        BR      TPIN
TP9:    SEP     R5
TSTR:   LDA     R8
        BZ      TP9
        SEP     R4
        DW      TXB
        DEC     R8              ; (a LF: a CR after it)
        LDA     R8
        XRI     0AH
        BNZ     TSTR
        LDI     0DH
        SEP     R4
        DW      TXB
        BR      TSTR
; SPC: D spaces
SPC:    PLO     RC
SP1:    LDI     ' '
        SEP     R4
        DW      TXB
        DEC     RC
        GLO     RC
        BNZ     SP1
        SEP     R5
; SETA: colour D, if it is not in force
SETN:   LDI     CNORM
SETA:   PLO     RC
        LDI     VAT
        PLO     RA
        LDN     RA
        STR     R2
        GLO     RC
        XOR
        BZ      TP9
        GLO     RC
        STR     RA
        SEP     R4
        DW      TPIN
        DB      1BH,'[0',0
        GLO     RC              ; 8 bytes each in SGRT
        SHL
        SHL
        SHL
        ADI     LOW(SGRT)
        PLO     RC
        LDI     HIGH(SGRT)
        ADCI    0
        PHI     RC
SA1:    LDA     RC
        BZ      SA2
        SEP     R4
        DW      TXB
        BR      SA1
SA2:    LDI     'm'
        LBR     TXB
SGRT:   DB      0,0,0,0,0,0,0,0
        DB      ';1;32',0,0,0   ; the instruction: green, bold
        DB      ';4;36',0,0,0   ; read: cyan, underlined
        DB      ';33;7',0,0,0   ; changed: yellow, reversed (each can be told on a terminal with no colours)
        DB      ';7',0,0,0,0,0,0
        DB      ';1',0,0,0,0,0,0
        DB      ';1;31',0,0,0
; ---- all of it: the frame, and nothing remembered of what was shown
FRAME:  LOAD    RF, RSH
        LDI     80H             ; RSH, FSH
        PLO     RC
FR1:    LDI     0FFH
        STR     RF
        INC     RF
        DEC     RC
        GLO     RC
        BNZ     FR1
        SEP     R4
        DW      NOMEM
        SEP     R4
        DW      NOLIST
        LDI     VAT
        PLO     RA
        LDI     CNORM
        STR     RA
        LDI     VALUS
        PLO     RA
        LDI     0
        STR     RA
        INC     RA
        STR     RA              ; (VMSS)
        SEP     R4
        DW      TPIN
        DB      1BH,'[0m',1BH,'[2J',0
        LDI     HIGH(VARS)
        PHI     RA
        LDI     VFD
        PLO     RA
        LDI     0
        STR     RA
        LDI     2
        PHI     R8
FR2:    LDI     19
        PLO     R8
        SEP     R4
        DW      ATR8
        LDI     '|'
        SEP     R4
        DW      TXB
        LDI     50
        PLO     R8
        SEP     R4
        DW      ATR8
        LDI     '|'
        SEP     R4
        DW      TXB
        GHI     R8
        ADI     1
        PHI     R8
        XRI     19
        BNZ     FR2
        LOAD    R8, FRT
        SEP     R4
        DW      TSTR
        BR      KEYS
; KEYS: the last row
KEYS:   SEP     R4
        DW      SETN
        SEP     R4
        DW      TPIN
        DB      1BH,'[24;1H',1BH,'[K',1BH,'[7m Space',1BH,'[0m step ',1BH,'[7m B',1BH,'[0m back '
        DB      1BH,'[7m R',1BH,'[0m run ',1BH,'[7m + -',1BH,'[0m speed ',1BH,'[7m F',1BH,'[0m fetch '
        DB      1BH,'[7m L',1BH,'[0m reload ',1BH,'[7m ?',1BH,'[0m keys ',1BH,'[7m Esc',1BH,'[0m quit',0
        SEP     R5
; ---- what has changed
UPDATE: SEP     R4
        DW      TITLE
        SEP     R4
        DW      REGS
        SEP     R4
        DW      POLLIN
        SEP     R4
        DW      CHIP
        SEP     R4
        DW      POLLIN
        SEP     R4
        DW      LIST
        SEP     R4
        DW      POLLIN
        SEP     R4
        DW      MEMW
        SEP     R4
        DW      POLLIN
        SEP     R4
        DW      WORDS
        SEP     R4
        DW      SETN
        SEP     R4
        DW      AT
        DB      24,79
        SEP     R5
; the top row
TITLE:  LDI     CREV
        SEP     R4
        DW      SETA
        LOAD    R7, FSH + 44    ; (value: run, speed; fetch: only when one changes)
        LDI     VRUN
        PLO     RA
        LDN     RA
        SHL
        SHL
        SHL
        SHL
        STR     R2
        LDI     VSPD
        PLO     RA
        LDN     RA
        OR
        STR     R2
        LDN     R7
        XOR
        BZ      TITLEC
        LDN     R2
        STR     R7
        SEP     R4
        DW      TPIN
        DB      1BH,'[H XRAY  the inside of an 1802    ',0
        LDI     VLES
        PLO     RA
        LDN     RA
        BZ      TI1
        LOAD    R8, LESB        ; (one's own code: the record's name)
        LDN     RA
        XRI     80H
        BZ      TI2
        XRI     80H XOR 0
        ADI     '0'
        PLO     RB
        SEP     R4
        DW      TPIN
        DB      'Lesson ',0
        GLO     RB
        SEP     R4
        DW      TXB
        BR      TI3
TI1:    LOAD    R8, NAMEB       ; the name's last 14
TI1A:   LDA     R8
        BNZ     TI1A
        LDI     15
        PLO     RB
        DEC     R8
TI1B:   GLO     R8
        XRI     LOW(NAMEB)
        BNZ     TI1C
        GHI     R8
        XRI     HIGH(NAMEB)
        BZ      TI2
TI1C:   DEC     RB
        GLO     RB
        BZ      TI2
        DEC     R8
        LDN     R8
        XRI     '/'
        BNZ     TI1B
        INC     R8              ; (from its last / on)
TI2:    SEP     R4
        DW      TSTR
TI3:    SEP     R4
        DW      TPIN
        DB      1BH,'[K',1BH,'[1;49H',0
        LDI     VRUN
        PLO     RA
        LDN     RA
        BZ      TI4
        SEP     R4
        DW      TPIN
        DB      'RUNNING ',0
        BR      TI5
TI4:    SEP     R4
        DW      TPIN
        DB      'STOPPED ',0
TI5:    SEP     R4
        DW      TPIN
        DB      ' speed ',0
        LDI     VSPD
        PLO     RA
        LDN     RA
        SEP     R4
        DW      HX1
        SEP     R4
        DW      TPIN
        DB      '  steps       ',0
TITLEC: LDI     CREV
        SEP     R4
        DW      SETA
        SEP     R4
        DW      AT
        DB      1,73
        LDI     VCNT
        PLO     RA
        LDI     5
        PLO     RB
TI6:    LDA     RA
        SEP     R4
        DW      TXB
        DEC     RB
        GLO     RB
        BNZ     TI6
        SEP     R5
; the registers: R9.0 = the number, RSH's 5 bytes at RB
REGS:   LDI     0
        PLO     R9
        LOAD    RB, RSH
RG1:    GLO     R9
        SEP     R4
        DW      GR
        LDI     0               ; R8.0 = P (1), X (2), outside the sandbox (4)
        PLO     R8
        LDI     VP
        PLO     RA
        GLO     R9
        STR     R2
        LDA     RA
        XOR
        BNZ     RG2
        LDI     1
        PLO     R8
RG2:    LDN     RA
        XOR
        BNZ     RG3
        GLO     R8
        ORI     2
        PLO     R8
RG3:    SEP     R4
        DW      PEEK
        PLO     RC              ; RC.0 = M(R)
        BNF     RG4
        GLO     R8
        ORI     4
        PLO     R8
RG4:    LDI     VT1             ; R8.1 = its colour
        PLO     RA
        LDI     CYEL
        PHI     R8
        GLO     R9
        STR     R2
        LDA     RA
        XOR
        BZ      RG5
        LDA     RA
        XOR
        BZ      RG5
        LDI     CCYN
        PHI     R8
        LDN     RA
        XOR
        BZ      RG5
        LDI     CNORM
        PHI     R8
RG5:    LDI     0               ; anything different from the screen? (the 5 bytes kept)
        PHI     RC
        SEP     R4
        DW      RGCMP
        BZ      RG9
        GLO     R9              ; draw it
        ADI     3
        PHI     RF
        GLO     R8
        STXD
        GHI     R8
        STXD
        GLO     RC
        STXD
        GHI     RF
        PHI     R8
        LDI     2
        PLO     R8
        SEP     R4
        DW      SETN
        SEP     R4
        DW      ATR8
        LDI     'R'
        SEP     R4
        DW      TXB
        GLO     R9
        SEP     R4
        DW      HX1
        LDI     ' '
        SEP     R4
        DW      TXB
        IRX
        LDXA
        PLO     RF              ; (kept in R8 again: colour, marks; the byte on the stack)
        LDXA
        PHI     R8
        LDX
        PLO     R8
        GLO     RF
        STXD
        GHI     R8
        SEP     R4
        DW      SETA
        SEP     R4
        DW      HX4
        SEP     R4
        DW      SETN
        LDI     ' '
        SEP     R4
        DW      TXB
        LDI     CGRN
        SEP     R4
        DW      SETA
        GLO     R8
        ANI     1
        BZ      RG6
        LDI     'P' XOR ' '
RG6:    XRI     ' '
        SEP     R4
        DW      TXB
        LDI     CCYN
        SEP     R4
        DW      SETA
        GLO     R8
        ANI     2
        BZ      RG7
        LDI     'X' XOR ' '
RG7:    XRI     ' '
        SEP     R4
        DW      TXB
        SEP     R4
        DW      SETN
        SEP     R4
        DW      TPIN
        DB      ' > ',0
        IRX
        GLO     R8
        ANI     4
        BNZ     RG8
        LDX
        SEP     R4
        DW      HX2
        BR      RG9
RG8:    SEP     R4
        DW      TPIN
        DB      '--',0
RG9:    INC     R9
        GLO     R9
        XRI     16
        LBNZ    RG1
        SEP     R5
; RGCMP: R7, R8.0, RC.0, R8.1 against the 5 bytes at RB, and into them; RB past them. D = 0: the same
RGCMP:  GHI     R7
        SEP     R4
        DW      RGC1
        GLO     R7
        SEP     R4
        DW      RGC1
        GLO     R8
        SEP     R4
        DW      RGC1
        GLO     RC
        SEP     R4
        DW      RGC1
        GHI     R8
        SEP     R4
        DW      RGC1
        GHI     RC
        SEP     R5
RGC1:   STR     R2
        LDN     RB
        XOR
        BZ      RGC2
        LDN     R2
        STR     RB
        LDI     1
        PHI     RC
RGC2:   INC     RB
        SEP     R5
; ---- the chip: the beat, the bus, the fields, the ALU
CHIP:   LDI     VSTG
        PLO     RA
        LDN     RA
        PLO     R9
        SEP     R4
        DW      AT
        DB      3,22
        GLO     R9
        XRI     1
        SEP     R4
        DW      BOX
        SEP     R4
        DW      TPIN
        DB      ' 1 FETCH ',0
        SEP     R4
        DW      SETN
        SEP     R4
        DW      TPIN
        DB      ' > ',0
        GLO     R9
        XRI     2
        SEP     R4
        DW      BOX
        SEP     R4
        DW      TPIN
        DB      ' 2 EXECUTE ',0
; I and N, and the instruction
        SEP     R4
        DW      SETN
        SEP     R4
        DW      AT
        DB      5,22
        SEP     R4
        DW      TPIN
        DB      'I ',0
        GLO     R9
        XRI     1
        BNZ     CH1
        LDI     CYEL            ; (a fetch: they have just changed)
        BR      CH2
CH1:    LDI     CNORM
CH2:    PLO     R9              ; R9.0 = their colour
        SEP     R4
        DW      SETA
        LDI     VOP
        PLO     RA
        LDN     RA
        SHR
        SHR
        SHR
        SHR
        SEP     R4
        DW      HX1
        SEP     R4
        DW      SETN
        SEP     R4
        DW      TPIN
        DB      '  N ',0
        GLO     R9
        SEP     R4
        DW      SETA
        LDI     VOP
        PLO     RA
        LDN     RA
        SEP     R4
        DW      HX1
        SEP     R4
        DW      SETN
        LDI     14
        SEP     R4
        DW      SPC
        SEP     R4
        DW      AT
        DB      5,35
        LDI     CGRN
        SEP     R4
        DW      SETA
        LDI     VIPC
        PLO     RA
        LDA     RA
        PHI     R7
        LDN     RA
        PLO     R7
        SEP     R4
        DW      DISP
        SEP     R4
        DW      BUSP
        SEP     R4
        DW      FIELDS
        LBR     ALUP
BOX:    BZ      BX1             ; D = 0: this beat is the one shown
        LDI     CNORM
        LBR     SETA
BX1:    LDI     CREV
        LBR     SETA
; the bus: row 7 the address, row 8 the byte
BUSP:   SEP     R4
        DW      SETN
        SEP     R4
        DW      AT
        DB      7,22
        LDI     27
        SEP     R4
        DW      SPC
        SEP     R4
        DW      AT
        DB      8,22
        LDI     27
        SEP     R4
        DW      SPC
        LDI     VSTG
        PLO     RA
        LDN     RA
        LBZ     BU9
        XRI     1
        BNZ     BU2
        SEP     R4              ; a fetch
        DW      AT
        DB      7,22
        LDI     VOLP
        SEP     R4
        DW      BUREG
        LDI     VIPC
        SEP     R4
        DW      BUADR
        SEP     R4
        DW      AT
        DB      8,22
        SEP     R4
        DW      TPIN
        DB      'I,N <---- ',0
        LDI     CGRN
        SEP     R4
        DW      SETA
        LDI     VOP
        SEP     R4
        DW      VAL
        LBR     BUEND
BU2:    LDI     VBUS
        SEP     R4
        DW      VAL
        LBZ     BU9
        PLO     R9
        SMI     9
        LBDF    BU5
        SEP     R4              ; a byte read or written
        DW      AT
        DB      7,22
        LDI     VSRC
        SEP     R4
        DW      BUREG
        GLO     R9
        SMI     6
        LDI     VRA
        BNF     BU3
        LDI     VWA
BU3:    SEP     R4
        DW      BUADR
        SEP     R4
        DW      AT
        DB      8,22
        SEP     R4
        DW      BUNAM
        GLO     R9
        SMI     6
        BDF     BU4
        SEP     R4
        DW      TPIN
        DB      ' <---- ',0
        LDI     CCYN
        SEP     R4
        DW      SETA
        LDI     VRV
        SEP     R4
        DW      VAL
BUEND:  SEP     R4
        DW      HX2
        SEP     R4
        DW      SETN
        SEP     R4
        DW      TPIN
        DB      ' <- MEMORY',0
BU9:    SEP     R5
BU4:    SEP     R4
        DW      TPIN
        DB      ' ----> ',0
        LDI     CYEL
        SEP     R4
        DW      SETA
        LDI     VWV
        SEP     R4
        DW      VAL
        SEP     R4
        DW      HX2
        SEP     R4
        DW      SETN
        SEP     R4
        DW      TPIN
        DB      ' -> MEMORY',0
        SEP     R5
BU5:    SEP     R4              ; inside the chip: a register's half and D
        DW      AT
        DB      7,22
        SEP     R4
        DW      TPIN
        DB      '(memory is not used)',0
        SEP     R4
        DW      AT
        DB      8,22
        GLO     R9
        XRI     9
        BNZ     BU6
        SEP     R4
        DW      BUHLF
        SEP     R4
        DW      BUD
        SEP     R4
        DW      TPIN
        DB      ' D',0
        SEP     R5
BU6:    SEP     R4
        DW      TPIN
        DB      'D',0
        SEP     R4
        DW      BUD
        LDI     ' '
        SEP     R4
        DW      TXB
        BR      BUHLF
BUD:    SEP     R4
        DW      TPIN
        DB      ' ----> ',0
        LDI     VD
        SEP     R4
        DW      VAL
        SEP     R4
        DW      HX2
        SEP     R4
        DW      TPIN
        DB      ' ---->',0
        SEP     R5
BUHLF:  LDI     'R'             ; "R5.0", low; "R5.1", high (9N, BN: odd)
        SEP     R4
        DW      TXB
        LDI     VOP
        SEP     R4
        DW      VAL
        PHI     RB
        SEP     R4
        DW      HX1
        LDI     '.'
        SEP     R4
        DW      TXB
        GHI     RB
        SHR
        SHR
        SHR
        SHR
        ANI     1
        LBR     HX1
BUREG:  SEP     R4              ; "R5  ----> " the register in variable D
        DW      VAL
        PHI     RB
        LDI     'R'
        SEP     R4
        DW      TXB
        GHI     RB
        SEP     R4
        DW      HX1
        SEP     R4
        DW      TPIN
        DB      '  ----> ',0
        SEP     R5
BUADR:  PLO     RA              ; "0012 -> MEMORY" the address in variable D
        LDA     RA
        PHI     R7
        LDN     RA
        PLO     R7
        SEP     R4
        DW      HX4
        SEP     R4
        DW      TPIN
        DB      ' -> MEMORY',0
        SEP     R5
BUNAM:  GLO     R9              ; the end inside the chip, by VBUS: 3 letters
        SMI     1
        STR     R2
        SHL
        ADD
        ADI     LOW(BUST)
        PLO     R8
        LDI     HIGH(BUST)
        ADCI    0
        PHI     R8
        LDI     3
        PLO     RB
BNM1:   LDA     R8
        SEP     R4
        DW      TXB
        DEC     RB
        GLO     RB
        BNZ     BNM1
        SEP     R5
BUST:   DB      'D  ALUPC OUTX,PD  T  IN '
; the fields: row, column, variable, how (1 hex digit, 2 two, 3 binary and hex, 4 lights, 5 EF bits, 6 the port, 7 the Q lamp),
; the variable that says "written" (0: none)
FIELDS: LOAD    R9, FLDT
        LOAD    RB, FSH
FD1:    LDA     R9              ; R8 = where
        LBZ     BU9
        PHI     R8
        LDA     R9
        PLO     R8
        LDA     R9
        PLO     RA
        LDN     RA
        PLO     R7              ; R7.0 = the value
        LDA     R9
        PHI     R7              ; R7.1 = how
        LDN     RB              ; the colour: yellow if new, or written; plain the first time
        STR     R2
        GLO     R7
        XOR
        PLO     RC              ; RC.0: not the same
        INC     RB
        LDA     R9
        BZ      FD2
        PLO     RA
        LDN     RA
        BNZ     FD3
FD2:    GLO     RC
        BNZ     FD3
        LDI     CNORM
        BR      FD4
FD3:    LDI     CYEL
FD4:    PLO     RC
        LDN     RB
        XRI     0FFH
        BNZ     FD5
        PLO     RC              ; (never shown: plain)
        LDI     CNORM
        PLO     RC
        BR      FD6
FD5:    LDN     RB              ; the same colour, and plain: nothing to do
        STR     R2
        GLO     RC
        XOR
        BNZ     FD6
        GLO     RC
        LBZ     FD8
FD6:    GLO     RC
        STR     RB
        DEC     RB
        GLO     R7
        STR     RB
        INC     RB
        SEP     R4
        DW      SETN
        SEP     R4
        DW      ATR8
        LDN     RB
        SEP     R4
        DW      SETA
        GHI     R7
        SMI     1
        BZ      FDH1
        SMI     1
        BZ      FDH2
        SMI     1
        BZ      FDB
        SMI     1
        BZ      FDL
        SMI     1
        LBZ     FDE
        SMI     1
        BZ      FDH1
        GLO     R7              ; Q's lamp
        BZ      FDQ
        SEP     R4
        DW      TPIN
        DB      '1 (*)',0
        LBR     FD8
FDQ:    SEP     R4
        DW      TPIN
        DB      '0 ( )',0
        LBR     FD8
FDH1:   GLO     R7
        SEP     R4
        DW      HX1
        LBR     FD8
FDH2:   GLO     R7
        SEP     R4
        DW      HX2
        LBR     FD8
FDB:    GLO     R7
        SEP     R4
        DW      BIN
        LBR     FDX
FDL:    LDI     8               ; the lights: (*) on, a dot off
        PHI     R8
        GLO     R7
        PLO     R8
FL1:    GLO     R8
        SHL
        PLO     R8
        LDI     '.'
        BNF     FL2
        LDI     '*'
FL2:    SEP     R4
        DW      TXB
        GHI     R8
        SMI     1
        PHI     R8
        LBZ     FL3
        XRI     4
        BNZ     FL1
        LDI     ' '
        SEP     R4
        DW      TXB
        LBR     FL1
FL3:    BR      FDX
FDX:    SEP     R4
        DW      TPIN
        DB      '  ',0
        LBR     FDH2
FDE:    LDI     4               ; EF1 to EF4
        PLO     R8
FE1:    GLO     R7
        SHR
        PLO     R7
        LDI     '0'
        ADCI    0
        SEP     R4
        DW      TXB
        LDI     ' '
        SEP     R4
        DW      TXB
        DEC     R8
        GLO     R8
        BNZ     FE1
FD8:    INC     RB
        LBR     FD1
FLDT:   DB      10,28,VD,3,VTD
        DB      11,28,VDF,1,VTDF
        DB      11,34,VP,1,0
        DB      11,40,VX,1,0
        DB      11,46,VIE,1,0
        DB      16,24,VQ,7,0
        DB      16,34,VT,2,0
        DB      16,41,VEF,5,0
        DB      17,26,VPORT,6,VTO
        DB      17,29,VOUT,4,VTO
        DB      18,29,VSW,3,0
        DB      0
; the ALU's three rows
ALUP:   LDI     VAO
        PLO     RA
        LDN     RA
        PLO     R9              ; R9.0 = its sign
        BNZ     AL1
        LDI     VALUS
        PLO     RA
        LDN     RA
        LBZ     BU9
        LDI     0
        STR     RA
        SEP     R4
        DW      SETN
        LDI     12              ; wipe them
        PHI     R8
AL0:    LDI     26
        PLO     R8
        SEP     R4
        DW      ATR8
        LDI     22
        SEP     R4
        DW      SPC
        GHI     R8
        ADI     1
        PHI     R8
        XRI     15
        BNZ     AL0
        SEP     R5
AL1:    LDI     VALUS
        PLO     RA
        LDI     1
        STR     RA
        SEP     R4
        DW      SETN
        SEP     R4
        DW      AT
        DB      12,28
        LDI     VAA
        SEP     R4
        DW      ALB
        SEP     R4
        DW      AT
        DB      13,26
        GLO     R9
        SEP     R4
        DW      TXB
        LDI     ' '
        SEP     R4
        DW      TXB
        GLO     R9
        SEP     R4
        DW      ISSH
        BNZ     AL2
        LDI     VAC             ; a shift: the bit that comes in
        SEP     R4
        DW      VAL
        PLO     RB
        SEP     R4
        DW      TPIN
        DB      'bit in: ',0
        GLO     RB
        SEP     R4
        DW      HX1
        LDI     8
        SEP     R4
        DW      SPC
        BR      AL3
AL2:    LDI     VAB
        SEP     R4
        DW      ALB
        SEP     R4
        DW      CIN
AL3:    SEP     R4
        DW      AT
        DB      14,26
        SEP     R4
        DW      TPIN
        DB      '= ',0
        LDI     CYEL
        SEP     R4
        DW      SETA
        LDI     VAR
ALB:    SEP     R4              ; variable D in binary and hex, then room for the carry
        DW      VAL
        PLO     RB
        SEP     R4
        DW      BIN
        SEP     R4
        DW      TPIN
        DB      '  ',0
        GLO     RB
        SEP     R4
        DW      HX2
        SEP     R4
        DW      SETN
        SEP     R4
        DW      TPIN
        DB      '    ',8,8,8,8,0
        SEP     R5
; ISSH: D = 0 if the sign D is a shift's
ISSH:   XRI     '<'
        BZ      IS9
        XRI     '<' XOR '>'
IS9:    SEP     R5
; CIN: the carry in, for 74 75 77 7C 7D 7F: " + 1" or " - 1"
CIN:    LDI     VOP
        SEP     R4
        DW      VAL
        ANI     80H
        BNZ     CI9
        LDI     ' '
        SEP     R4
        DW      TXB
        LDI     VAO
        SEP     R4
        DW      VAL
        SEP     R4
        DW      TXB
        LDI     ' '
        SEP     R4
        DW      TXB
        LDI     VAO
        SEP     R4
        DW      VAL
        XRI     '-'
        BZ      CI1
        LDI     1               ; (a sum: DF; a subtraction: 1 - DF)
CI1:    XRI     1
        STR     R2
        LDI     VAC
        PLO     RA
        LDN     RA
        XOR
        LBR     HX1
CI9:    SEP     R5
; ---- the listing: 7 instructions, rows 3-9
LIST:   LDI     VIPC
        PLO     RA
        LDA     RA
        PHI     R7
        LDN     RA
        PLO     R7
        LDI     VWF             ; a byte written over what is listed: made again
        PLO     RA
        LDA     RA
        BZ      LI1
        LDA     RA
        PHI     R8
        LDN     RA
        PLO     R8
        LDI     VLA + 1         ; at or after the first ...
        PLO     RA
        LDN     RA
        STR     R2
        GLO     R8
        SM
        DEC     RA
        LDN     RA
        STR     R2
        GHI     R8
        SMB
        BNF     LI1
        LDI     VLA + 13        ; ... and before the last (+ 2)
        PLO     RA
        LDN     RA
        ADI     3
        STR     R2
        DEC     RA
        LDN     RA
        ADCI    0
        PLO     RF
        GLO     R8
        SM
        GLO     RF
        STR     R2
        GHI     R8
        SMB
        BDF     LI1
        LDI     VLA             ; from the same first one
        PLO     RA
        LDA     RA
        PHI     R9
        LDN     RA
        PLO     R9
        SEP     R4
        DW      LMAKE
LI1:    LDI     VLA             ; none yet, or not to be kept (NOLIST)
        PLO     RA
        LDN     RA
        XRI     0FFH
        BZ      LI3A
LI1A:   LDI     VLA             ; is this instruction in it?
        PLO     RA
        LDI     0
        PLO     R9
LI2:    LDA     RA
        STR     R2
        GHI     R7
        XOR
        BNZ     LI3
        LDN     RA
        STR     R2
        GLO     R7
        XOR
        BZ      LI5
LI3:    INC     RA
        INC     R9
        GLO     R9
        XRI     7
        BNZ     LI2
LI3A:   GHI     R7              ; no: from here
        PHI     R9
        GLO     R7
        PLO     R9
LI4:    SEP     R4
        DW      LMAKE
        BR      LI1A
LI5:    GLO     R9
        XRI     6
        BNZ     LI6
        LDI     VLA + 8         ; the last row: two of those before it kept on
        PLO     RA
        LDA     RA
        PHI     R9
        LDN     RA
        PLO     R9
        BR      LI4
LI6:    LDI     VLC             ; the old row plain, this one marked
        PLO     RA
        LDN     RA
        STR     R2
        GLO     R9
        XOR
        LBZ     BU9
        LDN     RA
        PLO     RB
        GLO     R9
        STR     RA
        GLO     RB
        SMI     7
        BDF     LI7
        GLO     R9
        STXD
        GLO     RB
        PLO     R9
        LDI     CNORM
        SEP     R4
        DW      LROW
        IRX
        LDX
        PLO     R9
LI7:    LDI     CGRN
        LBR     LROW
; LMAKE: the 7 addresses from R9 on, and their rows (R7 kept)
LMAKE:  GLO     R7
        STXD
        GHI     R7
        STXD
        GHI     R9
        PHI     R7
        GLO     R9
        PLO     R7
        LDI     VLC
        PLO     RA
        LDI     0FFH
        STR     RA
        LDI     0
        PLO     R9
LM1:    GLO     R9
        SHL
        ADI     VLA
        PLO     RA
        GHI     R7
        STR     RA
        INC     RA
        GLO     R7
        STR     RA
        GLO     R7
        STXD
        GHI     R7
        STXD
        LDI     CNORM
        SEP     R4
        DW      LROW
        IRX
        LDXA
        PHI     R7
        LDX
        PLO     R7
        SEP     R4
        DW      PEEK
        SEP     R4
        DW      LENOF
        PLO     RC
LM2:    INC     R7
        DEC     RC
        GLO     RC
        BNZ     LM2
        INC     R9
        GLO     R9
        XRI     7
        LBNZ    LM1
        IRX
        LDXA
        PHI     R7
        LDX
        PLO     R7
        SEP     R5
; LROW: row R9.0 of the listing in colour D (R9 kept)
LROW:   STXD
        GLO     R9
        SHL
        ADI     VLA
        PLO     RA
        LDA     RA
        PHI     R7
        LDN     RA
        PLO     R7
        SEP     R4
        DW      SETN
        GLO     R9
        ADI     3
        PHI     R8
        LDI     52
        PLO     R8
        SEP     R4
        DW      ATR8
        SEP     R4
        DW      TPIN
        DB      1BH,'[K',0
        IRX
        LDX
        PLO     RB
        GHI     R7              ; past the sandbox: an empty row
        SMI     SBN
        LBDF    BU9
        GLO     RB
        SEP     R4
        DW      SETA
        GLO     RB
        BZ      LR1
        LDI     '>' XOR ' '
LR1:    XRI     ' '
        SEP     R4
        DW      TXB
        SEP     R4
        DW      HX4
        LDI     ' '
        SEP     R4
        DW      TXB
        SEP     R4
        DW      PEEK
        SEP     R4
        DW      LENOF
        PHI     RB              ; RB.1 = its bytes, RB.0 counts 3
        LDI     0
        PLO     RB
        GLO     R7
        STXD
        GHI     R7
        STXD
LR2:    GHI     RB
        STR     R2
        GLO     RB
        SM
        BDF     LR3
        SEP     R4
        DW      PEEK
        SEP     R4
        DW      HX2
        INC     R7
        LDI     ' '
        SEP     R4
        DW      TXB
        BR      LR4
LR3:    LDI     3
        SEP     R4
        DW      SPC
LR4:    INC     RB
        GLO     RB
        XRI     3
        BNZ     LR2
        IRX
        LDXA
        PHI     R7
        LDX
        PLO     R7
        BR      DISP
; DISP: the instruction at R7 in words: LDI 05 (R7 kept; R8 RB used)
DISP:   SEP     R4
        DW      PEEK
        PHI     RB
        SEP     R4
        DW      MNEM
        LDI     4
        PLO     RB
DP1:    LDA     R8
        SEP     R4
        DW      TXB
        DEC     RB
        GLO     RB
        BNZ     DP1
        LDI     ' '
        SEP     R4
        DW      TXB
OPND:   GHI     RB              ; its operand
        SEP     R4
        DW      LENOF
        SMI     2
        BZ      OP2
        BDF     OP3
        GHI     RB
        LBZ     BU9             ; IDL
        ANI     0F0H
        XRI     60H
        BZ      OP6
        XRI     60H XOR 70H
        LBZ     BU9
        XRI     70H XOR 0C0H
        LBZ     BU9
        XRI     0C0H XOR 0F0H
        LBZ     BU9
        XRI     0F0H XOR 30H
        LBZ     BU9
        LDI     'R'
        SEP     R4
        DW      TXB
        GHI     RB
        LBR     HX1
OP6:    GHI     RB              ; a port
        ANI     7
        LBZ     BU9
        LBR     HX1
OP2:    INC     R7
        GHI     RB
        ANI     0F0H
        XRI     30H
        BNZ     OP2A
        GHI     R7              ; a short branch: the whole address
        SEP     R4
        DW      HX2
OP2A:   SEP     R4
        DW      PEEK
        DEC     R7
        LBR     HX2
OP3:    INC     R7
        SEP     R4
        DW      PEEK
        SEP     R4
        DW      HX2
        INC     R7
        SEP     R4
        DW      PEEK
        DEC     R7
        DEC     R7
        LBR     HX2
; MNEM: R8 -> the 4 letters of opcode RB.1
MNEM:   GHI     RB
        BNZ     MM1
        LOAD    R8, MNIDL
        SEP     R5
MM1:    SHR
        SHR
        SHR
        SHR
        PLO     RF
        ADI     LOW(MGRP)
        PLO     R8
        LDI     HIGH(MGRP)
        ADCI    0
        PHI     R8
        LDN     R8              ; which 64 bytes of MNT; 0FFH: one name for the 16, in MNR
        XRI     0FFH
        BZ      MM2
        LDN     R8
        SHL
        SHL
        SHL
        SHL
        STR     R2
        GHI     RB
        ANI     0FH
        OR
        PLO     RF
        LOAD    R8, MNT
        BR      MM3
MM2:    LOAD    R8, MNR
MM3:    LDI     4
        PLO     RC
MM4:    GLO     RF              ; R8 + 4 x RF.0
        STR     R2
        GLO     R8
        ADD
        PLO     R8
        GHI     R8
        ADCI    0
        PHI     R8
        DEC     RC
        GLO     RC
        BNZ     MM4
        SEP     R5
MGRP:   DB      0FFH,0FFH,0FFH,0,0FFH,0FFH,1,2,0FFH,0FFH,0FFH,0FFH,3,0FFH,0FFH,4
MNR:    DB      'LDN INC DEC     LDA STR         GLO GHI PLO PHI     SEP SEX '
MNIDL:  DB      'IDL '
MNT:    DB      'BR  BQ  BZ  BDF B1  B2  B3  B4  SKP BNQ BNZ BNF BN1 BN2 BN3 BN4 '
        DB      'IRX OUT OUT OUT OUT OUT OUT OUT ??? INP INP INP INP INP INP INP '
        DB      'RET DIS LDXASTXDADC SDB SHRCSMB SAV MARKREQ SEQ ADCISDBISHLCSMBI'
        DB      'LBR LBQ LBZ LBDFNOP LSNQLSNZLSNFLSKPLBNQLBNZLBNFLSIELSQ LSZ LSDF'
        DB      'LDX OR  AND XOR ADD SD  SHR SM  LDI ORI ANI XRI ADI SDI SHL SMI '
; ---- memory: 64 bytes from VWB, rows 11-18. R7 = the address, R9.0 = the cell, RB -> MSH
MEMW:   LDI     VWB
        PLO     RA
        LDA     RA
        PHI     R7
        LDN     RA
        PLO     R7
        LDI     0
        PLO     R9
        LDI     VLASTM
        PLO     RA
        LDI     0FEH
        STR     RA
        LOAD    RB, MSH
MW1:    SEP     R4
        DW      PEEK
        PLO     R8              ; R8.0 = the byte, R8.1 = its colour
        SEP     R4
        DW      MCOL
        PHI     R8
        LDA     RB
        STR     R2
        GLO     R8
        XOR
        LBNZ    MW2
        LDN     RB
        STR     R2
        GHI     R8
        XOR
        BZ      MW8
        LDN     RB              ; (never shown: the row's address too)
MW2:    LDN     RB
        XRI     0FFH
        BNZ     MW3
        GLO     R9
        ANI     7
        BNZ     MW3
        SEP     R4
        DW      MWAT
        SEP     R4
        DW      SETN
        SEP     R4
        DW      HX4
        BR      MW5
MW3:    LDI     VLASTM          ; next to the last one drawn: only a space between
        PLO     RA
        LDN     RA
        ADI     1
        STR     R2
        GLO     R9
        XOR
        BNZ     MW4
        GLO     R9
        ANI     7
        BNZ     MW5
MW4:    SEP     R4
        DW      MWATC
MW5:    SEP     R4
        DW      SETN
        LDI     ' '
        SEP     R4
        DW      TXB
        GHI     R8
        SEP     R4
        DW      SETA
        GLO     R8
        SEP     R4
        DW      HX2
        LDI     VLASTM
        PLO     RA
        GLO     R9
        STR     RA
        GHI     R8
        STR     RB
        DEC     RB
        GLO     R8
        STR     RB
        INC     RB
MW8:    INC     RB
        INC     R7
        INC     R9
        GLO     R9
        XRI     64
        LBNZ    MW1
        SEP     R5
; MWAT: the cursor to the start of cell R9.0's row. MWATC: to the space before the cell. (R8 kept)
MWAT:   LDI     52
        BR      MA1
MWATC:  GLO     R9
        ANI     7
        STR     R2
        SHL
        ADD
        ADI     56
MA1:    PLO     RF
        GLO     R8
        STXD
        GHI     R8
        STXD
        GLO     RF
        PLO     R8
        GLO     R9
        SHR
        SHR
        SHR
        ADI     11
        PHI     R8
        SEP     R4
        DW      ATR8
        IRX
        LDXA
        PHI     R8
        LDX
        PLO     R8
        SEP     R5
; MCOL: D = the colour of the byte at R7: written, read, the instruction's, or plain
MCOL:   LDI     VWF
        PLO     RA
        LDA     RA
        BZ      MC1
        SEP     R4
        DW      MSAME
        BNZ     MC1
        LDI     CYEL
        SEP     R5
MC1:    LDI     VRF
        PLO     RA
        LDA     RA
        BZ      MC2
        SEP     R4
        DW      MSAME
        BNZ     MC2
        LDI     CCYN
        SEP     R5
MC2:    LDI     VSTG
        PLO     RA
        LDN     RA
        BZ      MC9             ; (nothing done: D = 0 = CNORM)
        XRI     1
        BZ      MC3             ; a fetch: 1 byte
        LDI     VLEN
        PLO     RA
        LDN     RA
        SMI     1
MC3:    ADI     1
        PLO     RF              ; RF.0 = its bytes
        LDI     VIPC + 1        ; R7 - VIPC < them?
        PLO     RA
        LDN     RA
        STR     R2
        GLO     R7
        SM
        PLO     RC
        DEC     RA
        LDN     RA
        STR     R2
        GHI     R7
        SMB
        BNZ     MC8
        GLO     RF
        STR     R2
        GLO     RC
        SM
        BDF     MC8
        LDI     CGRN
        SEP     R5
MC8:    LDI     CNORM
MC9:    SEP     R5
; MSAME: D = 0 if the address in the variable at RA is R7
MSAME:  LDA     RA
        STR     R2
        GHI     R7
        XOR
        BNZ     MC9
        LDN     RA
        STR     R2
        GLO     R7
        XOR
        SEP     R5
; ---- the words: row 20 the fetch, 21-22 the execute, 23 a message
WORDS:  SEP     R4
        DW      SETN
        LDI     VSTG
        PLO     RA
        LDN     RA
        PLO     RB
        LBZ     WO1
        XRI     1
        BZ      WO0
        LDI     VFD             ; an execute: are the fetch's words there? (not after G, or with F off)
        PLO     RA
        LDN     RA
        LBNZ    WO2
WO0:    SEP     R4
        DW      TPIN
        DB      1BH,'[20;1H',1BH,'[K 1 FETCH   ',0
        LOAD    R9, FTXT
        SEP     R4
        DW      SHOWT
        LDI     1
        BR      WO1A
WO1:    SEP     R4
        DW      TPIN
        DB      1BH,'[20;1H',1BH,'[K',0
        LDI     0
WO1A:   STR     R2
        LDI     HIGH(VARS)
        PHI     RA
        LDI     VFD
        PLO     RA
        LDN     R2
        STR     RA
WO2:    SEP     R4
        DW      TPIN
        DB      1BH,'[22;1H',1BH,'[K',1BH,'[21;1H',1BH,'[K',0
        LDI     VSTG
        PLO     RA
        LDN     RA
        XRI     2
        BNZ     WO3
        SEP     R4
        DW      TPIN
        DB      ' 2 EXECUTE ',0
        LDI     VXT
        PLO     RA
        LDA     RA
        PHI     R9
        LDN     RA
        PLO     R9
        SEP     R4
        DW      SHOWT
WO3:    LDI     VMS             ; the message
        PLO     RA
        LDA     RA
        PHI     R9
        LDN     RA
        PLO     R9
        GHI     R9
        BNZ     WO4
        LDI     VMSS
        PLO     RA
        LDN     RA
        LBZ     BU9
        LDI     0
        STR     RA
        SEP     R4
        DW      TPIN
        DB      1BH,'[23;1H',1BH,'[K',0
        SEP     R5
WO4:    LDI     VMSS
        PLO     RA
        LDI     1
        STR     RA
        SEP     R4
        DW      TPIN
        DB      1BH,'[23;1H',1BH,'[K ',0
        LDI     CBLD
        SEP     R4
        DW      SETA
; SHOWT: the text at R9; a byte of 80H up: what TOKT has for it
SHOWT:  LDA     R9
        LBZ     BU9
        PLO     RB
        SMI     80H
        BDF     SH1
        GLO     RB
        SEP     R4
        DW      TXB
        BR      SHOWT
SH1:    SMI     20H             ; A0H up: a shared phrase (it may hold others)
        BNF     SH2
        PLO     RB
        GLO     R9
        STXD
        GHI     R9
        STXD
        LOAD    R8, WTAB
SH3:    GLO     RB
        BZ      SH4
        DEC     RB
        SEP     R4
        DW      SKIPT
        BR      SH3
SH4:    GHI     R8
        PHI     R9
        GLO     R8
        PLO     R9
        SEP     R4
        DW      SHOWT
        IRX
        LDXA
        PHI     R9
        LDX
        PLO     R9
        BR      SHOWT
SH2:    ADI     20H
        SHL
        ADI     LOW(TOKT)
        PLO     R8
        LDI     HIGH(TOKT)
        ADCI    0
        PHI     R8
        LDA     R8
        PHI     R7
        LDN     R8
        PLO     R7
        LOAD    R8, SHJ + 1
        GHI     R7
        STR     R8
        INC     R8
        GLO     R7
        STR     R8
        SEP     R4
        DW      SHJ
        BR      SHOWT
SHJ:
        LBR     SHJ            ;L (its address is put in: always long)
TOKT:   DW      TKN,TKP,TKX,TKA,TKV,TKD,TKO,TKF,TKR,TKPC,TKI,TKOP,TKM,TKPT,TKS,TKY,TKXR,TKNL,TKC,TKT,TKSR,TKXN,TKPN,TKQ
WTAB:   DB      'D = ',T_D,', DF = ',T_F,', Q = ',T_Q,'. ',0
        DB      'The byte at ',T_A,0
        DB      ' goes to DF: DF = ',T_F,'.',0
        DB      ' comes in on the ',0
        DB      '. DF stays as it was.',0
        DB      ' jumps ',T_C,', to ',0
        DB      ' skips the next 2 bytes ',T_C,'.',0
        DB      ', so D = ',T_D,'.',0
        DB      ' (X) points',0
        DB      ' the byte that ',0
        DB      ' half of a register',0
        DB      ' D one place ',0
        DB      ' is ',T_V,0
        DB      ' becomes ',0
        DB      ' moves ',0
        DB      '. D and DF stay as they were.',0
        DB      ' points',0
        DB      'register',0
        DB      ' byte',0
        DB      ' copies',0
TKN:    LDI     VOP
        BR      TKREG
TKP:    LDI     VOLP
        BR      TKREG
TKX:    LDI     VOLX
TKREG:  PLO     RB
        LDI     'R'
        SEP     R4
        DW      TXB
        GLO     RB
TK1:    PLO     RA
        LDN     RA
        LBR     HX1
TKXN:   LDI     VX
        BR      TK1
TKPN:   LDI     VP
        BR      TK1
TKQ:    LDI     VQ
        BR      TK1
TKF:    LDI     VDF
        BR      TK1
TKPT:   LDI     VOP
        PLO     RA
        LDN     RA
        ANI     7
        LBR     HX1
TKD:    LDI     VD
        BR      TK2
TKO:    LDI     VOLD
        BR      TK2
TKOP:   LDI     VOP
        BR      TK2
TKT:    LDI     VT
TK2:    PLO     RA
        LDN     RA
        LBR     HX2
TKV:    LDI     VWF
        PLO     RA
        LDN     RA
        BZ      TKV1
        LDI     VWV
        BR      TK2
TKV1:   LDI     VRV
        BR      TK2
TKA:    LDI     VWF
        PLO     RA
        LDA     RA
        BNZ     TK4
        LDI     VRA
        BR      TK4A
TKI:    LDI     VIPC
TK4A:   PLO     RA
TK4:    LDA     RA
        PHI     R7
        LDN     RA
        PLO     R7
        LBR     HX4
TKR:    SEP     R4
        DW      NN
        BR      TKR1
TKPC:   LDI     VP
        BR      TKR0
TKXR:   LDI     VOLX
TKR0:   PLO     RA
        LDN     RA
TKR1:   SEP     R4
        DW      GR
        LBR     HX4
TKM:    LDI     VOP             ; the name, its spaces left out
        PLO     RA
        LDN     RA
        PHI     RB
        SEP     R4
        DW      MNEM
        LDI     4
        PLO     RB
TKM1:   LDN     R8
        XRI     ' '
        LBZ     BU9
        LDA     R8
        SEP     R4
        DW      TXB
        DEC     RB
        GLO     RB
        BNZ     TKM1
        SEP     R5
TKNL:   SEP     R4
        DW      TPIN
        DB      1BH,'[22;12H',0
        SEP     R5
TKS:    LDI     VAA
        SEP     R4
        DW      TK2
        LDI     VAO             ; 3C + 05 = 41 ("AND", not "&", in the words)
        PLO     RA
        LDN     RA
        XRI     '&'
        LBZ     TKS1
        XRI     '&' XOR '|'
        LBZ     TKS2
        XRI     '|' XOR '^'
        LBZ     TKS3
        LDI     ' '
        SEP     R4
        DW      TXB
        LDI     VAO
        PLO     RA
        LDN     RA
        SEP     R4
        DW      TXB
        LDI     ' '
        SEP     R4
        DW      TXB
TKS5:   LDI     VAB
        SEP     R4
        DW      TK2
        LDI     VAO
        PLO     RA
        LDN     RA
        XRI     '+'
        BZ      TKS4
        XRI     '+' XOR '-'
        BNZ     TKS6
TKS4:   SEP     R4
        DW      CIN
TKS6:   SEP     R4
        DW      TPIN
        DB      ' = ',0
        LDI     VAR
        LBR     TK2
TKS1:   SEP     R4
        DW      TPIN
        DB      ' AND ',0
        BR      TKS5
TKS2:   SEP     R4
        DW      TPIN
        DB      ' OR ',0
        BR      TKS5
TKS3:   SEP     R4
        DW      TPIN
        DB      ' XOR ',0
        BR      TKS5
TKY:    LDI     VDF             ; the carry, or the borrow
        PLO     RA
        LDN     RA
        PLO     RB
        LDI     VAO
        PLO     RA
        LDN     RA
        XRI     '-'
        BZ      TKY2
        GLO     RB
        BZ      TKY1
        LOAD    R8, W_CY
        LBR     TSTR
TKY1:   LOAD    R8, W_NC
        LBR     TSTR
TKY2:   GLO     RB
        BZ      TKY3
        LOAD    R8, W_NB
        LBR     TSTR
TKY3:   LOAD    R8, W_BO
        LBR     TSTR
TKSR:   LDI     VOP
        PLO     RA
        LDN     RA
        ANI     8
        BZ      TKSR1
        SEP     R4
        DW      TPIN
        DB      'the next byte',0
        SEP     R5
TKSR1:  SEP     R4
        DW      TPIN
        DB      'the byte ',0
        SEP     R4
        DW      TKX
        SEP     R4
        DW      TPIN
        DB      ' points at',0
        SEP     R5
TKC:    LDI     VCI
        PLO     RA
        LDN     RA
        PLO     RB
        LOAD    R8, CONDT
TKC1:   GLO     RB
        LBZ     TSTR
        DEC     RB
        SEP     R4
        DW      SKIPT
        BR      TKC1
CONDT:  DB      'always',0,'if Q = 1',0,'if D = 0',0,'if DF = 1',0,'if EF1 = 1',0,'if EF2 = 1',0,'if EF3 = 1',0,'if EF4 = 1',0
        DB      'never',0,'if Q = 0',0,'if D is not 0',0,'if DF = 0',0,'if EF1 = 0',0,'if EF2 = 0',0,'if EF3 = 0',0,'if EF4 = 0',0
        DB      'if IE = 1',0
W_CY:   DB      'It carried: DF = 1.',0
W_NC:   DB      'No carry: DF = 0.',0
W_NB:   DB      'No borrow: DF = 1.',0
W_BO:   DB      'It had to borrow: DF = 0.',0
FTXT:   DB      T_P,' is the program counter. The byte at ',T_I,', ',T_OP,', goes into I and N.',0
; the frame's words
FRT:    DB      1BH,'[2;2HREGISTER    M(R)',1BH,'[2;22HTHE CHIP',1BH,'[2;52HPROGRAM (hex)'
        DB      1BH,'[10;22HD',1BH,'[11;22HDF',1BH,'[11;32HP',1BH,'[11;38HX',1BH,'[11;43HIE'
        DB      1BH,'[12;22HALU',1BH,'[16;22HQ',1BH,'[16;32HT',1BH,'[16;38HEF'
        DB      1BH,'[17;22HOUT',1BH,'[18;22HSWITCH',1BH,'[10;52HMEMORY (hex)'
        DB      1BH,'[19;2H',1BH,'[1;32mgreen',1BH,'[0m the instruction   ',1BH,'[4;36mcyan',1BH,'[0m read   '
        DB      1BH,'[33;7myellow',1BH,'[0m changed',0
MNOWN:  DB      'your own code',0
        DB      'Empty. E: an address, then bytes, as 0 7B 7A 30 00. Then R runs it.',0,1,0
MNOWE:
M_NOG:  DB      'T is for a lesson where you type (/LESSONS/XRAY).',0
M_FILE: DB      'Press Space for one beat at a time, or R to run in slow motion.',0
M_RES:  DB      'RESET: X, P, Q and R0 are 0, IE is 1. The rest is as it was.',0
M_LOAD: DB      'Loaded again, from the start.',0
M_BACK: DB      'One instruction back.',0
M_NOBK: DB      'No more steps back (the last 16 are kept).',0
M_FE1:  DB      'Each instruction in two beats: the fetch, then the execute.',0
M_FE0:  DB      'Each instruction in one beat.',0
M_IDLE: DB      'The 1802 is idle (IDL): it waits for an interrupt. I gives it one.',0
M_SELF: DB      'It jumps to itself: the program has finished. L loads it again.',0
M_INT:  DB      'Interrupt: X and P are kept in T; then P = 1, X = 2, IE = 0. R1 leads now.',0
M_NOIE: DB      'IE is 0: the 1802 does not listen to interrupts now.',0
M_MID:  DB      'First finish this instruction: press Space.',0
M_68:   DB      '68 is not an 1802 instruction.',0
M_HW1:  DB      'The real LEDs and Q light show it too.',0
M_HW0:  DB      'The real lights are off.',0
M_OUT:  DB      'R0 holds '
M_OUTA: DB      '0000: outside the sandbox, 0000-07FF. The instruction was not done.',0
LETT:   DB      'A',KUP,'B',KDN,'C',KRT,'D',KLT,0
DIGT:   DB      '5',KNO,'6',KNO,0
        INCL    "ttykey.inc"
LESB:                           ; the lesson (LESBN bytes); until it is there, INIT:
; ==== XRAY.OVL to SBOX, then START in it (none: the kernel says so and ends XRAY)
INIT:   GLO     RF
        STXD
        GHI     RF
        STXD
        LOAD    RF, OVFN
        LOAD    RA, SBOX
        LOAD    RC, PTOP - SBOX
        SEP     R4
        DW      K_LOADF
        SEX     R2
        IRX
        LDXA
        PHI     RF
        LDX
        PLO     RF
        LOAD    RD, SBOX        ; is it this XRAY's?
        LDA     RD
        XRI     HIGH(INITE)
        BNZ     BADOV
        LDA     RD
        XRI     LOW(INITE)
        BNZ     BADOV
        LDA     RD
        XRI     HIGH(PEND)
        BNZ     BADOV
        LDN     RD
        XRI     LOW(PEND)
        LBZ     START
BADOV:  SEP     R4
        DW      K_PIN
        DB      '/LIB/XRAY.OVL is not of this XRAY: update LTOS.',0DH,0AH,0
        LBR     FAIL
OVFN:   DB      '/LIB/XRAY.OVL',0
INITE:                          ; (XRAY.PRG's end; build.py: at or below SBOX)
LEND    EQU     LESB + LESBN    ; (build.py: at or below SBOX)
; ---- from here on XRAY.OVL (build.py xray_ovl): used once, then the sandbox
        ORG     SBOX
        DW      INITE, PEND     ; (INIT checks it)
START:  SEP     R4
        DW      K_SKIPSP
        LDI     HIGH(VARS)
        PHI     RA
        LDI     0
        PLO     RA
        LDI     80H             ; the variables: 0
        PLO     RC
ST1:    LDI     0
        STR     RA
        INC     RA
        DEC     RC
        GLO     RC
        BNZ     ST1
        LDI     VSPD
        PLO     RA
        LDI     4
        STR     RA
        LDI     VFE
        PLO     RA
        LDI     1
        STR     RA
        LDI     VSTK
        PLO     RA
        GHI     R2
        STR     RA
        INC     RA
        GLO     R2
        STR     RA
        LOAD    RD, PEND        ; HIC to its place, then the switches as they are now
        LOAD    R8, HIC
        LDI     HIEND - HIC
        PLO     RC
ST0:    LDA     RD
        STR     R8
        INC     R8
        DEC     RC
        GLO     RC
        BNZ     ST0
        LDI     VSW
        PLO     RA
        INP     4
        STR     RA
        LOAD    R8, VSWL
        LDN     RA
        STR     R8
        LDN     RF
        LBZ     MENU
        XRI     '-'
        BNZ     STX
        INC     RF              ; -o: the real lights
        LDN     RF
        ORI     20H
        XRI     'o'
        BZ      STO
        XRI     'o' XOR 'm'     ; -m STELLAR ...: XRAYSTL.PRG's. "XRAY -m" in the line is made "XRAYSTL"
        BNZ     USE
        LDI     'L'
        STR     RF
        DEC     RF
        LDI     'T'
        STR     RF
        DEC     RF
        LDI     'S'
        STR     RF
        SEP     R4              ; (over 5 seconds at 1.75 MHz; XRAYSTL's first screen clears it)
        DW      K_PIN
        DB      'Starting up...',0
        LBR     K_EXEC
STO:    INC     RF
        LOAD    R8, VHW
        LDI     1
        STR     R8
        SEP     R4
        DW      K_SKIPSP
        LDN     RF
        LBZ     MENU
        XRI     '-'
STX:
        XRI     '-' XOR '?'
        BZ      USE
; a lesson's number?
        LDN     RF
        SMI     '1'
        BNF     ST3
        SMI     NLESS
        BDF     ST3
        INC     RF
        LDN     RF
        BZ      ST2
        XRI     ' '
        BZ      ST2
        DEC     RF              ; (a name that starts with a digit)
        BR      ST3
ST2:    DEC     RF
        LDN     RF
        SMI     '0'
        LBR     PICK
; a file: its name kept, .BIN after it if it has no extension
ST3:    LOAD    RD, NAMEB
        LDI     0
        PLO     R9              ; R9.0: 1 = a dot in the last part
        LDI     58
        PLO     RC
ST4:    LDN     RF
        BZ      ST7
        XRI     ' '
        BZ      ST7
        LDA     RF
        STR     RD
        INC     RD
        XRI     '/'
        BNZ     ST5
        PLO     R9
        BR      ST6
ST5:    XRI     '/' XOR '.'
        BNZ     ST6
        LDI     1
        PLO     R9
ST6:    DEC     RC
        GLO     RC
        BNZ     ST4
        BR      USE
ST7:    GLO     R9
        BNZ     ST8
        LDI     '.'
        STR     RD
        INC     RD
        LDI     'B'
        STR     RD
        INC     RD
        LDI     'I'
        STR     RD
        INC     RD
        LDI     'N'
        STR     RD
        INC     RD
ST8:    LDI     0
        STR     RD
        LBR     FILE
USE:    SEP     R4
        DW      K_PIN
        DB      'XRAY         the lessons',0DH,0AH
        DB      'XRAY n       lesson n',0DH,0AH
        DB      'XRAY name    a raw 1802 program, NAME.BIN (2 KB at most)',0DH,0AH
        DB      'XRAY -o ...  OUT, Q on real lights',0DH,0AH
        DB      'XRAY -m STELLAR',0DH,0AH,0
        LBR     FAIL
; ==== the menu: the lessons, those in /LESSONS/XRAY, one's own code, the programs in /BIN/RAW
MENU:   LOAD    R8, MNT1
        SEP     R4
        DW      TSTR
        LOAD    R8, MNL1        ; the lessons where you type
        LDI     12
        SEP     R4
        DW      GETL
        LDI     15
        PHI     R8
        LDI     5
        PLO     R8
        LDI     6
        SEP     R4
        DW      SHOWL
MN2:    SEP     R4
        DW      RKEY
        XRI     1BH
        LBZ     QUIT
        GLO     RC
        SMI     '1'
        BNF     MN2
        SMI     NLESS
        BDF     MN3
        GLO     RC
        SMI     '0'
        LBR     PICK
MN3:    GLO     RC
        ANI     5FH
        XRI     'N'
        BZ      MNEW
        XRI     'N' XOR 'P'
        LBZ     MRAW
        SEP     R4
        DW      PICKL
        BNF     MN2
        LBR     LSN             ; (NAMEB = NAME.LSN, RF = its end)
; one's own: a record with no program, its name in the title
MNEW:   LDI     VLES
        PLO     RA
        LDI     80H
        STR     RA
        LOAD    R8, MNOWN
        LOAD    RD, LESB
        LDI     MNOWE - MNOWN
        PLO     RC
MNW1:   LDA     R8
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        LBNZ    MNW1
        LBR     GOLES
; /BIN/RAW
MRAW:   LOAD    R8, MNT2
        SEP     R4
        DW      TSTR
        LOAD    R8, MNL2
        LDI     24
        SEP     R4
        DW      GETL
        LDI     4
        PHI     R8
        LDI     5
        PLO     R8
        LDI     12
        SEP     R4
        DW      SHOWL
MRW1:   SEP     R4
        DW      RKEY
        XRI     1BH
        LBZ     MENU
        SEP     R4
        DW      PICKL
        BNF     MRW1
        LOAD    RD, NAMEB + 32  ; /BIN/RAW/ before it
        LOAD    R8, NAMEB
MRW2:   LDA     R8
        STR     RD
        INC     RD
        BNZ     MRW2
        LOAD    R8, MNRAW
        LOAD    RD, NAMEB
MRW3:   LDA     R8
        BZ      MRW4
        STR     RD
        INC     RD
        BR      MRW3
MRW4:   LOAD    R8, NAMEB + 32
MRW5:   LDA     R8
        STR     RD
        INC     RD
        BNZ     MRW5
        LDI     VLES
        PLO     RA
        LDI     0
        STR     RA
        LBR     FILE
; the lists: the folder (a name in it), its files' extension. Names, 8 bytes each, at HIST (page-aligned), in order; GLN of them.
MNL1:   DB      '/LESSONS/XRAY/X.LSN',0,'LSN'
MNL2:   DB      '/BIN/RAW/X.BIN',0,'BIN'
MNRAW:  DB      '/BIN/RAW/',0
; GETL: the list of R8, D files at most
GETL:   STR     R2
        LOAD    RF, GLM
        LDN     R2
        SHL
        SHL
        SHL
        STR     RF
        LOAD    RF, GLN
        LDI     0
        STR     RF
        INC     RF
        GHI     R8              ; GLX = R8
        STR     RF
        INC     RF
        GLO     R8
        STR     RF
        LOAD    RD, 032DH       ; the lists use the kernel's own routines: this kernel only
        LDA     RD
        XRI     HIGH(KS_STAMPV)
        LBNZ    GL9
        LDN     RD
        XRI     LOW(KS_STAMPV)
        LBNZ    GL9
        GHI     R8
        PHI     RF
        GLO     R8
        PLO     RF
        LOAD    RD, INL
        SEP     R4
        DW      K_PARSE         ; (it goes to the folder)
        LBDF    GL9
        LOAD    RF, GLX
        LDA     RF
        PHI     R8
        LDN     RF
        PLO     R8
        SEP     R4
        DW      SKIPT
        LOAD    RD, KS_PAT      ; ????????.its extension
        LDI     8
        PLO     RC
GL1:    LDI     '?'
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        BNZ     GL1
        LDI     3
        PLO     RC
GL2:    LDA     R8
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        LBNZ    GL2
        SEP     R4
        DW      KS_DOPEN
GL3:    SEP     R4
        DW      KS_DNEXT        ; RF -> the next one's entry
        BDF     GL9
        LOAD    RD, KS_DATTR    ; not a folder, not hidden
        LDN     RD
        ANI     1EH
        BNZ     GL3
        LOAD    RD, GLM         ; no more room
        LDA     RD
        STR     R2
        LDN     RD              ; (GLN: 8 x)
        XOR
        BZ      GL9
        LDN     RD
        PLO     RB
        ADI     8
        STR     RD
        LDI     HIGH(HIST)
        PHI     RB              ; RB = its place
        LDI     8
        PLO     RC
GL4:    LDA     RF
        STR     RB
        INC     RB
        DEC     RC
        GLO     RC
        BNZ     GL4
GL5:    GLO     RB              ; up past the names after it
        SMI     8
        BZ      GL3
        PLO     RB
        PLO     RD
        SMI     8
        PLO     R8
        LDI     HIGH(HIST)
        PHI     RD
        PHI     R8
        LDI     8
        PLO     RC
GL6:    LDA     R8
        STR     R2
        LDA     RD
        SM
        BNZ     GL7
        DEC     RC
        GLO     RC
        BNZ     GL6
        BR      GL3
GL7:    BDF     GL3
        GLO     RB
        PLO     RD
        SMI     8
        PLO     R8
        LDI     8
        PLO     RC
GL8:    LDN     R8
        STR     R2
        LDN     RD
        STR     R8
        LDN     R2
        STR     RD
        INC     R8
        INC     RD
        DEC     RC
        GLO     RC
        BNZ     GL8
        BR      GL5
GL9:    LDI     HIGH(VARS)
        PHI     RA
        SEP     R5
; SHOWL: them from row R8.1, column R8.0 on, D rows to a column (the second 37 columns on): A, its lesson's name or its own
SHOWL:  STR     R2
        LOAD    RF, GLR
        LDN     R2
        STR     RF
        INC     RF
        GHI     R8
        STR     RF
        INC     RF
        GLO     R8
        STR     RF
        INC     RF
        LDI     0               ; (GLC: which one)
        STR     RF
        DEC     R8              ; none
        LOAD    RF, GLN
        LDN     RF
        BNZ     SWL1
        INC     R8
        SEP     R4
        DW      ATR8
        LOAD    R8, MNONE
        LBR     TSTR
SWL1:   LOAD    RF, GLC
        LDN     RF
        STR     R2
        LOAD    RD, GLN
        LDN     RD
        SHR
        SHR
        SHR
        XOR
        BZ      GL9
        LDN     RF              ; its row and column
        PLO     RC
        LOAD    RF, GLR
        LDA     RF
        STR     R2
        LDA     RF
        PHI     R8
        LDN     RF
        PLO     R8
        GLO     RC
        SM
        BNF     SWL2
        PLO     RC
        GLO     R8
        ADI     37
        PLO     R8
SWL2:   GLO     RC
        STR     R2
        GHI     R8
        ADD
        PHI     R8
        SEP     R4
        DW      ATR8
        LOAD    RF, GLC
        LDN     RF
        ADI     'A'
        SEP     R4
        DW      TXB
        LDI     2
        SEP     R4
        DW      SPC
        LOAD    RF, GLC
        LDN     RF
        SEP     R4
        DW      NAMEL
        SEP     R4
        DW      TITL
        SEP     R4
        DW      TSTR
        LOAD    RF, GLC
        LDN     RF
        ADI     1
        STR     RF
        BR      SWL1
; NAMEL: number D of the list -> NAMEB = its NAME.EXT, 0; RF = its end
NAMEL:  SHL
        SHL
        SHL
        PLO     R8
        LDI     HIGH(HIST)
        PHI     R8
        LOAD    RF, NAMEB
        LDI     8
        PLO     RC
NL1:    LDA     R8
        XRI     ' '
        BZ      NL2
        XRI     ' '
        STR     RF
        INC     RF
        DEC     RC
        GLO     RC
        BNZ     NL1
NL2:    LDI     '.'
        STR     RF
        INC     RF
        LOAD    RD, GLX
        LDA     RD
        PHI     R8
        LDN     RD
        PLO     R8
        SEP     R4
        DW      SKIPT
        LDI     3
        PLO     RC
NL3:    LDA     R8
        STR     RF
        INC     RF
        DEC     RC
        GLO     RC
        BNZ     NL3
        LDI     0
        STR     RF
        SEP     R5
; PICKL: the letter RC.0 -> NAMEL's, DF = 1; not one of them: DF = 0
PICKL:  GLO     RC
        SMI     'A'
        BNF     PL9
        GLO     RC
        ANI     5FH
        SMI     'A'
        BNF     PL9
        PLO     RB
        LOAD    RF, GLN
        LDN     RF
        SHR
        SHR
        SHR
        STR     R2
        GLO     RB
        SM
        BDF     PL8
        GLO     RB
        SEP     R4
        DW      NAMEL
        SMI     0
PL9:    SEP     R5
PL8:    ADI     0
        SEP     R5
; TITL: R8 -> what to show for the file NAMEB (in the folder gone to): the N: line at a lesson's start, else its name
TITL:   LOAD    RD, GLX + 1     ; (only a .LSN)
        LDN     RD
        XRI     LOW(MNL1)
        BNZ     TL9
        LOAD    RF, GLC         ; its 11-byte name (HIST's 8, LSN): it is looked for in the folder GETL went to
        LDN     RF
        SHL
        SHL
        SHL
        PLO     R8
        LDI     HIGH(HIST)
        PHI     R8
        LOAD    RD, INL
        LDI     8
        PLO     RC
TL0:    LDA     R8
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        BNZ     TL0
        LDI     'L'
        STR     RD
        INC     RD
        LDI     'S'
        STR     RD
        INC     RD
        LDI     'N'
        STR     RD
        LOAD    RD, INL
        SEP     R4
        DW      KS_FINDN
        BDF     TL9
        SEP     R4
        DW      KS_FOPEN
        SEP     R4
        DW      KS_FREAD
        BDF     TL9
        LOAD    R8, KS_DATBUF
        LDA     R8
        XRI     'N'
        BNZ     TL9
        LDA     R8
        XRI     ':'
        BNZ     TL9
        LOAD    RD, INL         ; its 32 letters at most (over INL and HU: nothing has run)
        LDI     32
        PLO     RC
TL1:    LDN     R8
        SMI     20H
        BNF     TL2
        LDA     R8
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        BNZ     TL1
TL2:    LDI     0
        STR     RD
        LDI     HIGH(VARS)
        PHI     RA
        LOAD    R8, INL
        SEP     R5
TL9:    LDI     HIGH(VARS)
        PHI     RA
        LOAD    R8, NAMEB
        SEP     R5
GLM:    DB      0               ; 8 x the most
GLN:    DB      0               ; 8 x how many there are (right after it)
GLX:    DW      0               ; the list's folder and extension
GLR:    DB      0,0,0           ; rows to a column, the first row, the column
GLC:    DB      0               ; the one shown
MNONE:  DB      '(none on this card)',0
MNT1:   DB      1BH,'[0m',1BH,'[2J',1BH,'[2;5H',1BH,'[7m  XRAY - the inside of an 1802  ',1BH,'[0m'
        INCL    "out/xlesst2.inc"
        DB      1BH,'[14;5HWhere you type the program (/LESSONS/XRAY):'
        DB      1BH,'[22;5HN  An empty 1802, for your own code',1BH,'[22;42HP  Programs in /BIN/RAW'
        DB      1BH,'[24;5HPress a number or a letter, or Esc.',0
MNT2:   DB      1BH,'[2J',1BH,'[2;5H',1BH,'[7m  Programs in /BIN/RAW  ',1BH,'[0m',1BH,'[24;5HPress a letter, or Esc to go back.',0
PEND:                           ; (build.py: at or below PTOP)
NAMEB   EQU     7C00H           ; the file's name (64)    (the free page below LTOS's stack, as DBG's variables)
INL     EQU     NAMEB + 64      ; a line typed (26)
HU      EQU     INL + 26        ; 16 x 4: what memory held (HUP): to $7C9A
; ---- the real button, switches and lights: in the rest of that page. In XRAY.OVL these bytes come after PEND; START
; puts them here.
        ORG     7C9AH
HIC:
; POLLIN: the real IN button and switches: what has changed since the last look -> EF4, the switches. DF = 1: something.
;   VINP: 1 pressed, 2 and let go again, before the program looked at EF4 (EFS): EF4 then stays until it does.  RA.0 RF.
POLLIN: ADI     0               ; DF = 0
        LOAD    RF, VIN0
        LDI     0
        BN4     PI1
        LDI     8
PI1:    STR     R2
        LDN     RF
        XOR
        BZ      PI5
        SMI     0               ; DF = 1
        LDI     VEF
        PLO     RA
        LDN     R2
        STR     RF
        INC     RF              ; (VINP)
        BZ      PI3
        LDI     1
        STR     RF
        LDN     RA
        ORI     8
        BR      PI4
PI3:    LDN     RF
        BZ      PI3A
        LDI     2
        STR     RF
        BR      PI5
PI3A:   LDN     RA
        ANI     7
PI4:    STR     RA
PI5:    INP     4
        LDI     LOW(VSWL)
        PLO     RF
        LDN     RF
        XOR
        BZ      PI9
        SMI     0
        LDI     VSW
        PLO     RA
        LDN     R2
        STR     RF
        STR     RA
PI9:    SEP     R5
; SYNCO: with O on, the last byte sent and Q -> the real lights
SYNCO:  LOAD    RF, VHW
        LDN     RF
        BZ      SY9
        LDI     VQ
        PLO     RA
        LDA     RA
        BZ      SY1
        SEQ
        SKP                     ; (one byte: the REQ)
SY1:    REQ
        LDN     RA              ; (VOUT)
        STR     R2
        OUT     4
        DEC     R2
SY9:    SEP     R5
VIN0:   DB      0               ; the button at the last look (8: down)
VINP:   DB      0
VSWL:   DB      0               ;  the switches
VHW:    DB      0               ; 1: the real lights in use
VTOP:   DW      0               ; the program's bytes: as loaded, or to the last one typed (W saves them)
HIEND:                          ; (build.py: at or below $7D00)
        END
