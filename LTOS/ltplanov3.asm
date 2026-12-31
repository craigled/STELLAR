; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; ltplanov3.asm - LTPLAN3.OVL: what LTPLAN.PRG wants seldom, kept out of it to leave room for a project's file:
;   its usage, -l NAME (a project's tasks to the output), and H on a project's screen (the title, status, end and
;   note). Loaded by LTPLAN.PRG (OVLOAD 3) into the file's room (OVLA); it uses LTPLAN.PRG's names (out/ltplansyms.inc).
        CPU     1802
        INCL    "ltos.inc"
        INCL    "kapi.inc"
        INCL    "out/ksyms.inc"
        INCL    "out/ltplansyms.inc"

        ORG     OVLA
        DW      PEND            ; this LTPLAN's
        DB      3               ; part 3
        LBR     USAGE3          ; OVLA + 3: the usage, then FAILST
        LBR     LISTP3          ; OVLA + 6: -l NAME
        LBR     HEADED          ; OVLA + 9: H, then KCHG
        LBR     PKEYS           ; OVLA + 12: ? on a project, then SCREEN
        LBR     OKEYS           ; OVLA + 15: ? on the projects, then OVERVIEW
PKEYS:  SEP     R4
        DW      PIN
        DB      1BH,'[2J',1BH,'[H',1BH,'[7m LTPLAN - every key for a project ',1BH,'[0m',0DH,0AH
        DB      0DH,0AH
        DB      ' Up Down  choose a task',0DH,0AH
        DB      ' Space    next: to do, going on, done',0DH,0AH
        DB      ' W        waiting',0DH,0AH
        DB      ' A        add a task',0DH,0AH
        DB      ' E        edit its text',0DH,0AH
        DB      ' T        its due date',0DH,0AH
        DB      ' S        its start date',0DH,0AH
        DB      ' U        urgent, or not',0DH,0AH
        DB      ' M        a milestone, or not',0DH,0AH
        DB      ' P        the tasks it comes after',0DH,0AH
        DB      ' D Del    remove it',0DH,0AH
        DB      ' H        the title, status, end date and note',0DH,0AH
        DB      ' L        the timeline (there: arrows, D days, W weeks)',0DH,0AH
        DB      0DH,0AH
        DB      ' Esc      save, and back to the projects; drops a question',0DH,0AH
        DB      ' ^Q       save and leave',0DH,0AH
        DB      0DH,0AH
        DB      ' Any key: back.',0
        SEP     R4
        DW      RKEYV
        LBR     SCREEN
OKEYS:  SEP     R4
        DW      PIN
        DB      1BH,'[2J',1BH,'[H',1BH,'[7m LTPLAN - every key for the projects ',1BH,'[0m',0DH,0AH
        DB      0DH,0AH
        DB      ' Up Down  choose a project',0DH,0AH
        DB      ' Enter    open it',0DH,0AH
        DB      ' A        a new one',0DH,0AH
        DB      ' S        its status',0DH,0AH
        DB      ' R        a report of it',0DH,0AH
        DB      ' C        archive it (done, to /PLANS/DONE)',0DH,0AH
        DB      ' Y        sync with TODO',0DH,0AH
        DB      0DH,0AH
        DB      ' ^Q       leave',0DH,0AH
        DB      ' Esc      drops a question',0DH,0AH
        DB      0DH,0AH
        DB      ' Any key: back.',0
        SEP     R4
        DW      RKEYV
        LBR     OVERVIEW

USAGE3: SEP     R4
        DW      PIN
        DB      'Usage:  LTPLAN                    the projects (the overview)',0DH,0AH
        DB      '        LTPLAN NAME               the project on the screen',0DH,0AH
        DB      '        LTPLAN -n NAME [title]    a new project (/PLANS/NAME.PLN)',0DH,0AH
        DB      '        LTPLAN -l [NAME]          the projects, or its tasks',0DH,0AH
        DB      '        LTPLAN -d NAME n          task n done',0DH,0AH
        DB      '        LTPLAN -c NAME            its timeline',0DH,0AH
        DB      '        LTPLAN -r NAME            a report      -a NAME   archive it',0DH,0AH
        DB      '        LTPLAN -t OLD NEW [date]  a new project from OLD',0DH,0AH
        DB      '        LTPLAN -s                 TODO and the projects in step (LTPSYNC)',0DH,0AH,0
        LBR     FAILST
; ==== -l NAME (MODE 1)
LISTP3: SEP     R4              ; the output from here on: where the line said (hold.inc)
        DW      GOUTO
        LOAD    RD, OMODE       ; to the output
        LDI     0
        STR     RD
        SEP     R4
        DW      PHEAD
        SEP     R4
        DW      CRLF
        LOAD    RD, NOTE
        LDN     RD
        LBZ     LP1
        SEP     R4
        DW      PIN
        DB      '  ',0
        LOAD    R8, NOTE
        SEP     R4
        DW      TSTR
        SEP     R4
        DW      CRLF
LP1:    LDI     0
        PLO     R7
LP2:    LOAD    RD, NREC
        LDN     RD
        STR     R2
        GLO     R7
        SM
        LBDF    LP9
        SEP     R4
        DW      PIN
        DB      '  ',0
        GLO     R7
        SEP     R4
        DW      ORDP
        LDN     RD
        SEP     R4
        DW      RECADR
        SEP     R4
        DW      PROW
        SEP     R4
        DW      CRLF
        INC     R7
        LBR     LP2
LP9:    LOAD    RD, OMODE       ; the counts to the screen
        LDI     3
        STR     RD
        LOAD    RD, NREC
        LDN     RD
        LBNZ    LP91
        SEP     R4
        DW      PIN
        DB      'No tasks yet: LTPLAN ',0
        LOAD    R8, PNAME
        SEP     R4
        DW      TSTR
        SEP     R4
        DW      PIN
        DB      ' and A adds them.',0DH,0AH,0
        LBR     K_MAIN
LP91:   SEP     R4
        DW      PCOUNT
        SEP     R4
        DW      PIN
        DB      '.',0DH,0AH,0
        LBR     K_MAIN
; HEADED: H - the title, the status, the end, the note asked in turn (Esc: no more asked)
HEADED: LOAD    RA, TITLE
        LOAD    RD, LBUF
HE1:    LDA     RA
        STR     RD
        INC     RD
        LBNZ    HE1
        LOAD    RD, GLMAX
        LDI     TITMAX
        STR     RD
        LOAD    R8, QTITLE
        SEP     R4
        DW      GETLINE
        LBDF    HE9
        LOAD    RF, LBUF
        SEP     R4
        DW      K_SKIPSP
        LDN     RF
        LBZ     HE2
        LOAD    R8, TITLE
        LDI     TITMAX
        PLO     R7
        SEP     R4
        DW      COPYS
HE2:    LOAD    R8, QSTAT       ; the status: a key
        SEP     R4
        DW      SHOWMSG
        SEP     R4
        DW      RKEYV
        LOAD    RD, KEY
        LDN     RD
        XRI     1BH
        LBZ     HE9
        LDN     RD
        SEP     R4
        DW      UPC
        PLO     R7
        LOAD    R8, PSKEYS
        LDI     0
        PLO     RC
HE3:    LDA     R8
        LBZ     HE4
        STR     R2
        GLO     R7
        XOR
        LBZ     HE35
        INC     RC
        LBR     HE3
HE35:   LOAD    RD, PST
        GLO     RC
        STR     RD
HE4:    LOAD    RD, TDP         ; the end
        LDI     HIGH(ENDS)
        STR     RD
        INC     RD
        LDI     LOW(ENDS)
        STR     RD
        INC     RD
        LDI     HIGH(HASEND)
        STR     RD
        INC     RD
        LDI     LOW(HASEND)
        STR     RD
        INC     RD
        LDI     1
        STR     RD
        SEP     R4
        DW      DT2LB
        LOAD    R8, QENDS
        SEP     R4
        DW      ASKDATE
        LBDF    HE9
        LOAD    RA, NOTE        ; the note
        LOAD    RD, LBUF
HE5:    LDA     RA
        STR     RD
        INC     RD
        LBNZ    HE5
        LOAD    RD, GLMAX
        LDI     NOTMAX
        STR     RD
        LOAD    R8, QNOTE
        SEP     R4
        DW      GETLINE
        LBDF    HE9
        LOAD    RF, LBUF
        SEP     R4
        DW      K_SKIPSP
        LOAD    R8, NOTE
        LDI     NOTMAX
        PLO     R7
        SEP     R4
        DW      COPYS
HE9:    SEP     R4
        DW      CLRMSG
        LBR     KCHG
QTITLE: DB      'Title: ',0
QENDS:  DB      'Ends (Enter: none): ',0
QNOTE:  DB      'Note: ',0
OVEND:
        END
