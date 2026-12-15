// RPNMAIN.C - part 3 of RPN: a reverse Polish calculator. Type numbers and operators on a line,
// with spaces between them:  3 4 + 2 *  gives 14.  + - * / % (signed, -32768 to 32767),
// d (drop the top), s (swap the top two), c (clear), q (quit).

void error(u16 what) {
    if (what == 1) print("Not enough numbers\r\n");
    if (what == 2) print("The stack is full\r\n");
    if (what == 3) print("Divide by 0\r\n");
    if (what == 4) print("What is that?\r\n");
}

u16 apply(u16 op) {                             // an operator on the top two -> 0, or an error's number
    int a, b;
    if (sp < 2) return 1;
    b = pop(); a = pop();
    if (op == '+') a = a + b;
    else if (op == '-') a = a - b;
    else if (op == '*') a = a * b;
    else if (op == '/' || op == '%') {
        if (b == 0) { push(a); push(b); return 3; }
        if (op == '/') a = a / b; else a = a % b;
    }
    push(a);
    return 0;
}

u16 doline() {                                  // each word of ln in turn -> 1 to go on, 0 to quit
    u16 i = 0;
    u16 c, err, neg;
    int v;
    while (ln[i] != 0) {
        c = ln[i];
        if (c == ' ') { i++; continue; }
        neg = 0;
        if (c == '-' && ln[i + 1] >= '0' && ln[i + 1] <= '9') { neg = 1; i++; c = ln[i]; }
        err = 0;
        if (c >= '0' && c <= '9') {             // a number
            v = 0;
            while (ln[i] >= '0' && ln[i] <= '9') { v = v * 10 + ln[i] - '0'; i++; }
            if (neg) v = 0 - v;
            if (!push(v)) err = 2;
        } else {
            i++;
            if (c == 'q') return 0;
            else if (c == 'c') sp = 0;
            else if (c == 'd') { if (sp == 0) err = 1; else pop(); }
            else if (c == 's') {
                if (sp < 2) err = 1;
                else { v = stk[sp - 1]; stk[sp - 1] = stk[sp - 2]; stk[sp - 2] = v; }
            }
            else if (c == '+' || c == '-' || c == '*' || c == '/' || c == '%') err = apply(c);
            else err = 4;
        }
        if (err) { error(err); return 1; }
    }
    return 1;
}

void main() {
    print("RPN - type numbers and + - * / %, d s c, q to quit\r\n");
    while (1) {
        print("> ");
        readln();
        if (!doline()) break;
        showstk();
    }
}
