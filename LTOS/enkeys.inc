; Copyright (C) 2026 Craig Ledbetter
; SPDX-License-Identifier: GPL-3.0-or-later
; enkeys.inc - NANO's keys: (the key, its handler) - KTAB in NANO.PRG; LTWRITER's KTABW (ltwc.inc) has them after its own.
        DB      01H
        DW      HHOME
        DB      02H             ; ^B: begin marking
        DW      HMARK
        DB      03H             ; ^C: copy
        DW      HCOPY
        DB      04H
        DW      HDEL
        DB      05H
        DW      HEND
        DB      06H             ; ^F
        DW      HFIND
        DB      07H             ; ^G: go to a line
        DW      HGOTO
        DB      08H
        DW      HBS
        DB      09H
        DW      HTAB
        DB      0AH
        DW      HENTER
        DB      0BH             ; ^K: every key
        DW      HHELP
        DB      0CH
        DW      HREFR
        DB      0DH
        DW      HENTER
        DB      0EH
        DW      HDOWN
        DB      0FH             ; ^O: another file
        DW      HOPEN
        DB      10H
        DW      HUP
        DB      11H             ; ^Q: leave
        DW      HEXIT
        DB      13H             ; ^S: save
        DW      HSAVE
        DB      14H             ; ^T: the top, again: the end
        DW      HTOP
        DB      15H             ; (^U, as before)
        DW      HPASTE
        DB      16H             ; ^V: paste
        DW      HPASTE
        DB      17H             ; (^W, as before)
        DW      HFIND
        DB      18H             ; ^X: cut
        DW      HCUTX
        DB      19H
        DW      HPGUP
        DB      1BH
        DW      HESC
        DB      1EH             ; (^^, as before)
        DW      HMARK
        DB      1FH             ; (^_, as before)
        DW      HGOTO
        DB      7FH
        DW      HBS
        DB      K_UP
        DW      HUP
        DB      K_DN
        DW      HDOWN
        DB      K_RT
        DW      HRIGHT
        DB      K_LT
        DW      HLEFT
        DB      K_HOME
        DW      HHOME
        DB      K_END
        DW      HEND
        DB      K_DEL
        DW      HDEL
        DB      K_PGUP
        DW      HPGUP
        DB      K_PGDN
        DW      HPGDN
        DB      K_TOP
        DW      HTOP
        DB      K_BOT
        DW      HBOT
        DB      K_SUP
        DW      HSUP
        DB      K_SDN
        DW      HSDN
        DB      K_SRT
        DW      HSRT
        DB      K_SLT
        DW      HSLT
        DB      K_MARK
        DW      HMARK
        DB      K_COPY
        DW      HCOPY
        DB      K_POS
        DW      HPOS
