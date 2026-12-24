; 7CALL - A subroutine: SEP changes who is in charge
; R0 runs the main program, R4 the subroutine. Watch the P move between them.
; XRAY 7 shows it running. Your own copy: ASM -o CALL.BIN CALL, then XRAY CALL
        CPU     1802
R0      EQU     0
R4      EQU     4
R7      EQU     7
        ORG     0
START:  LDI     LOW(DOUBLE)     ; R4 points at the subroutine
        PLO     R4
        LDI     5
        SEP     R4              ; call it: P = 4. R0 stays here, waiting
        PLO     R7              ; 0A
        SEP     R4              ; call it again
        PLO     R7              ; 14
STOP:   BR      STOP
        ORG     1FH
BACK:   SEP     R0              ; return: P = 0. R4 is left at DOUBLE again
DOUBLE: SHL                     ; D x 2
        BR      BACK
        END
