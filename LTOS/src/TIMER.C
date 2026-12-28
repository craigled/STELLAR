// TIMER.C - a countdown timer. It asks for the hours, minutes and seconds, and how to show the time left: as a
// line of text, as a big clock, or not at all. At 0 it beeps like an alarm clock until a key is pressed. Esc stops it.
// The seconds come from the clock chip. On LTOS: CC TIMER, ASM TIMER, then TIMER.

const ESC = 27;
u16 h, m, s;                                    // the time left
u16 mode;                                       // 'T' text, 'B' big clock, 'N' nothing
u16 shown[6];                                   // the big clock's digits now on the screen (10: none yet)
u16 dig[6];                                     // ... and the ones it should show
u16 font[10];                                   // the big digits, 3 x 5: five rows of 3 bits, the top row highest

void two(u16 v) { putc('0' + v / 10); putc('0' + v % 10); }

u16 waitkey() {                                 // the next key, not echoed (getc's would be: an Esc too)
    u16 c;
    while (1) { c = key(); if (c) return c; }
}

u16 readnum() {                                 // up to 2 digits and Enter (none: 0); Esc: 65535
    u16 c, v, n;
    v = 0; n = 0;
    while (1) {
        c = waitkey();
        if (c == ESC) return 65535;
        if (c == 13) { if (n == 0) putc('0'); print("\r\n"); return v; }
        if ((c == 8 || c == 127) && n > 0) { print("\b \b"); v = v / 10; n--; }
        if (c >= '0' && c <= '9' && n < 2) { putc(c); v = v * 10 + c - '0'; n++; }
    }
}

void num(u16 v) {                               // v (0-99) in decimal, by subtraction (no printu: it divides)
    u16 t;
    t = 0;
    while (v >= 10) { v -= 10; t++; }
    if (t) putc('0' + t);
    putc('0' + v);
}

void at(u16 row, u16 col) { print("\e["); num(row); putc(';'); num(col); putc('H'); }

void row(u16 v) {                               // a row of the font: 3 squares, 6 columns - one stretch of
    if (v == 0) print("      ");                //  reverse video for each run of blocks, spaces for the rest
    else if (v == 7) print("\e[7m      \e[0m");
    else if (v == 4) print("\e[7m  \e[0m    ");
    else if (v == 2) print("  \e[7m  \e[0m  ");
    else if (v == 1) print("    \e[7m  \e[0m");
    else if (v == 6) print("\e[7m    \e[0m  ");
    else if (v == 3) print("  \e[7m    \e[0m");
    else print("\e[7m  \e[0m  \e[7m  \e[0m");    // 5
}

void bigdigit(u16 i, u16 col) {                 // place i shows dig[i] at column col (6 columns by 10 rows): only
    u16 r, g, o, all;                           //  the font rows that differ from what is on the screen are sent
    g = font[dig[i]];
    all = 1; o = 0;
    if (shown[i] != 10) { all = 0; o = font[shown[i]]; }
    for (r = 0; r < 5; r++) {                   // the bottom row first (its 3 bits are the lowest)
        if (all || (g & 7) != (o & 7)) {
            at(15 - r * 2, col);                // each font row is 2 screen rows: the second one is
            row(g & 7); print("\e[B\e[6D"); row(g & 7);     //  one down, six back
        }
        g = g >> 3; o = o >> 3;
    }
    shown[i] = dig[i];
}

void big() {                                    // HH:MM:SS, only the digits that changed drawn again
    u16 i;
    dig[0] = h / 10; dig[1] = h % 10; dig[2] = m / 10; dig[3] = m % 10; dig[4] = s / 10; dig[5] = s % 10;
    for (i = 0; i < 6; i++)
        if (dig[i] != shown[i]) bigdigit(i, 14 + i * 8 + (i / 2) * 4);
    at(24, 1);
}

void show() {
    if (mode == 'T') { print("\r  "); two(h); putc(':'); two(m); putc(':'); two(s); print(" left "); }
    if (mode == 'B') big();
}

