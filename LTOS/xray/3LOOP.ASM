; 3LOOP - A loop: counting down with BNZ
; R7 counts 5 times round. BNZ looks at D, so GLO must bring the count there.
; XRAY 3 shows it running. Your own copy: ASM -o LOOP.BIN LOOP, then XRAY LOOP
        CPU     1802
R7      EQU     7
R8      EQU     8
        ORG     0
START:  LDI     5               ; R7 = the count
        PLO     R7
LOOP:   INC     R8              ; the work: R8 goes up by 1 each time round
        DEC     R7
        GLO     R7              ; the count into D, for BNZ to look at
        BNZ     LOOP
STOP:   BR      STOP
        END
