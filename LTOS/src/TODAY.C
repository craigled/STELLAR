// TODAY.C - the day on one page, from the files that are on the card already.
//   TODAY                today
//   TODAY 2027-03-17     another day (03-17: the next one to come; +3: three days from now)
// It reads /AGENDA.TXT (AGENDA's events), /TODO.TXT (TODO's tasks, and LTPLAN's: "XMAS/3: ..."), /CONTACTS.TXT (BDAY:
// birthdays) and /BIBLE/MEMVERSE.TXT (a verse for the day). A file that is not there is left out. Nothing is changed.
extern "DATES.LIB";
extern u16 dayno(u16 y, u16 m, u16 d);          // a day as a number: days from 1 January 2000
extern void split(u16 day);                     // its date, for part(): 0 the year, 1 the month, 2 the day, 3 the weekday
extern u16 part(u16 n);
extern u16 getday(u16 text, u16 today);         // the day a text says; after(): what comes after it
extern u16 after();
extern u16 dayname(u16 n);                      // 0 Sunday ... 6 Saturday, 7 January ... 18 December
extern u16 named(u16 text, u16 a, u16 n);
extern u16 event(u16 line, u16 today);          // an event of AGENDA's? ev(): 0 its kind, 1 when, 2 its time + 1, 3 its text
extern u16 ev(u16 n);
extern u16 falls(u16 day, u16 kind, u16 when);
extern u16 show(u16 text, u16 most);            // prints a text, so many letters of it at most
extern u16 begins(u16 line, u16 text);         // the line starts with that? the address after it; else 0
extern void nextof(u16 a, u16 b);               // fgets() goes on at a line that starts with one of these
extern u16 peek(u16 a);
extern void poke(u16 a, u16 v);
extern void copy(u16 to, u16 from);
extern void exit(u16 n);
extern void seed(u16 n);
extern u16 random(u16 n);

const NO = 65535;               // no such day; the end of a file
const MAXEV = 16;               // events shown, today's and tomorrow's
const WIDE = 62;                // an event's text, at most

u8 ln[300];                     // the line being read
u16 at;                         // the place in it
u16 day, now;                   // the day shown, and today
u8 keep[1040];                  // the events' texts, 65 bytes each; the verse, later
u16 key[16];                    // what they are sorted by
u16 sect;                       // the section being shown: 1 EVENTS, 2 TOMORROW ... (0: none yet)

void skip() { while (ln[at] == ' ') at++; }

u16 num() {                     // the number at ln[at]; none: 0
    u16 n;
    n = 0;
    while (ln[at] >= '0' && ln[at] <= '9') { n = n * 10 + ln[at] - '0'; at++; }
    return n;
}

// ---- the page
void row(u16 s) {               // a line of section s: its name at the first
    u16 t;
    if (s == sect) { print("          "); return; }
    t = "EVENTS    TOMORROW  DUE       PLANS     BIRTHDAY  VERSE     ";
    show(t + s * 10 - 10, 10);
    sect = s;
}

void nl() { print("\r\n"); }

void more(u16 n, u16 cmd) {     // "and 3 more: TODO"
    if (!n) return;
    print("          and "); printu(n); print(" more: "); show(cmd, 9); nl();
}

void two(u16 n) { putc('0' + n / 10); putc('0' + n % 10); }

u16 nev, left;                  // the events kept, and those there was no room for

void store(u16 k) {             // the event for the list, k first (0 today, 2000 tomorrow), then by its time
    u16 i, n;
    k = k + ev(2);
    n = nev;
    if (n == MAXEV) {           // no room: the last of them goes
        left++;
        n = 0;
        for (i = 1; i < MAXEV; i++) if (key[i] >= key[n]) n = i;
        if (k >= key[n]) return;
    } else nev++;
    copy(keep + n * 65, ev(3));
    key[n] = k;
}

void events() {
    u16 n, i, k, b;
    if (!fopen("/AGENDA.TXT")) return;
    nev = 0;
    left = 0;
    while (fgets(ln) != NO) {
        if (!event(ln, NO)) continue;
        poke(ev(3) + WIDE, 0);
        if (falls(day, ev(0), ev(1))) store(0);
        if (falls(day + 1, ev(0), ev(1))) store(2000);
    }
    n = nev;
    for (k = 0; k < n; k++) {                   // the soonest of those left, n times
        b = 0;
        for (i = 1; i < n; i++) if (key[i] < key[b]) b = i;
        i = key[b];
        key[b] = NO;
        if (i >= 2000) { row(2); i = i - 2000; } else row(1);
        if (i) { i--; two(i / 60); putc(':'); two(i % 60); print("  "); }
        show(keep + b * 65, WIDE);
        nl();
    }
    more(left, "AGENDA");
}

u16 planned() {                 // "XMAS/3: " at ln[at]: one of LTPLAN's
    u16 i;
    i = at;
    while (ln[i] > ' ' && ln[i] != '/') i++;
    if (ln[i] != '/') return 0;
    i++;
    while (ln[i] >= '0' && ln[i] <= '9') i++;
    return ln[i] == ':';
}

