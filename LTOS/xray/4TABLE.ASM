; 4TABLE - A table: the largest of 6 numbers
; R5 walks along the table; SM compares: DF = 1 means D was as big or bigger.
; XRAY 4 shows it running. Your own copy: ASM -o TABLE.BIN TABLE, then XRAY TABLE
        CPU     1802
R2      EQU     2
R5      EQU     5
R7      EQU     7
R8      EQU     8
        ORG     0
START:  LDI     LOW(TABLE)
        PLO     R5
        LDI     LOW(BEST)
        PLO     R2
        SEX     R2              ; SM will take away the best so far
        LDI     6
        PLO     R7              ; 6 numbers
NEXT:   LDN     R5              ; this number - the best
        SM
        BNF     SMALL           ; it had to borrow: this one is smaller
        LDN     R5
        STR     R2              ; the new best
SMALL:  INC     R5
        DEC     R7
        GLO     R7
        BNZ     NEXT
STOP:   BR      STOP
        ORG     30H
TABLE:  DB      12H, 47H, 23H, 9AH, 05H, 61H
BEST:   DB      0
        END
