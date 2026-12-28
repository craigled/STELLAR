// SLEEP.C - LTOS's SLEEP command written in C: SLEEP 5 waits 5 seconds. Esc or Ctrl-C stops it.
//   To make it: CD /SRC, CC SLEEP, ASM SLEEP.
//
// It watches the clock's seconds change, so it is right at any speed of the 1802. The first second is already
// under way when it starts: SLEEP 5 waits between 4 and 5 seconds. LTOS's own SLEEP uses a faster tick of the
// clock, 64 a second: it is exact, and can wait 0.25 of a second.

extern "STD.LIB";                               // for exit()
extern void exit(u16 n);

u8 ln[256];

void main() {
    u16 n, i, now, last, k;
    args(ln);
    i = 0;
    n = 0;
    while (ln[i] == ' ') i++;
    if (ln[i] < '0' || ln[i] > '9') { print("Usage: SLEEP seconds\r\n"); exit(1); }
    while (ln[i] >= '0' && ln[i] <= '9') { n = n * 10 + ln[i] - '0'; i++; }
    if (!rtc(7)) { print("SLEEP needs the clock.\r\n"); exit(1); }
    last = rtc(0);                              // the seconds now, 0 to 59
    while (n) {
        now = rtc(0);
        if (now != last) { last = now; n--; }   // they changed: one second less to wait
        k = key();                              // a key, or 0: key() does not wait
        if (k == 27 || k == 3) exit(1);
    }
}
