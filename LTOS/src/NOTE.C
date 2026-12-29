// NOTE.C - notes kept in /DOCS/NOTES.TXT, each with its date.
//   NOTE buy milk               adds a note
//   NOTE                        shows them all, numbered
//   NOTE -l 2026-12-20          those of one day (12-20: this year; T: today)
//   NOTE -l 12-01 12-20         those from one day to another, both counted
extern "FILE.LIB";
extern u16 fappend(u16 name);
extern u16 fputc(u16 c);
extern u16 fputs(u16 text);
extern u16 fputu(u16 n);
extern u16 fclose();
extern void exit(u16 n);
extern u16 peek(u16 a);
extern void poke(u16 a, u16 v);                 // (STD.LIB: FILE.LIB brings it)

u8 ln[256];
u16 at;                                         // where num() and date() read in ln

void two(u16 n) {                               // 5 -> 05, into the file
    if (n < 10) fputc('0');
    fputu(n);
}

// "Starting up..." while it writes: straight to the screen, never into a > file, and rubbed out after
void busy(u16 on) {
    u16 r;
    r = peek(0x33E);
    poke(0x33E, 0);
    if (on) print("Starting up..."); else print("\r              \r");
    poke(0x33E, r);
}

void add() {
    u16 a;
    busy(1);
    if (!fappend("/DOCS/NOTES.TXT")) { busy(0); print("/DOCS/NOTES.TXT can't be opened.\r\n"); exit(1); }
    if (rtc(7)) {                               // is there a clock?
        fputu(rtc(6)); fputc('-'); two(rtc(5)); fputc('-'); two(rtc(4));
        fputs("  ");
    }
    fputs(ln);
    fputs("\r\n");
    a = fclose();
    busy(0);
    if (a) print("Saved.\r\n"); else exit(1);            // 0: LTOS has said why
}

u16 num() {                                     // the number at ln[at]; none: 0
    u16 n;
    n = 0;
    while (ln[at] >= '0' && ln[at] <= '9') { n = n * 10 + ln[at] - '0'; at++; }
    return n;
}

// The date at ln[at] as one number, the later the bigger: years from 2000 x 512 + month x 32 + day. Not one: 0.
u16 date() {
    u16 y, m, d;
    if (ln[at] == 'T' || ln[at] == 't') {       // T, or TODAY
        while (ln[at] > ' ') at++;
        if (!rtc(7)) return 0;
        return (rtc(6) - 2000) * 512 + rtc(5) * 32 + rtc(4);
    }
    y = num();
    if (ln[at] != '-') return 0;
    at++;
    m = num();
    if (ln[at] == '-') { at++; d = num(); }
    else { d = m; m = y; y = 0; if (rtc(7)) y = rtc(6); }       // 12-20: this year
    if (ln[at] > ' ' || y < 2000 || y > 2127 || !m || m > 12 || !d || d > 31) return 0;
    return (y - 2000) * 512 + m * 32 + d;
}

void skip() { while (ln[at] == ' ') at++; }

void show(u16 from, u16 to) {                   // to 0: every note
    u16 n, d, k;
    if (!fopen("/DOCS/NOTES.TXT")) { print("No notes yet. To add one: NOTE buy milk\r\n"); return; }
    k = 0;
    for (n = 1; fgets(ln) != 65535; n++) {
        at = 0;
        d = 0;
        if (to && ln[0] >= '0' && ln[0] <= '9' && ln[4] == '-') d = date();  // (one with no date: 0)
        if (!to || (d && d >= from && d <= to)) {
            printu(n); print(". "); print(ln); print("\r\n");
            k++;
        }
    }
    if (to && !k) { print("No notes then.\r\n"); exit(1); }
}

void main() {
    u16 a, b;
    if (!args(ln)) { show(0, 0); return; }
    if (ln[0] != '-' || (ln[1] != 'l' && ln[1] != 'L') || ln[2] > ' ') { add(); return; }
    at = 2;
    skip();
    a = date();
    skip();
    b = a;
    if (ln[at]) b = date();
    skip();
    if (!a || !b || ln[at]) {
        poke(0x33E, 0);                         // to the screen, with > NAME too: NAME stays as it was
        print("NOTE -l date [date]: 2026-12-20, 12-20 or T (today)\r\n");
        exit(1);
    }
    if (b < a) show(b, a); else show(a, b);
}