void colons() {                                 // the big clock's two colons, drawn once
    u16 i, k;
    for (i = 0; i < 2; i++)
        for (k = 0; k < 2; k++) {
            at(9 + k, 30 + i * 20); print("\e[7m  \e[0m");
            at(15 + k, 30 + i * 20); print("\e[7m  \e[0m");
        }
}

u16 tone(u16 half, u16 n) {                     // n cycles of a note on Q (half 0: ~1040 Hz, 1: ~680 Hz at 3 MHz);
    u16 i, j;                                   //  1 if a key was pressed (it stops the chime)
    for (i = 0; i < n; i++) {
        q(1); for (j = 0; j < half; j++) ;
        q(0); for (j = 0; j < half; j++) ;
        if (key()) return 1;
    }
    return 0;
}

u16 rest(u16 n) {                               // silence, about n x 8.7 ms at 3 MHz; 1: a key
    u16 i, j;
    for (i = 0; i < n; i++) {
        for (j = 0; j < 40; j++) ;
        if (key()) return 1;
    }
    return 0;
}

void chime() {                                  // an alarm clock's beeps: four short ones, a pause, again and
    u16 i, k;                                   //  again until a key
    k = 0;
    while (k == 0) {
        for (i = 0; i < 4 && k == 0; i++) {
            k = tone(0, 104);                   // a beep: 0.1 s at ~1040 Hz
            if (k == 0) k = rest(11);           // 0.1 s of quiet
        }
        if (k == 0) k = rest(69);               // 0.6 s more
    }
    q(0);
}

void main() {
    u16 last, now, i;
    font[0] = 0x7B6F; font[1] = 0x2C97; font[2] = 0x73E7; font[3] = 0x73CF; font[4] = 0x5BC9;
    font[5] = 0x79CF; font[6] = 0x79EF; font[7] = 0x7249; font[8] = 0x7BEF; font[9] = 0x7BCF;
    q(0);
    print("\r\nTIMER - a countdown. Esc stops it.\r\n");
    if (!rtc(7)) { print("It needs the clock chip, and this Elf2K has none.\r\n"); return; }
    print("Hours:   "); h = readnum(); if (h == 65535) return;
    print("Minutes: "); m = readnum(); if (m == 65535) return;
    print("Seconds: "); s = readnum(); if (s == 65535) return;
    while (s > 59) { s -= 60; m++; }
    while (m > 59) { m -= 60; h++; }
    if (h > 99) { h = 99; m = 59; s = 59; }
    if (h == 0 && m == 0 && s == 0) { print("Nothing to time.\r\n"); return; }
    print("Show the time left: T as text, B as a big clock, N not at all (T): ");
    while (1) {
        mode = waitkey();
        if (mode == ESC) { print("\r\n"); return; }
        if (mode >= 'a') mode -= 32;
        if (mode == 13) mode = 'T';
        if (mode == 'T' || mode == 'B' || mode == 'N') break;
    }
    putc(mode); print("\r\n");
    if (mode == 'B') {
        for (i = 0; i < 6; i++) shown[i] = 10;
        print("\e[2J"); at(3, 30); print("TIMER - Esc stops it"); colons();
    }
    last = rtc(0);
    while (rtc(0) == last) if (key() == ESC) { print("\r\n"); return; }     // from the start of a second
    last = rtc(0);
    show();
    while (1) {                                 // each time the clock's second changes: one less
        if (key() == ESC) {
            if (mode == 'B') at(20, 30);
            if (mode != 'N') print("\r\nStopped.\r\n");
            return;
        }
        now = rtc(0);
        if (now != last) {
            last = now;
            if (s > 0) s--;
            else if (m > 0) { m--; s = 59; }
            else { h--; m = 59; s = 59; }
            show();
            if (h == 0 && m == 0 && s == 0) break;
        }
    }
    if (mode == 'T') print("\r\nTime is up - press a key.\r\n");
    if (mode == 'B') { at(20, 26); print("Time is up - press a key."); }
    chime();
    if (mode == 'B') at(22, 1);
    print("\r\n");
}
