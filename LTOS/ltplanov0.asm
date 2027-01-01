; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; ltplanov0.asm - LTPLAN0.OVL: LTPLAN's overview (plan: PLANS/LTPLAN-planner.md, phase 2). Loaded by LTPLAN.PRG
;   (OVLOAD) into the file's room (OVLA) when no project is open; it uses LTPLAN.PRG's routines and variables by
;   their names (out/ltplansyms.inc, written by build.py from ltplan.asm's listing).
;
;   LTPLAN        the projects in /PLANS, one a line: name, title, status, a progress bar (the tasks done), done /
;                 all, the next date due (reverse video: overdue), how many are late, the end. Active ones first,
;                 then planned, on hold, done. Enter opens one (Esc there comes back here), A a new one, S its
;                 status, Y syncs with TODO (LTPSYNC, then back here), ^Q quits.
;   LTPLAN -l     the same, to the output (# for the bar).
;
; Memory: this part from OVLA (the file's room) into the tasks' room, to OVTOP ($6600); the table from there.
; Each project is read a sector at a time (the kernel's FOPEN / FREAD into DATBUF), a line at a time into LNB, so
; none needs to fit in memory. At most 20 projects (more: the first 20 the folder holds).
        CPU     1802
        INCL    "ltos.inc"
        INCL    "kapi.inc"
        INCL    "out/ksyms.inc"
        INCL    "out/ltplansyms.inc"

TABLE   EQU     OVTOP           ; a project's line: EN_SZ bytes (20: to $6AFF) -
EN_SZ   EQU     64              ;  (64: a line never crosses a page)
E_NAME  EQU     0               ;  its name (8 + 0)
E_ST    EQU     9               ;  its status
E_DONE  EQU     10              ;  tasks done
E_TOT   EQU     11              ;  tasks
E_LATE  EQU     12              ;  tasks late
E_HNX   EQU     13              ;  1: E_NXT is the next due (YY MM DD)
E_NXT   EQU     14
E_HEND  EQU     17              ;  1: E_END is its end
E_END   EQU     18
E_TIT   EQU     21              ;  its title (30 + 0)
TITW    EQU     TITMAX
PMAX    EQU     20
LNB     EQU     EXTRA           ; a line being read (LNMAX + 0)
LNMAX   EQU     120

        ORG     OVLA
        DW      PEND            ; this LTPLAN's
        DB      0               ; part 0
        LBR     VSCR            ; OVLA + 3: the screen
        LBR     VLIST           ; OVLA + 6: -l

; ==== -l: the projects to the output
VLIST:  SEP     R4              ; the output from here on: where the line said (hold.inc)
        DW      GOUTO
        SEP     R4
        DW      VSCAN
        SEP     R4              ; ... and rubbed out
        DW      STUPE
        LOAD    RD, NP
        LDN     RD
        LBNZ    VL1
        SEP     R4
        DW      PIN
        DB      'No projects yet: LTPLAN -n NAME makes one.',0DH,0AH,0
        LBR     K_MAIN
VL1:    LOAD    RD, OMODE
        LDI     0
        STR     RD
        LOAD    R8, VHEAD
        SEP     R4
        DW      TSTR
        SEP     R4
        DW      CRLF
        LOAD    RD, VR
        LDI     0
        STR     RD
VL2:    LOAD    RD, NP
        LDN     RD
        STR     R2
        LOAD    RD, VR
        LDN     RD
        SM
        LBDF    VL9
        SEP     R4
        DW      PIN
        DB      '  ',0
        LOAD    RD, VR
        LDN     RD
        SEP     R4
        DW      VROWI
        SEP     R4
        DW      CRLF
        LOAD    RD, VR
        LDN     RD
        ADI     1
        STR     RD
        LBR     VL2
VL9:    LOAD    RD, OMODE
        LDI     3
        STR     RD
        SEP     R4
        DW      VCOUNT
        SEP     R4
        DW      PIN
        DB      '.',0DH,0AH,0
        LBR     K_MAIN

; ==== the screen
VSCR:   SEP     R4
        DW      VSCAN
        LOAD    RD, OMODE
        LDI     1
        STR     RD
        LOAD    RD, MSGROW      ; its messages: row 23 (the projects to row 22)
        LDI     23
        STR     RD
        SEP     R4              ; (back from a project: the cursor on it)
        DW      VFIND
        SEP     R4
        DW      PIN
        DB      1BH,'[0m',1BH,'[?25l',1BH,'[2J',0
        LDI     1
        SEP     R4
        DW      GOTO
        SEP     R4
        DW      PIN
        DB      1BH,'[7m LTPLAN ',1BH,'[0m  ',0
        SEP     R4
        DW      VCOUNT
        SEP     R4
        DW      PTODAY
        LDI     2
        SEP     R4
        DW      GOTO
        LOAD    R8, VHEAD
        SEP     R4
        DW      TSTR
        LDI     24
        SEP     R4
        DW      GOTO
        SEP     R4
        DW      PIN
        DB      'Enter open  A new  E edit  S stat  R report  C archive  Y sync  ? keys  ^Q quit',0
VDRAW:  LOAD    RD, VR          ; the rows (VR: VROWI uses every register)
        LDI     0
        STR     RD
VD1:    LOAD    RD, VR
        LDN     RD
        PLO     R9
        ADI     LROW
        SEP     R4
        DW      GOTO
        LOAD    RD, NP
        LDN     RD
        STR     R2
        GLO     R9
        SM
        LBDF    VD4
        LOAD    RD, VCUR
        LDN     RD
        STR     R2
        GLO     R9
        XOR
        LBNZ    VD2
        SEP     R4
        DW      PIN
        DB      '> ',0
        LBR     VD3
VD2:    SEP     R4
        DW      PIN
        DB      '  ',0
VD3:    GLO     R9
        SEP     R4
        DW      VROWI
        LOAD    RD, VR
        LDN     RD
        PLO     R9
        LBR     VD5
VD4:    GLO     R9              ; past the end (the first row of none says so)
        LBNZ    VD5
        LOAD    RD, NP
        LDN     RD
        LBNZ    VD5
        SEP     R4
        DW      PIN
        DB      '  No projects yet: A makes one.',0
VD5:    SEP     R4
        DW      EOL
        LOAD    RD, VR
        LDN     RD
        ADI     1
        STR     RD
        XRI     PMAX
        LBNZ    VD1
VKEY:   SEP     R4
        DW      RKEYV
        LOAD    RD, MSGON
        LDN     RD
        LBZ     VK1
        LDI     0
        STR     RD
        SEP     R4
        DW      CLRMSG
VK1:    LOAD    RD, KEY
        LDN     RD
        SEP     R4
        DW      UPC
        PLO     R7
        XRI     KUP
        LBZ     VUP
        GLO     R7
        XRI     KDOWN
        LBZ     VDN
        GLO     R7
        XRI     0DH
        LBZ     VOPEN
        GLO     R7
        XRI     'N'
        LBZ     VNEW
        GLO     R7
        XRI     'S'
        LBZ     VSTAT
        GLO     R7
        XRI     'E'
        LBZ     VEDIT
        GLO     R7
        XRI     'H'             ; (as in a project)
        LBZ     VEDIT
        GLO     R7
        XRI     'Y'
        LBZ     VSYNC
        GLO     R7
        XRI     'R'
        LBZ     VREP
        GLO     R7
        XRI     'A'
        LBZ     VNEW
        GLO     R7
        XRI     'C'
        LBZ     VARCH
        GLO     R7
        XRI     '?'
        LBZ     VKEYS
        GLO     R7
        XRI     0BH             ; ^K, as ?
        LBZ     VKEYS
        GLO     R7
        XRI     11H             ; ^Q
        LBNZ    VKEY
        SEP     R4              ; quit (through LTPSYNC if a project was saved)
        DW      PIN
        DB      1BH,'[?25h',1BH,'[2J',1BH,'[H',0
        LBR     LEAVE
VREP:   SEP     R4              ; R: its report (LTPLAN2.OVL), then this again
        DW      VPICK
        LBDF    VKEY
        LDI     5
        LBR     P2GO
VARCH:  SEP     R4              ; C: archive it (LTPLAN2.OVL), after a Y
        DW      VPICK
        LBDF    VKEY
        LOAD    R8, QARCH
        SEP     R4
        DW      ASKYN
        LBNF    VKEY
        LDI     6
        LBR     P2GO
QARCH:  DB      'Archive it (marked done, moved to /PLANS/DONE)? Y/N ',0
VSYNC:  SEP     R4              ; Y: LTPSYNC, then this again
        DW      PIN
        DB      1BH,'[?25h',1BH,'[2J',1BH,'[H',0
        LBR     SYNCGO
VUP:    LOAD    RD, VCUR
        LDN     RD
        LBZ     VKEY
        SMI     1
        STR     RD
        LBR     VDRAW
VDN:    LOAD    RD, VCUR
        LDN     RD
        ADI     1
        PLO     R8
        LOAD    RC, NP
        LDN     RC
        STR     R2
        GLO     R8
        SM
        LBDF    VKEY
        GLO     R8
        STR     RD
        LBR     VDRAW
VOPEN:  SEP     R4              ; Enter: the project on the screen (LTPLAN.PRG's OPENGO)
        DW      VPICK
        LBDF    VKEY
        LBR     OPENGO
VSTAT:  SEP     R4              ; S: its status (STATGO saves it, then this again)
        DW      VPICK
        LBDF    VKEY
        LOAD    R8, QSTAT
        SEP     R4
        DW      SHOWMSG
        SEP     R4
        DW      RKEYV
        SEP     R4
        DW      CLRMSG
        LOAD    RD, KEY
        LDN     RD
        SEP     R4
        DW      UPC
        PLO     R7
        LOAD    R8, PSKEYS
        LDI     0
        PLO     RC
VST1:   LDA     R8
        LBZ     VKEY
        STR     R2
        GLO     R7
        XOR
        LBZ     VST2
        INC     RC
        LBR     VST1
VST2:   LOAD    RD, NEWST
        GLO     RC
        STR     RD
        LOAD    RD, LBUF        ; the title stays, the overview next
        LDI     0
        STR     RD
        LOAD    RD, MARK
        LDI     0
        STR     RD
        LBR     STATGO
; VEDIT: E - its name and its title: both asked, each with what it is now; the title saved (STATGO), then if the name
;        is new, LTPSYNC -o -m OLD NEW (LTPLAN2.OVL)
VEDIT:  SEP     R4
        DW      VPICK
        LBDF    VKEY
        LOAD    RA, PNAME       ; OLDNM and LBUF = the name
        LOAD    RD, OLDNM
        LOAD    R8, LBUF
VE1:    LDA     RA
        STR     RD
        STR     R8
        INC     RD
        INC     R8
        LBNZ    VE1
        LOAD    RD, EDF
        LDI     1
        STR     RD
        LOAD    R8, QENAME
        LBR     VN15
VNEW:   LOAD    RD, EDF
        LDI     0
        STR     RD
        LOAD    RD, NP          ; A, N: a new project - its name, its title (NEWGO makes it and opens it)
        LDN     RD
        XRI     PMAX
        LBNZ    VN1
        LOAD    R8, MVFULL
        LBR     VMSG
VN1:    LOAD    RD, LBUF
        LDI     0
        STR     RD
        LOAD    R8, QPNAME
VN15:   LOAD    RD, GLMAX
        LDI     8
        STR     RD
VN2:    SEP     R4
        DW      GETLINE
        LBDF    VCANC
        LOAD    RF, LBUF        ; letters and digits, upper case -> PNAME
        SEP     R4
        DW      K_SKIPSP
        LOAD    RD, PNAME
        LDI     8
        PLO     RC
VN3:    LDN     RF
        LBZ     VN5
        XRI     ' '
        LBZ     VN5
        GLO     RC
        LBZ     VNBAD
        LDA     RF
        SEP     R4
        DW      UPC
        STR     RD
        INC     RD
        DEC     RC
        SMI     '0'
        LBNF    VNBAD
        SMI     10
        LBNF    VN3
        SMI     'A' - '0' - 10
        LBNF    VNBAD
        SMI     26
        LBDF    VNBAD
        LBR     VN3
VN5:    LDI     0
        STR     RD
        GLO     RC              ; nothing typed?
        XRI     8
        LBZ     VNBAD
        LOAD    RD, EDF         ; E, and the name it has: that is all right
        LDN     RD
        LBZ     VN52
        SEP     R4
        DW      VSAMEN
        LBZ     VE3
VN52:   SEP     R4              ; one of that name already?
        DW      VFIND
        LBNF    VNSAME
        LOAD    RD, EDF
        LDN     RD
        LBNZ    VE3
        LOAD    RD, LBUF        ; the title
        LDI     0
        STR     RD
        LOAD    RD, GLMAX
        LDI     TITMAX
        STR     RD
        LOAD    R8, QPTIT
        SEP     R4
        DW      GETLINE
        LBDF    VCANC
        LOAD    RF, LBUF
        SEP     R4
        DW      K_SKIPSP
        LOAD    R8, TITLE
        LDI     TITMAX
        PLO     R7
        SEP     R4
        DW      COPYS
        LBNZ    VN7
        LOAD    RA, PNAME       ; none: the name
        LOAD    RD, TITLE
VN6:    LDA     RA
        STR     RD
        INC     RD
        LBNZ    VN6
VN7:    LBR     NEWGO
VE3:    LOAD    RD, VCUR        ; E: the title, as it is
        LDN     RD
        SEP     R4
        DW      VENT
        GLO     RA
        ADI     E_TIT
        PLO     RA              ; (a line never crosses a page)
        LOAD    RD, LBUF
VE4:    LDA     RA
        STR     RD
        INC     RD
        LBNZ    VE4
        LOAD    RD, GLMAX
        LDI     TITMAX
        STR     RD
        LOAD    R8, QETIT
        SEP     R4
        DW      GETLINE
        LBDF    VCANC
        LOAD    RF, LBUF        ; without the spaces around it (nothing: it stays as it was)
        SEP     R4
        DW      K_SKIPSP
        LOAD    R8, LBUF
        LDI     TITMAX
        PLO     R7
        SEP     R4
        DW      COPYS
        LOAD    RD, VCUR        ; its status stays
        LDN     RD
        SEP     R4
        DW      VENT
        GLO     RA
        ADI     E_ST
        PLO     RA
        LDN     RA
        PLO     RC
        LOAD    RD, NEWST
        GLO     RC
        STR     RD
        LOAD    RD, MARK
        LDI     0
        STR     RD
        SEP     R4
        DW      VSAMEN
        LBZ     STATGO
        LOAD    RA, SMOVE       ; a new name: MARK = the command, PNAME = the old name
VE5:    LDA     RA
        STR     RD
        INC     RD
        LBNZ    VE5
        DEC     RD
        LOAD    RA, OLDNM
VE6:    LDA     RA
        STR     RD
        INC     RD
        LBNZ    VE6
        DEC     RD
        LDI     ' '
        STR     RD
        INC     RD
        LOAD    RA, PNAME
VE7:    LDA     RA
        STR     RD
        INC     RD
        LBNZ    VE7
        LOAD    RA, OLDNM
        LOAD    RD, PNAME
VE8:    LDA     RA
        STR     RD
        INC     RD
        LBNZ    VE8
        SEP     R4
        DW      PIN
        DB      1BH,'[?25h',1BH,'[2J',1BH,'[H',0
        LBR     STATGO
; VSAMEN: D = 0: PNAME is the name it has (OLDNM). (RA RC used; RD kept)
VSAMEN: LOAD    RA, OLDNM
        LOAD    RC, PNAME
VSA1:   LDA     RC
        STR     R2
        LDA     RA
        XOR
        LBNZ    VSA9
        LDN     R2
        LBNZ    VSA1
VSA9:   SEP     R5
SMOVE:  DB      'LTPSYNC -o -m ',0
VNBAD:  LOAD    R8, QPNAME2
        LBR     VN2
VNSAME: LOAD    R8, MVSAME
VMSG:   SEP     R4
        DW      SHOWMSG
        LBR     VKEY
VCANC:  SEP     R4
        DW      CLRMSG
        LBR     VKEY
; VPICK: PNAME = the project at the cursor; DF = 1: none
VPICK:  LOAD    RD, NP
        LDN     RD
        LBZ     VP8
        LOAD    RD, VCUR
        LDN     RD
        SEP     R4
        DW      VENT
        LOAD    RD, PNAME
VP1:    LDA     RA
        STR     RD
        INC     RD
        LBNZ    VP1
        ADI     0
        SEP     R5
VP8:    SMI     0
        SEP     R5
; VFIND: VCUR = the place of the project PNAME; DF = 1: none (R9 used)
VFIND:  LDI     0
        PLO     R9
VF1:    LOAD    RD, NP
        LDN     RD
        STR     R2
        GLO     R9
        SM
        LBDF    VF9
        GLO     R9
        SEP     R4
        DW      VENT
        LOAD    RD, PNAME
VF2:    LDA     RD
        STR     R2
        LDA     RA
        XOR
        LBNZ    VF3
        LDN     R2
        LBNZ    VF2
        LOAD    RD, VCUR        ; the same
        GLO     R9
        STR     RD
        ADI     0
        SEP     R5
VF3:    INC     R9
        LBR     VF1
VF9:    SEP     R5
VHEAD:  DB      '  Name     Title            Status  Progress    Done Next due   Late Ends',0
QPNAME: DB      'New project',39,'s name (8 letters or digits): ',0
QPNAME2: DB     'A name of 8 letters or digits at most: ',0
QENAME: DB      'Name (8 letters or digits): ',0
QETIT:  DB      'Title: ',0
QPTIT:  DB      'Its title (Enter: the name): ',0
MVFULL: DB      'This list holds 20 projects.',0
MVSAME: DB      'There is a project of that name already.',0

; ---- a project's line
; VCOUNT: "5 projects, 3 active"
VCOUNT: LOAD    RD, NP
        LDN     RD
        SEP     R4
        DW      PN
        SEP     R4
        DW      PIN
        DB      ' projects, ',0
        LOAD    RD, NA
        LDN     RD
        SEP     R4
        DW      PN
        SEP     R4
        DW      PIN
        DB      ' active',0
        SEP     R5
; VENT: D = a place in the list -> RA = its project's line (IDX)
VENT:   ADI     LOW(IDX)
        PLO     RA
        LDI     HIGH(IDX)
        ADCI    0
        PHI     RA
        LDN     RA
; ENTADR: D = a project's number -> RA = its line in TABLE
ENTADR: PLO     RC
        LOAD    RA, TABLE
EA1:    GLO     RC
        LBZ     EA9
        GLO     RA
        ADI     EN_SZ
        PLO     RA
        GHI     RA
        ADCI    0
        PHI     RA
        DEC     RC
        LBR     EA1
EA9:    SEP     R5
; VROWI: the project at place D: name, title, status, bar, done/all, next due, late, end
VROWI:  SEP     R4
        DW      VENT
        GLO     RA              ; the name
        PLO     R8
        GHI     RA
        PHI     R8
        LDI     8
        SEP     R4
        DW      PADS
        GLO     RA              ; the title
        ADI     E_TIT
        PLO     R8
        GHI     RA
        PHI     R8
        LDI     16
        SEP     R4
        DW      PADS
        GLO     RA              ; the status
        ADI     E_ST
        PLO     R8
        GHI     RA
        PHI     R8
        LDN     R8
        PLO     RC
        LOAD    R8, STWORDS
VR1:    GLO     RC
        LBZ     VR2
VR11:   LDA     R8
        LBNZ    VR11
        DEC     RC
        LBR     VR1
VR2:    LDI     7
        SEP     R4
        DW      PADS
        SEP     R4
        DW      VBAR
        LDI     ' '
        SEP     R4
        DW      PUTC
        SEP     R4              ; done/all
        DW      VAT
        DB      E_DONE
        SEP     R4
        DW      PN2R
        LDI     '/'
        SEP     R4
        DW      PUTC
        SEP     R4
        DW      VAT
        DB      E_TOT
        SEP     R4
        DW      PN
        SEP     R4
        DW      VAT
        DB      E_TOT
        SMI     10
        LBDF    VR3
        LDI     ' '
        SEP     R4
        DW      PUTC
VR3:    LDI     ' '
        SEP     R4
        DW      PUTC
        SEP     R4              ; the next due: reverse if overdue (on the screen)
        DW      VAT
        DB      E_HNX
        LBZ     VR6
        SEP     R4
        DW      VAT
        DB      E_LATE
        LBZ     VR4
        LOAD    RD, OMODE
        LDN     RD
        XRI     1
        LBNZ    VR4
        SEP     R4
        DW      PIN
        DB      1BH,'[7m',0
VR4:    GLO     RA
        ADI     E_NXT
        PLO     R8
        GHI     RA
        PHI     R8
        SEP     R4
        DW      PDATE3
        LOAD    RD, OMODE
        LDN     RD
        XRI     1
        LBNZ    VR7
        SEP     R4
        DW      PIN
        DB      1BH,'[0m',0
        LBR     VR7
VR6:    SEP     R4
        DW      PIN
        DB      '          ',0
VR7:    LDI     ' '
        SEP     R4
        DW      PUTC
        SEP     R4              ; late
        DW      VAT
        DB      E_LATE
        LBZ     VR8
        SEP     R4
        DW      PIN
        DB      '  ',0
        SEP     R4
        DW      VAT
        DB      E_LATE
        SEP     R4
        DW      PN2R
        LBR     VR9
VR8:    SEP     R4
        DW      PIN
        DB      '    ',0
VR9:    SEP     R4              ; the end
        DW      VAT
        DB      E_HEND
        LBZ     VR10
        SEP     R4
        DW      PIN
        DB      ' ',0
        GLO     RA
        ADI     E_END
        PLO     R8
        GHI     RA
        PHI     R8
        LBR     PDATE3
VR10:   SEP     R5
; VAT: D = the byte at RA + the byte after the call (R6 past it; RD used)
VAT:    LDA     R6
        STR     R2
        GLO     RA
        ADD
        PLO     RD
        GHI     RA
        ADCI    0
        PHI     RD
        LDN     RD
        SEP     R5
; PN2R: D (0-99) in two columns
PN2R:   STXD
        SMI     10
        LBDF    P2R1
        LDI     ' '
        SEP     R4
        DW      PUTC
P2R1:   IRX
        LDX
        LBR     PN
; PADS: the text at R8, D characters at most, then spaces to D, then one more (RC used)
PADS:   PLO     RC
PD1:    GLO     RC
        LBZ     PD3
        LDA     R8
        LBZ     PD2
        SEP     R4
        DW      PUTC
        DEC     RC
        LBR     PD1
PD2:    GLO     RC              ; spaces for the rest
        LBZ     PD3
        LDI     ' '
        SEP     R4
        DW      PUTC
        DEC     RC
        LBR     PD2
PD3:    LDI     ' '
        LBR     PUTC
; VBAR: 10 columns, the share done: reverse-video spaces on the screen (# to the output), then dots
VBAR:   SEP     R4
        DW      VAT
        DB      E_DONE
        PLO     R9              ; R9 = done x 10: x 2 kept in R7, x 8, then added
        LDI     0
        PHI     R9
        SEP     R4
        DW      VX2
        GHI     R9
        PHI     R7
        GLO     R9
        PLO     R7
        SEP     R4
        DW      VX2
        SEP     R4
        DW      VX2
        GLO     R7
        STR     R2
        GLO     R9
        ADD
        PLO     R9
        GHI     R7
        STR     R2
        GHI     R9
        ADC
        PHI     R9
        SEP     R4
        DW      VAT
        DB      E_TOT
        PLO     RC              ; RC.0 = all; RB.0 = columns full
        LDI     0
        PLO     RB
        GLO     RC
        LBZ     VB3
        PLO     R7              ; R7 = all x (columns + 1)
        LDI     0
        PHI     R7
VB1:    GLO     RB
        XRI     10
        LBZ     VB3
        GLO     R7              ; R9 - R7 >= 0: one more full
        STR     R2
        GLO     R9
        SM
        GHI     R7
        STR     R2
        GHI     R9
        SMB
        LBNF    VB3
        INC     RB
        GLO     RC
        STR     R2
        GLO     R7
        ADD
        PLO     R7
        GHI     R7
        ADCI    0
        PHI     R7
        LBR     VB1
VB3:    LOAD    RD, OMODE       ; RB.0 full, 10 - it dots
        LDN     RD
        XRI     1
        LBNZ    VB4
        SEP     R4
        DW      PIN
        DB      1BH,'[7m',0
VB4:    LDI     10
        PLO     RC
VB5:    GLO     RB
        LBZ     VB7
        DEC     RB
        DEC     RC
        LOAD    RD, OMODE
        LDN     RD
        XRI     1
        LBZ     VB6
        LDI     '#'
        LSKP
VB6:    LDI     ' '
        SEP     R4
        DW      PUTC
        LBR     VB5
VB7:    LOAD    RD, OMODE
        LDN     RD
        XRI     1
        LBNZ    VB8
        SEP     R4
        DW      PIN
        DB      1BH,'[0m',0
VB8:    GLO     RC
        LBZ     VB9
        LDI     '.'
        SEP     R4
        DW      PUTC
        DEC     RC
        LBR     VB8
VB9:    SEP     R5
VX2:    GLO     R9              ; R9 x 2
        SHL
        PLO     R9
        GHI     R9
        SHLC
        PHI     R9
        SEP     R5

; ==== reading the projects
; VSCAN: TABLE = /PLANS/*.PLN (20 at most), each read for its title, status, end and tasks; IDX = their order
VSCAN:  LOAD    RD, NP
        LDI     0
        STR     RD
        INC     RD              ; (NA)
        STR     RD
        LOAD    RF, SPLX        ; /PLANS: not there - none
        LOAD    RD, FN11
        SEP     R4
        DW      K_PARSE
        LBDF    VS9
        LOAD    RD, KS_WDIR
        LOAD    RA, PLDIR
        LDA     RD
        STR     RA
        INC     RA
        LDN     RD
        STR     RA
        LOAD    RA, PATPLN      ; ????????PLN
        LOAD    RD, KS_PAT
        LDI     11
        PLO     RC
VS1:    LDA     RA
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        LBNZ    VS1
        SEP     R4
        DW      KS_DOPEN
VS2:    SEP     R4
        DW      KS_DNEXT
        LBDF    VS5
        LOAD    RD, KS_DATTR
        LDN     RD
        ANI     10H
        LBNZ    VS2
        LOAD    RD, NP
        LDN     RD
        XRI     PMAX
        LBZ     VS5
        LDN     RD
        SEP     R4
        DW      ENTADR
        GLO     RA              ; the line cleared
        PLO     R8
        GHI     RA
        PHI     R8
        LDI     EN_SZ
        PLO     RC
VS3:    LDI     0
        STR     R8
        INC     R8
        DEC     RC
        GLO     RC
        LBNZ    VS3
        LDI     8               ; its name (to a space)
        PLO     RC
VS4:    LDN     RF
        XRI     ' '
        LBZ     VS45
        LDA     RF
        STR     RA
        INC     RA
        DEC     RC
        GLO     RC
        LBNZ    VS4
VS45:   LOAD    RD, NP
        LDN     RD
        ADI     1
        STR     RD
        LBR     VS2
VS5:    LDI     0               ; each read; IDX = 0, 1, ..
        PLO     R9
VS6:    LOAD    RD, NP
        LDN     RD
        STR     R2
        GLO     R9
        SM
        LBDF    VS7
        GLO     R9
        ADI     LOW(IDX)
        PLO     RD
        LDI     HIGH(IDX)
        ADCI    0
        PHI     RD
        GLO     R9
        STR     RD
        LOAD    RD, VI
        GLO     R9
        STR     RD
        SEP     R4
        DW      SCAN1
        LOAD    RD, VI
        LDN     RD
        PLO     R9
        INC     R9
        LBR     VS6
VS7:    LDI     0               ; NA: the active ones
        PLO     R9
VS70:   LOAD    RD, NP
        LDN     RD
        STR     R2
        GLO     R9
        SM
        LBDF    VS7A
        GLO     R9
        SEP     R4
        DW      VRANK
        LBNZ    VS70A
        LOAD    RD, NA
        LDN     RD
        ADI     1
        STR     RD
VS70A:  INC     R9
        LBR     VS70
VS7A:   LDI     1               ; IDX in order: active, planned, on hold, done (an insertion sort)
        PLO     R9
VS71:   LOAD    RD, NP
        LDN     RD
        STR     R2
        GLO     R9
        SM
        LBDF    VS9
        GLO     R9
        PHI     R9              ; R9.1 = j
VS72:   GHI     R9
        LBZ     VS75
        SEP     R4              ; rank of IDX[j-1] > rank of IDX[j]: swapped
        DW      VRANKJ
        PLO     R7
        GHI     R9
        SMI     1
        SEP     R4
        DW      VRANK
        STR     R2
        GLO     R7
        SM                      ; rank j - rank (j-1)
        LBDF    VS75
        GHI     R9
        ADI     LOW(IDX - 1)
        PLO     RD
        LDI     HIGH(IDX - 1)
        ADCI    0
        PHI     RD
        LDA     RD
        PLO     R7
        LDN     RD
        DEC     RD
        STR     RD
        INC     RD
        GLO     R7
        STR     RD
        GHI     R9
        SMI     1
        PHI     R9
        LBR     VS72
VS75:   INC     R9
        LBR     VS71
VS9:    SEP     R5
VRANKJ: GHI     R9
VRANK:  SEP     R4              ; D = a place -> its rank (RANKT of its status)
        DW      VENT
        GLO     RA
        ADI     E_ST
        PLO     RA
        LDN     RA
        ADI     LOW(RANKT)
        PLO     RD
        LDI     HIGH(RANKT)
        ADCI    0
        PHI     RD
        LDN     RD
        SEP     R5
RANKT:  DB      1, 0, 2, 3      ; planned 1, active 0, on hold 2, done 3
SPLX:   DB      '/PLANS/X',0
PATPLN: DB      '????????PLN'
; SCAN1: project VI read, a sector at a time, a line at a time
SCAN1:  LOAD    RD, MARK        ; no task numbers seen yet
        LDI     100
        PLO     RC
SC00:   LDI     0
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        LBNZ    SC00
        SEP     R4
        DW      VLINE
        LDI     1               ; active unless it says; its title: its name unless it says
        STR     R2
        GLO     RA
        ADI     E_ST
        PLO     RD
        GHI     RA
        PHI     RD
        LDN     R2
        STR     RD
        GLO     RA
        ADI     E_TIT
        PLO     RD
        GHI     RA
        PHI     RD
        GLO     RA
        PLO     R8
        GHI     RA
        PHI     R8
SC0:    LDA     R8
        STR     RD
        INC     RD
        LBNZ    SC0
        LOAD    RD, FN11        ; its file: NAME (to 8 with spaces) PLN, in /PLANS
        LDI     8
        PLO     RC
        GLO     RA
        PLO     R8
        GHI     RA
        PHI     R8
SC1:    LDN     R8
        LBZ     SC2
        INC     R8
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        LBNZ    SC1
        LBR     SC3
SC2:    LDI     ' '
        STR     RD
        INC     RD
        DEC     RC
        GLO     RC
        LBNZ    SC2
SC3:    LDI     'P'
        STR     RD
        INC     RD
        LDI     'L'
        STR     RD
        INC     RD
        LDI     'N'
        STR     RD
        LOAD    RD, PLDIR
        LOAD    RA, KS_WDIR
        LDA     RD
        STR     RA
        INC     RA
        LDN     RD
        STR     RA
        LOAD    RD, FN11
        SEP     R4
        DW      KS_FINDN
        LBDF    SC9
        SEP     R4
        DW      KS_FOPEN
        LOAD    RD, LNL
        LDI     0
        STR     RD
SC4:    SEP     R4              ; a sector (RC its bytes) - KS_FREAD uses R7-RB
        DW      KS_FREAD
        LBDF    SC8
        LOAD    RF, KS_DATBUF
SC5:    GLO     RC
        LBNZ    SC6
        GHI     RC
        LBZ     SC4
SC6:    DEC     RC
        LDA     RF
        PLO     RB
        XRI     0AH
        LBNZ    SC7
        LOAD    RD, SVF         ; a line's end: RF RC kept over it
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
        SEP     R4
        DW      VPROC
        LOAD    RD, SVF
        LDA     RD
        PHI     RF
        LDA     RD
        PLO     RF
        LDA     RD
        PHI     RC
        LDN     RD
        PLO     RC
        LBR     SC5
SC7:    GLO     RB
        XRI     0DH
        LBZ     SC5
        LOAD    RD, LNL         ; kept, if it fits
        LDN     RD
        XRI     LNMAX
        LBZ     SC5
        LDN     RD
        ADI     1
        STR     RD
        SMI     1
        ADI     LOW(LNB)
        PLO     RD
        LDI     HIGH(LNB)
        PHI     RD
        GLO     RB
        STR     RD
        LBR     SC5
SC8:    LOAD    RD, LNL         ; the last line, with no LF
        LDN     RD
        LBZ     SC9
        SEP     R4
        DW      VPROC
SC9:    SEP     R5
VLINE:  LOAD    RD, VI          ; RA = project VI's line
        LDN     RD
        LBR     ENTADR
; VPROC: the line in LNB (LNL long) for project VI
VPROC:  LOAD    RD, LNL         ; a 0 after it
        LDN     RD
        PLO     RC
        LDI     0
        STR     RD
        GLO     RC
        ADI     LOW(LNB)
        PLO     RD
        LDI     HIGH(LNB)
        PHI     RD
        LDI     0
        STR     RD
        LOAD    RF, LNB
        SEP     R4
        DW      SKIPWS
        LDN     RF
        LBZ     VP9
        SMI     '0'
        LBNF    VPH
        SMI     10
        LBNF    VPT
VPH:    LOAD    R8, HDRKW       ; PROJECT: STATUS: ENDS:
        SEP     R4
        DW      KWHDR
        LBZ     VP9
        PLO     R7
        SEP     R4
        DW      SKIPWS
        GLO     R7
        XRI     1
        LBNZ    VPH2
        SEP     R4              ; the title
        DW      VLINE
        GLO     RA
        ADI     E_TIT
        PLO     R8
        GHI     RA
        PHI     R8
        LDI     TITW
        PLO     R7
        LBR     COPYS
VPH2:   GLO     R7
        XRI     2
        LBNZ    VPH3
        LOAD    R8, STKW        ; the status
        SEP     R4
        DW      KWHDR
        LBZ     VP9
        ADI     LOW(STMAP - 1)
        PLO     RD
        LDI     HIGH(STMAP - 1)
        ADCI    0
        PHI     RD
        LDN     RD
        PLO     R7
        SEP     R4
        DW      VLINE
        GLO     RA
        ADI     E_ST
        PLO     RA
        GLO     R7
        STR     RA
        SEP     R5
VPH3:   GLO     R7
        XRI     3
        LBNZ    VP9
        SEP     R4              ; the end
        DW      VDATE
        LBDF    VP9
        SEP     R4
        DW      VLINE
        GLO     RA
        ADI     E_HEND
        PLO     R8
        GHI     RA
        PHI     R8
        LBR     VSETD
VP9:    SEP     R5
VPT:    SEP     R4              ; a task: its number (1-99, not seen before in this project: as LTPLAN reads it),
        DW      DECNUM          ;  [x], its due date
        GHI     RD
        LBNZ    VP9
        GLO     RD
        LBZ     VP9
        SMI     100
        LBDF    VP9
        GLO     RD
        ADI     LOW(MARK)
        PLO     RD
        LDI     HIGH(MARK)
        PHI     RD
        LDN     RD
        LBNZ    VP9
        LDI     1
        STR     RD
        SEP     R4
        DW      SKIPWS
        LDI     0
        PLO     R9              ; R9.0 = 1: done
        LDN     RF
        XRI     '['
        LBNZ    VT3
        INC     RF
        LDA     RF
        PLO     RB
        LDN     RF
        XRI     ']'
        LBNZ    VT3
        INC     RF
        LOAD    R8, STCH        ; not ' ' '~' '?': done
        LDI     3
        PLO     RC
VT1:    GLO     RB
        STR     R2
        LDA     R8
        XOR
        LBZ     VT3
        DEC     RC
        GLO     RC
        LBNZ    VT1
        INC     R9
VT3:    SEP     R4
        DW      SKIPWS
        SEP     R4
        DW      VDATE
        LDI     0
        SHLC                    ; R7.1 = 1: no date
        PHI     R7
        SEP     R4
        DW      VLINE
        GLO     RA              ; all + 1
        ADI     E_TOT
        PLO     RD
        GHI     RA
        PHI     RD
        LDN     RD
        ADI     1
        STR     RD
        GLO     R9
        LBZ     VT5
        DEC     RD              ; done + 1
        LDN     RD
        ADI     1
        STR     RD
        SEP     R5
VT5:    GHI     R7              ; not done, with a date: late? the next due?
        LBNZ    VP9
        LOAD    RD, HAVET
        LDN     RD
        LBZ     VT6
        LOAD    R8, PY          ; before today: late
        LOAD    R9, TY
        SEP     R4
        DW      VCMP
        LBDF    VT6
        SEP     R4
        DW      VLINE
        GLO     RA
        ADI     E_LATE
        PLO     RD
        GHI     RA
        PHI     RD
        LDN     RD
        ADI     1
        STR     RD
VT6:    SEP     R4              ; sooner than the next due so far (or the first): it
        DW      VLINE
        GLO     RA
        ADI     E_HNX
        PLO     R8
        GHI     RA
        PHI     R8
        LDN     R8
        LBZ     VSETD
        INC     R8
        GHI     R8
        PHI     R9
        GLO     R8
        PLO     R9
        LOAD    R8, PY
        SEP     R4
        DW      VCMP
        LBDF    VP9
        SEP     R4              ; sooner: it (VCMP moved R8 R9)
        DW      VLINE
        GLO     RA
        ADI     E_HNX
        PLO     R8
        GHI     RA
        PHI     R8
; VSETD: the flag at R8 = 1, the 3 bytes after it = PY PM PD
VSETD:  LDI     1
        STR     R8
        INC     R8
        LOAD    RD, PY
        LDA     RD
        STR     R8
        INC     R8
        LDA     RD
        STR     R8
        INC     R8
        LDN     RD
        STR     R8
        SEP     R5
; VDATE: a date at RF (YYYY-MM-DD) -> PY PM PD; DF = 1: none
VDATE:  LOAD    RD, STRICT
        LDI     1
        STR     RD
        SEP     R4
        DW      PARSEDT
        LOAD    RD, STRICT      ; (DF kept)
        LDI     0
        STR     RD
        SEP     R5
; VCMP: the date at R8 against the one at R9: DF = 0 if R8's is the earlier (R8 R9 moved)
VCMP:   LDI     3
        PLO     RC
VC1:    LDA     R9
        STR     R2
        LDA     R8
        SM
        LBNZ    VC9
        DEC     RC
        GLO     RC
        LBNZ    VC1
        SMI     0               ; the same: DF = 1
VC9:    SEP     R5

; ---- the overview's variables (0 in the file, so 0 each time it is loaded)
NP:     DB      0               ; NP NA, in this order
NA:     DB      0
VCUR:   DB      0
EDF:    DB      0               ; 1: E, not A
OLDNM:  DB      0, 0, 0, 0, 0, 0, 0, 0, 0
VR:     DB      0
VI:     DB      0
LNL:    DB      0
SVF:    DB      0, 0, 0, 0      ; RF RC over a line
PLDIR:  DB      0, 0
IDX:    DB      0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
OVEND:
        END
