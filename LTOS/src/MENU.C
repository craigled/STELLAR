// MENU.C - a menu of programs: a key picks one, and run() starts it.
//   CC MENU, ASM MENU, then MENU.
// run("line") ends this program and runs the line as if it had been typed.
// It does not come back: the new program loads over this one, and when it
// ends LTOS shows its prompt (type MENU again). MENU.SH can come back.
u16 k;

void main() {
    print("\r\n=== LTOS MENU ===\r\n\r\n");
    print("  1  CAL       this month\r\n");
    print("  2  CONTACTS  the address book\r\n");
    print("  3  LTWRITER  word processing\r\n");
    print("  4  LTCALC    a spreadsheet\r\n");
    print("  5  LTPLAN    the planner\r\n");
    print("  6  NANO      the editor\r\n");
    print("  7  TODO      the to-do list\r\n");
    print("  Q  quit\r\n\r\nChoice? ");
    while (1) {
        k = getc();
        if (k >= 'a' && k <= 'z') k = k - 'a' + 'A';
        if (k == 'Q' || k == 27) { print("\r\n"); return; }
        if (k >= '1' && k <= '7') { putc(k); print("\r\n"); }
        if (k == '1') run("CAL");
        if (k == '2') run("CONTACTS");
        if (k == '3') run("LTWRITER");
        if (k == '4') run("LTCALC");
        if (k == '5') run("LTPLAN");
        if (k == '6') run("NANO");
        if (k == '7') run("TODO");
    }
}
