; 1LOAD - Loading: every byte goes through D
; Watch D: LDI fills it, PLO and PHI empty it into R5, STR into memory.
; XRAY 1 shows it running. Your own copy: ASM -o LOAD.BIN LOAD, then XRAY LOAD
        CPU     1802
R5      EQU     5
        ORG     0
START:  LDI     00H             ; R5 = 0030: the high half, then the low half
        PHI     R5
        LDI     30H
        PLO     R5
        LDI     41H             ; a byte into D, then into memory where R5 points
        STR     R5
        INC     R5
        LDI     42H
        STR     R5
        DEC     R5              ; back to the first, and read it again
        LDN     R5
STOP:   BR      STOP
        END
