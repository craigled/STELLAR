// SPLASH.C - the LTOS intro screen, as /BIN/SPLASH.DEF says:
//       H:PROGRAMMING     a heading
//       L:Awk             a name in its list
//       (an empty line)   the end of the group: a longer pause
//   SPLASH       once        SPLASH -l    round and round
// Esc, Ctrl-X or Ctrl-C stops it. Any other line in the file is a remark.
// To make it: CC SPLASH, ASM SPLASH.  (Until 2026-12-24 it was in assembler.)
//
// Its pauses: the clock only gives whole seconds, so while the welcome is up
// SPLASH counts how often it can look at the clock in one second. After that
// 0.3 s is 3/10 of that many looks, whatever the speed of the 1802.
extern "STD.LIB";
extern void exit(u16 n);

const BMAX = 6000;              // room for the file's text
const WIDE = 50;                // the most of a line shown
const LEFT = 24;                // ... of a heading, in the list on the left
const NOCLOCK = 406;            // looks a second with no clock (at 1.79 MHz)
const STOPPED = 250;            // ... with a clock that does not go
const START = 0;                // where in a line load() is: its start,
const COLON = 1;                //  after the H or L,
const GAP = 2;                  //  the spaces after the ':',
const TEXT = 3;                 //  the text,
const REMARK = 4;               //  a line to leave out

u8 b[BMAX];                     // 'H' text 0, 'L' text 0, 'B' (an empty line); 0 ends it
u16 n;                          // how much is in it
u16 p;                          // where it is being read
u16 room;                       // load(): how much more of this line fits
u16 sec;                        // the looks in a second
u8 a[80];                       // the words typed

void clear() { print("\e[0m\e[2J\e[H"); }

u16 look() {                    // one look at the clock and the keys
    u16 k;
    k = key();
    if (k) if (k == 27 || k == 24 || k == 3) { clear(); exit(0); }
    return rtc(0);
}

// Looks until the clock's second is s, or most times: how many it took.
u16 looks(u16 most, u16 s) {
    u16 i;
    for (i = 0; i < most; i++) if (look() == s) return i;
    return i;
}

void wait(u16 i) { looks(i, 99); }          // i looks (no second is ever 99)

u16 after(u16 s) { if (s == 59) return 0; return s + 1; }

void welcome() {                // 2 seconds, and sec found in them
    u16 s, k;
    if (sec) { wait(sec * 2); return; }     // (-l: found the first time)
    sec = NOCLOCK;
    if (rtc(7)) {
        s = after(rtc(0));
        sec = STOPPED;
        k = looks(3000, s);                 // to the start of a second,
        s = after(s);
        if (k < 3000) sec = looks(5000, s); // a whole one,
        if (k < sec) wait(sec - k);         // and what is left of the 2 s
        return;
    }
    wait(sec * 2);
}

void put(u16 c) { if (room) { b[n] = c; n++; room--; } }

void load() {                   // the file into b, made simpler
    u16 c, st, kind, cr, u;
    st = START; cr = 0; u = 0; kind = 0;
    while (1) {
        c = fgetc();
        if (st == TEXT && c >= ' ' && c < 127) {    // (most of them: first)
            if (!u) { if (room) { b[n] = c; n++; room--; } continue; }
        }
        if (c == 10 && cr) { cr = 0; continue; }    // CR LF: one line end
        cr = 0;
        if (c == 13 || c == 10 || c == 65535) {     // the line's end
            if (st == TEXT || st == GAP) { b[n] = 0; n++; }
            if (st == START && c != 65535) { b[n] = 'B'; n++; }
            st = START; u = 0;
            if (c == 13) cr = 1;
            if (n > BMAX - 60) { print("\r/BIN/SPLASH.DEF is too big\r\n"); exit(1); }
            if (c == 65535) { b[n] = 0; return; }
            continue;
        }
        if (st == REMARK) continue;
        if (st == START) {
            if (c == ' ' || c == 9 || c > 127) continue;
            kind = c & 0xDF;                        // h and l will do
            st = REMARK;
            if (kind == 'H' || kind == 'L') st = COLON;
            continue;
        }
        if (st == COLON) {
            st = REMARK;
            if (c == ':') { st = GAP; b[n] = kind; n++; room = WIDE; }
            continue;
        }
        if (st == GAP) { if (c == ' ') continue; st = TEXT; }
        if (u == 1 && c == 0x80) { u = 2; continue; }
        if (u == 2) {                               // a Mac's smart signs: plain ones
            u = 0;
            if (c == 0xA6) { if (room > 2) { put('.'); put('.'); put('.'); } }
            else if (c == 0x98 || c == 0x99) put(39);
            else if (c == 0x9C || c == 0x9D) put('"');
            else put('-');
            continue;
        }
        u = 0;
        if (c == 0xE2) u = 1;
        else if (c == 9) put(' ');
        else if (c >= ' ') put(c);
    }
}

void at(u16 row, u16 col) { print("\e["); printu(row); putc(';'); printu(col); putc('H'); }

void text(u16 most) {           // the text at p, then p past its 0
    while (b[p]) {
        if (most) { putc(b[p]); most--; }
        p++;
    }
    p++;
}

void tohead() {                 // p on to the next heading (or the 0 at the end)
    while (b[p] && b[p] != 'H') {
        if (b[p] == 'L') while (b[p]) p++;
        p++;
    }
}

void rub(u16 row, u16 to) {     // lines row to to - 1 rubbed out, from column 28
    at(row, 28);
    while (row < to) { print("\e[K\e[B"); row++; }     // (\e[B: down one)
}

void bold() { print("\e[1m"); }
void plain() { print("\e[0m"); }

void round() {                  // the whole show, once
    u16 row, left, head, q;
    p = 0; tohead();
    left = 5;
    clear();
    at(3, 21); bold(); print("Welcome to the 1802 Stellar LTOS System!"); plain();
    welcome();
    while (1) {                             // a group
        p++;
        head = p;
        at(5, 28); bold(); text(WIDE); plain();
        row = 6;
        while (1) {
            while (b[p] == 'L') {           // its names, one at a time
                if (row == 24) { wait(sec * 2); rub(6, 24); row = 6; }
                wait(sec * 3 / 10);
                at(row, 30);
                p++;
                text(WIDE);
                row++;
            }
            while (b[p] == 'B') p++;
            if (!b[p]) { wait(sec * 3); return; }   // the last group stays 3 s
            wait(sec * 2);
            if (b[p] == 'H') break;
        }
        rub(5, row);
        if (left < 24) {                    // its heading into the list on the left
            q = p;
            p = head;
            at(left, 3); bold(); text(LEFT); plain();
            p = q;
            left++;
        }
    }
}

void main() {
    u16 i, again;
    again = 0;
    i = args(a);
    while (i && a[i - 1] == ' ') i--;
    if (i) {
        if (i != 2 || a[0] != '-' || (a[1] != 'l' && a[1] != 'L')) {
            print("Usage: SPLASH [-l]   (-l: round and round until Esc or Ctrl-X)\r\n");
            exit(1);
        }
        again = 1;
    }
    print("Starting up...");
    if (!fopen("/BIN/SPLASH.DEF")) { print("\rThere is no /BIN/SPLASH.DEF\r\n"); exit(1); }
    n = 0;
    load();
    p = 0; tohead();
    if (!b[p]) { print("\r/BIN/SPLASH.DEF has no headings (lines like H:GAMES)\r\n"); exit(1); }
    sec = 0;
    round();
    while (again) round();
    clear();
}
