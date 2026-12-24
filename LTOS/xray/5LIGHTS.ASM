; 5LIGHTS - Lights: OUT 4 and Q
; One light walks to the left; when it falls off the end into DF, Q turns over.
; XRAY 5 shows it running. Your own copy: ASM -o LIGHTS.BIN LIGHTS, then XRAY LIGHTS
        CPU     1802
R2      EQU     2
R7      EQU     7
        ORG     0
START:  LDI     30H             ; R2 points at the byte OUT will send
        PLO     R2
        SEX     R2
AGAIN:  LDI     1               ; one light, on the right
SHOW:   STR     R2
        OUT     4               ; send it ... R2 goes up by 1 ...
        DEC     R2              ; ... so bring it back
        LDN     R2
        SHL                     ; the light one place to the left
        BNF     SHOW            ; not off the end yet
        BQ      QOFF
        SEQ
        BR      AGAIN
QOFF:   REQ
        BR      AGAIN
        END
