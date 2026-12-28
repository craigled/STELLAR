// DATE.C - LTOS's DATE command written in C.
//   DATE                        shows the date, as Sunday 2026-12-27
//   DATE 2026-12-28             sets it
//   To make it: CD /SRC, CC DATE, ASM DATE.
//
// rtc() reads the clock. To set it there is /LIB/CLOCK.LIB: setrtc(part, number).

extern "CLOCK.LIB";
extern void setrtc(u16 part, u16 n);            // the parts are rtc()'s: 3 weekday, 4 day, 5 month, 6 year
extern void exit(u16 n);                        // (CLOCK.LIB has STD.LIB's routines too)

u8 ln[256];
u16 at;                                         // the place in ln that is read next

u16 number() {                                  // the number at ln[at], and past a - after it. 0: no number
    u16 n;
    n = 0;
    while (ln[at] >= '0' && ln[at] <= '9') {
        if (n < 6000) n = n * 10 + ln[at] - '0';
        at++;
    }
    if (ln[at] == '-') at++;
    return n;
}

void two(u16 n) { putc('0' + n / 10); putc('0' + n % 10); }     // 5 as 05

u16 days(u16 y, u16 m) {                        // how many days there are in month m
    if (m == 2) {
        if (y % 4 == 0) return 29;              // (right from 1901 to 2099)
        return 28;
    }
    if (m == 4 || m == 6 || m == 9 || m == 11) return 30;
    return 31;
}

void weekday(u16 d) {
    if (d == 0) print("Sunday");
    if (d == 1) print("Monday");
    if (d == 2) print("Tuesday");
    if (d == 3) print("Wednesday");
    if (d == 4) print("Thursday");
    if (d == 5) print("Friday");
    if (d == 6) print("Saturday");
}

void main() {
    u16 y, m, d;
    if (!rtc(7)) { print("There is no clock.\r\n"); exit(1); }
    args(ln);
    at = 0;
    while (ln[at] == ' ') at++;
    if (ln[at]) {                               // something was typed: the new date
        y = number();
        m = number();
        d = number();
        while (ln[at] == ' ') at++;
        if (y < 2000 || y > 2099 || m < 1 || m > 12 || d < 1 || d > days(y, m) || ln[at]) {
            print("Usage: DATE, or DATE yyyy-mm-dd to set it (2000 to 2099)\r\n");
            exit(1);
        }
        setrtc(4, 1);                           // (a day every month has, until the month is right)
        setrtc(6, y);
        setrtc(5, m);
        setrtc(4, d);
        setrtc(3, rtc(3));                      // rtc(3) works the weekday out from the date: the clock is told it
    }
    weekday(rtc(3));
    putc(' ');
    printu(rtc(6)); putc('-'); two(rtc(5)); putc('-'); two(rtc(4));
    print("\r\n");
}
