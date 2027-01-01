; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; ltplanov3.asm - LTPLAN3.OVL: what LTPLAN.PRG wants seldom, kept out of it to leave room for a project's file:
;   some error messages, the keys (?), -l NAME (a project's tasks to the output), and on a project's screen H (the
;   title, status, end and note), N (a task's note) and D (a task removed). Loaded by LTPLAN.PRG (OVLOAD 3) into the
;   file's room (OVLA); it uses LTPLAN.PRG's names (out/ltplansyms.inc).
        CPU     1802
        INCL    "ltos.inc"
        INCL    "kapi.inc"
        INCL    "out/ksyms.inc"
        INCL    "out/ltplansyms.inc"

        ORG     OVLA
        DW      PEND            ; this LTPLAN's
        DB      3               ; part 3
        LBR     TROUBL          ; OVLA + 3: the trouble GLMAX, then FAILST
        LBR     LISTP3          ; OVLA + 6: -l NAME
        LBR     HEADED          ; OVLA + 9: H, then KCHG
        LBR     PKEYS           ; OVLA + 12: ? on a project, then SCREEN
        LBR     OKEYS           ; OVLA + 15: ? on the projects, then OVERVIEW
        LBR     NOTE3           ; OVLA + 18: N, a task's note, then KCHGF
        LBR     KREM3           ; OVLA + 21: D, a task removed, then KCHG
PKEYS:  SEP     R4
        DW      PIN
        DB      1BH,'[2J',1BH,'[H',1BH,'[7m LTPLAN - every key for a project ',1BH,'[0m',0DH,0AH
        DB      0DH,0AH
        DB      ' Up Down  choose a task',0DH,0AH
        DB      ' Space    next: to do, going on, done',0DH,0AH
        DB      ' W        waiting',0DH,0AH
        DB      ' A        add a task',0DH,0AH
        DB      ' E        edit its text',0DH,0AH
        DB      ' N        its note (+ in the list; empty: none)',0DH,0AH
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
        DB      ' E H      edit its name and title',0DH,0AH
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

; the troubles NOPROJ NOTASK TOOBIG TOOMANY BADNM SAMEPJ of LTPLAN.PRG (GLMAX 0-5)
TROUBL: LOAD    RD, GLMAX
        LDN     RD
        LBZ     NOPRJ3
        SMI     1
        LBZ     NOTSK3
        SMI     1
        LBZ     TOOBG3
        SMI     1
        LBNZ    TR4
        SEP     R4
        DW      PIN
        DB      'That project has more than 40 tasks.',0DH,0AH,0
        LBR     FAILST
TR4:    SMI     1
        LBZ     BADNM3
        SEP     R4
        DW      PIN
        DB      'There is a project of that name already: LTPLAN ',0
        LOAD    R8, PNAME
        SEP     R4
        DW      TSTR
        SEP     R4
        DW      PIN
        DB      ' opens it.',0DH,0AH,0
        LBR     FAILST
BADNM3: SEP     R4
        DW      PIN
        DB      'A project',39,'s name: up to 8 letters or digits.',0DH,0AH,0
        LBR     FAILST
TOOBG3: SEP     R4
        DW      PIN
        DB      'That project is too big for memory.',0DH,0AH,0
        LBR     FAILST
NOPRJ3: SEP     R4
        DW      PIN
        DB      'There is no project ',0
        LOAD    R8, PNAME
        SEP     R4
        DW      TSTR
        SEP     R4
        DW      PIN
        DB      ': LTPLAN -n ',0
        LOAD    R8, PNAME
        SEP     R4
        DW      TSTR
        SEP     R4
        DW      PIN
        DB      ' makes it.',0DH,0AH,0
        LBR     FAILST
NOTSK3: SEP     R4
        DW      PIN
        DB      'There is no such task: LTPLAN -l ',0
        LOAD    R8, PNAME
        SEP     R4
        DW      TSTR
        SEP     R4
        DW      PIN
        DB      ' shows their numbers.',0DH,0AH,0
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
        LDN     RA              ; its note, a line of its own
        SEP     R4
        DW      FINDNT
        LBDF    LP3
        SEP     R4
        DW      PIN
        DB      '       Note: ',0
        SEP     R4
        DW      PNT
        SEP     R4
        DW      CRLF
LP3:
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
; KREM3: D - the task at the cursor removed, after a Y, and its note
KREM3:  SEP     R4
        DW      CURREC
        LBDF    KLOOP
        LOAD    R8, QREM
        SEP     R4
        DW      ASKYN
        LBNF    KLOOP
        SEP     R4
        DW      TGTRA
        LDN     RA
        SEP     R4
        DW      DELNT
        SEP     R4
        DW      TGTRA
        SEP     R4
        DW      RECNUM
        SEP     R4
        DW      REMOVE
        LBR     KCHG
QREM:   DB      'Remove this task? Y/N ',0
; REMOVE: the task at place D in RECS removed: the ones after it moved down, its number out of every "comes
;         after", the list's order made again
REMOVE: PLO     R7
        SEP     R4
        DW      RECADR
        LDN     RA
        PHI     R7              ; R7.1 = its number
        GLO     RA              ; R9 = the next task's place, RA this one's
        ADI     RECSZ
        PLO     R9
        GHI     RA
        ADCI    0
        PHI     R9
        LOAD    RD, NREC        ; the bytes after it: (N - 1 - place) * 64
        LDN     RD
        SMI     1
        STR     RD
        STR     R2
        GLO     R7
        SD
        PLO     RC
        LDI     0
        PHI     RC
        LDI     6
        PLO     RB
RE1:    GLO     RC
        SHL
        PLO     RC
        GHI     RC
        SHLC
        PHI     RC
        DEC     RB
        GLO     RB
        LBNZ     RE1
RE2:    GLO     RC
        LBNZ    RE3
        GHI     RC
        LBZ     RE4
RE3:    LDA     R9
        STR     RA
        INC     RA
        DEC     RC
        LBR     RE2
RE4:    LDI     0               ; its number out of the others' "comes after"
        PLO     R7
RE5:    LOAD    RD, NREC
        LDN     RD
        STR     R2
        GLO     R7
        SM
        LBDF    RE9
        GLO     R7
        SEP     R4
        DW      RECADR
        GLO     RA
        ADI     T_DEP
        PLO     R8
        PLO     RD
        GHI     RA
        PHI     R8
        PHI     RD
        LDI     4               ; copied over itself, leaving it out, then 0s
        PLO     RC
RE6:    LDA     R8
        STR     R2
        GHI     R7
        XOR
        LBZ     RE7
        LDN     R2
        STR     RD
        INC     RD
RE7:    DEC     RC
        GLO     RC
        LBNZ    RE6
RE8:    GLO     RD
        STR     R2
        GLO     R8
        XOR
        LBZ     RE85
        LDI     0
        STR     RD
        INC     RD
        LBR     RE8
RE85:   INC     R7
        LBR     RE5
RE9:    LBR     ORD0
; NOTE3: N - the note of the task at TGT (GLMAX = 1: the file has room for more); empty: none
NOTE3:  LOAD    RD, GLMAX
        LDN     RD
        PLO     RC
        LOAD    RD, NROOM
        GLO     RC
        STR     RD
        SEP     R4
        DW      TGTRA
        LDN     RA
        SEP     R4
        DW      FINDNT
        LOAD    RD, LBUF        ; what it is now
        LBDF    NO2
        LDI     NOTMAX
        PLO     RC
NO1:    GLO     RC
        LBZ     NO2
        LDA     R8
        SMI     20H
        LBNF    NO2
        ADI     20H
        STR     RD
        INC     RD
        DEC     RC
        LBR     NO1
NO2:    LDI     0
        STR     RD
        LOAD    RD, GLMAX
        LDI     NOTMAX
        STR     RD
        LOAD    R8, QNOTE
        SEP     R4
        DW      GETLINE
        LBDF    KCANC
        LOAD    RF, LBUF        ; without the spaces around it
        SEP     R4
        DW      K_SKIPSP
        LOAD    R8, LBUF
        LDI     NOTMAX
        PLO     R7
        SEP     R4
        DW      COPYS
        PLO     R7              ; R7.0 = its length
        SEP     R4
        DW      TGTRA
        LDN     RA
        SEP     R4
        DW      NTLINE          ; R9 = the old line's length
        GLO     R7
        LBZ     NO5
        LOAD    RC, DBUF        ; R7.0 = the new line's: "@12 ", the text, CR LF
NO3:    LDA     RC
        LBZ     NO4
        INC     R7
        LBR     NO3
NO4:    INC     R7
        INC     R7
        GHI     R9              ; longer than the old one: room in the file, and for 512 bytes of such lines?
        LBNZ    NO5
        GLO     R7
        STR     R2
        GLO     R9
        SM
        LBDF    NO5
        LOAD    RD, NROOM
        LDN     RD
        LBZ     KFULL
        GLO     R9              ; EXLEN - the old + the new: 512 at most
        STR     R2
        LOAD    RD, EXLEN + 1
        LDN     RD
        SM
        PLO     RC
        DEC     RD
        LDN     RD
        SMBI    0
        PHI     RC
        GLO     R7
        STR     R2
        GLO     RC
        ADD
        PLO     RC
        GHI     RC
        ADCI    0
        PHI     RC
        SMI     HIGH(EXMAX)
        LBNF    NO5
        LBNZ    NO45
        GLO     RC
        LBZ     NO5
NO45:   LOAD    R8, MNROOM
        LBR     KMSG
NO5:    SEP     R4              ; the old one out
        DW      TGTRA
        LDN     RA
        SEP     R4
        DW      DELNT
        LOAD    R8, LBUF
        LDN     R8
        LBZ     KCHGF
        SEP     R4              ; the new one at the end
        DW      EXEND           ; RC = there
        LOAD    R8, DBUF
        SEP     R4
        DW      NTPUT
        LOAD    R8, LBUF
        SEP     R4
        DW      NTPUT
        LDI     0DH
        STR     RC
        INC     RC
        LDI     0AH
        STR     RC
        INC     RC
        GLO     RC
        PLO     RA
        GHI     RC
        PHI     RA
        SEP     R4
        DW      SETEX
        LBR     KCHGF
NTPUT:  LDN     R8
        LBZ     NTP9
        LDA     R8
        STR     RC
        INC     RC
        LBR     NTPUT
NTP9:   SEP     R5
; EXEND: RC = the end of the lines kept. SETEX: RA is their end now
EXEND:  LOAD    RD, EXLEN
        LDA     RD
        ADI     HIGH(EXTRA)
        PHI     RC
        LDN     RD
        PLO     RC
        SEP     R5
SETEX:  LOAD    RD, EXLEN
        GHI     RA
        SMI     HIGH(EXTRA)
        STR     RD
        INC     RD
        GLO     RA
        STR     RD
        SEP     R5
; NTLINE: the line of task D's note: RA its start, R8 past it, R9 its length (0: none)
NTLINE: SEP     R4
        DW      FINDNT
        LOAD    R9, 0
        LBDF    NTP9
NL1:    DEC     R8
        LDN     R8
        XRI     '@'
        LBNZ    NL1
        GHI     R8
        PHI     RA
        GLO     R8
        PLO     RA
NL2:    INC     R9
        LDA     R8
        XRI     0AH
        LBNZ    NL2
        SEP     R5
; DELNT: task D's note taken out (none: nothing)
DELNT:  SEP     R4
        DW      NTLINE
        GLO     R9
        LBNZ    DE1
        GHI     R9
        LBZ     NTP9
DE1:    SEP     R4
        DW      EXEND
DE2:    GLO     RC
        STR     R2
        GLO     R8
        XOR
        LBNZ    DE3
        GHI     RC
        STR     R2
        GHI     R8
        XOR
        LBZ     SETEX
DE3:    LDA     R8
        STR     RA
        INC     RA
        LBR     DE2
MNROOM: DB      'No room for that note: a project holds 512 bytes of notes. Make one shorter.',0
NROOM:  DB      0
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
