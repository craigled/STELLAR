// TIME.C - LTOS's TIME command written in C.
//   TIME                        shows the time, as 14:30:05
//   TIME 14:30   TIME 14:30:05  sets it
//   To make it: CD /SRC, CC TIME, ASM TIME.
//
// rtc() reads the clock. To set it there is /LIB/CLOCK.LIB: setrtc(part, number).

extern "CLOCK.LIB";
extern void setrtc(u16 part, u16 n);            // the parts are rtc()'s: 0 seconds, 1 minutes, 2 hours
extern void exit(u16 n);                        // (CLOCK.LIB has STD.LIB's routines too)

const NONE = 65535;
u8 ln[256];
u16 at;                                         // the place in ln that is read next

u16 number() {                                  // the number at ln[at], and past a : after it. NONE: no number
    u16 n;
    if (ln[at] < '0' || ln[at] > '9') return NONE;
    n = 0;
    while (ln[at] >= '0' && ln[at] <= '9') {
        if (n < 1000) n = n * 10 + ln[at] - '0';
        at++;
    }
    if (ln[at] == ':') at++;
    return n;
}

void two(u16 n) { putc('0' + n / 10); putc('0' + n % 10); }     // 5 as 05

void main() {
    u16 h, m, s;
    if (!rtc(7)) { print("There is no clock.\r\n"); exit(1); }
    args(ln);
    at = 0;
    while (ln[at] == ' ') at++;
    if (ln[at]) {                               // something was typed: the new time
        h = number();
        m = number();
        s = 0;
        if (ln[at] > ' ') s = number();         // no seconds: 0
        while (ln[at] == ' ') at++;
        if (h > 23 || m > 59 || s > 59 || ln[at]) {     // (NONE is more than any of them)
            print("Usage: TIME, or TIME hh:mm or hh:mm:ss to set it\r\n");
            exit(1);
        }
        setrtc(0, 0);                           // (so that nothing carries over while it is set)
        setrtc(2, h);
        setrtc(1, m);
        setrtc(0, s);
    }
    two(rtc(2)); putc(':'); two(rtc(1)); putc(':'); two(rtc(0));
    print("\r\n");
}
