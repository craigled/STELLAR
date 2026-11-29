// MEMVERSE.C - a verse from /BIBLE/MEMVERSE.TXT, picked at random and wrapped at the words: LTOS's
// MEMVERSE.PRG (LTOS/memverse.asm) written in Tiny Stellar C, for the native compiler (CC on LTOS, tsn.py on a
// Mac: u8 arrays, fopen / fgets, rtc). A line is a verse: blank lines do not count, the spaces before it go, and
// UTF-8 dashes and quotes become plain ones. The clock's date and time, stirred with a 16-bit xorshift, pick the
// line; two passes over the file (count, then the one picked), a line at a time (fgets), so any length of file.

const WIDTH = 76;                               // columns of text
u8 line[300];                                   // a line of the file (the rest of a longer one is left out)
u8 lbuf[300];                                   // the verse, plain text, 0-ended
u16 target, idx, x;

u16 verse(u16 i) {                              // line[i..] -> lbuf: UTF-8 quotes and dashes made plain
    u16 c, mb, lead, lp;
    mb = 0; lp = 0;
    while (1) {
        c = line[i]; i++;
        if (c == 0) { lbuf[lp] = 0; return lp; }
        if (c & 128) {                          // UTF-8: one plain character when its last byte comes
            if (c >= 0xC0) {
                lead = c; mb = 1;
                if (c >= 0xE0) mb = 2;
                if (c >= 0xF0) mb = 3;
                continue;
            }
            if (mb == 0) c = '?';
            else {
                mb--;
                if (mb != 0) continue;
                if (lead != 0xE2) c = '?';
                else if ((c & 0xFE) == 0x98) c = 39;        // U+2018, U+2019: '
                else if ((c & 0xFE) == 0x9C) c = '"';       // U+201C, U+201D: "
                else c = '-';                               // the others: dashes
            }
        }
        lbuf[lp] = c; lp++;
    }
}

u16 scan() {                                    // idx = the verses; verse number target in lbuf: 1
    u16 i;
    if (!fopen("/BIBLE/MEMVERSE.TXT")) return 2;
    idx = 0;
    while (fgets(line) != 65535) {
        i = 0;
        while (line[i] != 0 && line[i] < 0x21) i++;     // a space or less before the verse: left out
        if (line[i] == 0) continue;                     // a blank line: not a verse
        if (idx == target) { verse(i); return 1; }
        idx++;
    }
    return 0;
}

void stir() { x ^= x << 7; x ^= x >> 9; x ^= x << 8; }

void mix(u16 v) { x ^= v & 255; stir(); }

void show() {                                   // lines of at most WIDTH, broken at the spaces
    u16 f, a, sp, n;
    f = 0;
    while (1) {
        a = f; sp = 0; n = WIDTH;
        while (n) {
            if (lbuf[a] == 0) break;
            if (lbuf[a] == ' ') sp = a;
            a++; n--;
        }
        if (n == 0 && lbuf[a] != 0) {           // a full line: back to the last space, if there was one
            if (lbuf[a] != ' ' && sp != 0) a = sp;
            while (f != a) { putc(lbuf[f]); f++; }
            print("\r\n");
            while (lbuf[f] == ' ') f++;
            continue;
        }
        while (f != a) { putc(lbuf[f]); f++; }
        print("\r\n");
        return;
    }
}

void main() {
    target = 65535;                             // first: count them (no verse is number 65535)
    if (scan() == 2) { print("No /BIBLE/MEMVERSE.TXT on the card.\r\n"); return; }
    if (idx == 0) { print("There are no verses in /BIBLE/MEMVERSE.TXT.\r\n"); return; }
    x = 0x1802;
    if (rtc(7)) {                               // no clock: the numbers stay 0
        mix(rtc(0)); mix(rtc(1)); mix(rtc(2)); mix(rtc(4)); mix(rtc(5)); mix(rtc(6) - 2000);
    } else { mix(0); mix(0); mix(0); mix(0); mix(0); mix(0); }
    stir(); stir();
    target = x % idx;
    scan();
    print("\r\n");
    show();
    print("\r\n");
}