void tasks(u16 plans, u16 most) {
    u16 n, d, urg;
    if (!fopen("/TODO.TXT")) return;
    n = 0;
    while (fgets(ln) != NO) {
        at = 0;
        if (ln[0] == '[') {
            if (ln[1] != ' ') continue;         // done
            at = 3;
        }
        skip();
        d = getday(ln + at, NO);
        if (d == NO || d > day || (d < day && day != now)) continue;    // (late ones: only on today's page)
        at = after() - ln;
        skip();
        urg = 0;
        if (ln[at] == '!') { urg = 1; at++; skip(); }
        if (planned() != plans) continue;
        n++;
        if (n > most) continue;
        row(3 + plans);
        if (urg) print("! ");
        show(ln + at, 50);
        if (d < day) {
            d = day - d;
            print(" ("); printu(d); print(" day");
            if (d > 1) putc('s');
            print(" late)");
        }
        nl();
    }
    if (n > most) { if (plans) more(n - most, "LTPLAN"); else more(n - most, "TODO"); }
}

// A birthday as people write it: 10 December 1815, December 10, 2015-12-10, 12-10 (month-day), 10/12/2015 (day/month)
u16 bday() {                    // -> month * 32 + day; not one: 0
    u16 m, d, n, c;
    m = 0;
    d = 0;
    while (ln[at]) {
        c = ln[at];
        if (c >= '0' && c <= '9') {
            n = num();
            c = ln[at];
            if (n > 31) { if (c == '-') at++; continue; }       // a year
            if (c == '-' && !m) { m = n; at++; continue; }
            if (c == '/' && !d) { at++; d = n; m = num(); if (ln[at] == '/') { at++; n = num(); } continue; }
            if (!d) d = n;
        } else if ((c | 32) >= 'a' && (c | 32) <= 'z') {
            n = named(ln + at, 7, 12);
            if (n != NO && !m) m = n - 6;
            while ((ln[at] | 32) >= 'a' && (ln[at] | 32) <= 'z') at++;
        } else at++;
    }
    if (!m || m > 12 || !d || d > 31) return 0;
    return m * 32 + d;
}

void birthdays() {
    u16 n, d, y, m, mon;
    if (!fopen("/CONTACTS.TXT")) return;
    keep[0] = 0;
    split(day);
    y = part(0) - 2000;
    mon = part(1);              // (dayno() changes part()'s)
    while (1) {
        nextof('n', 'b');
        if (fgets(ln) == NO) break;
        n = begins(ln, "NAME:");
        if (n) { poke(n + 40, 0); copy(keep, n); continue; }
        if (!keep[0]) continue;
        n = begins(ln, "BDAY:");
        if (!n) continue;
        at = n - ln;
        d = bday();
        m = d >> 5;
        if (!d || (m != mon && m != mon % 12 + 1)) continue;    // (not this month or the next: no need to work it out)
        n = dayno(y, d >> 5, d & 31);
        if (n < day) n = dayno(y + 1, d >> 5, d & 31);
        n = n - day;
        if (n > 7) continue;
        row(5);
        show(keep, 40);
        if (!n) print(", today");
        else if (n == 1) print(", tomorrow");
        else { print(", "); show(dayname((day + n + 6) % 7), 9); if (n == 7) print(" week"); }
        nl();
    }
}

void verse() {                  // the same one all day: each line of the file is as likely as the others
    u16 n, c, col, i;
    if (!fopen("/BIBLE/MEMVERSE.TXT")) return;
    seed(day);
    n = 0;
    while (fgets(ln) != NO) {
        at = 0;
        skip();
        if (!ln[at]) continue;
        n++;
        if (!random(n)) copy(keep, ln + at);
    }
    if (!n) return;
    row(6);
    col = 0;
    at = 0;
    while (keep[at]) {
        i = at;
        while (keep[i] > ' ') i++;
        if (col && col + i - at > 66) { nl(); row(6); col = 0; }
        else if (col) { putc(' '); col++; }
        while (at < i) {
            c = keep[at];
            if (c == 0xE2 && keep[at + 1] == 0x80) {            // a printer's quote or dash: the plain one
                c = keep[at + 2];
                at = at + 2;
                if (c < 0x98) c = '-'; else if (c < 0x9C) c = '\''; else c = '"';
            }
            putc(c);
            col++;
            at++;
        }
        while (keep[at] == ' ') at++;
    }
    nl();
}

void main() {
    now = NO;
    if (rtc(7)) now = dayno(rtc(6) - 2000, rtc(5), rtc(4));
    day = now;
    at = 0;
    if (args(ln)) {
        day = getday(ln, now);
        if (day != NO) { at = after() - ln; skip(); if (ln[at]) day = NO; }
    }
    if (day == NO) {
        poke(0x33E, 0);                         // to the screen, with > NAME too: NAME stays as it was
        if (now == NO) print("There is no clock, so say the day: TODAY 2027-03-17\r\n");
        else print("Usage:  TODAY [day]      (the day: 2027-03-17, 03-17, Tue or +3)\r\n");
        exit(1);
    }
    split(day);
    show(dayname(part(3)), 9); putc(' '); printu(part(2)); putc(' ');
    show(dayname(part(1) + 6), 9); putc(' '); printu(part(0)); print("\r\n\n");
    sect = 0;
    events();
    tasks(0, 6);
    tasks(1, 4);
    birthdays();
    if (!sect) print("Nothing for this day.\r\n");
    verse();
}
