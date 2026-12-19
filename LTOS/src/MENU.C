// MENU.C - a menu of programs: a key picks one, and run() starts it.
// Written by Craig Ledbetter, Dec 2026
//   Compile using CC MENU, ASM MENU, then run MENU.
// run("line") ends this program and runs the line as if it had been typed.
// It does not come back: the new program loads over this one, and when it
// ends LTOS shows its prompt (so you will have to type MENU again). A MENU.SH can come back.

u16 k;

void printsp(u16 c, u16 n) {
    while(n > 0) {
        putc(c);
        n--;
    }
}

void cls() {
    print("\e[2J\e[H");
}

void main() {
    cls();
    print("\r\n\n");
    printsp(' ',10);
    printsp('=',6);
    print(" 1802 LTOS APP MENU ");
    printsp('=',6);
    print("\r\n\n");
    printsp(' ',5);
    print("   APP                               HELP\r\n");
    printsp(' ',5);
    print("1  CAL       Show this month         A\r\n");
    printsp(' ',5);
    print("2  CONTACTS  Your address book       B\r\n");
    printsp(' ',5);
    print("3  LTWRITER  Word processing         C\r\n");
    printsp(' ',5);
    print("4  LTCALC    Simple spreadsheet      D\r\n");
    printsp(' ',5);
    print("5  LTPLAN    Project planner         E\r\n");
    printsp(' ',5);
    print("6  NANO      Simple editor           F\r\n");
    printsp(' ',5);
    print("7  TODO      Your to-do list         G\r\n");
    printsp(' ',5);
    print("8  IDE       Programming Environment H\r\n");
    printsp(' ',5);
    print("9  LC        LTOS File Commander     I\r\n");
    printsp(' ',5);
    print("Q  quit\r\n\nChoice? ");
    while (1) {
        k = getc();
        if (k >= 'a' && k <= 'z') k = k - 'a' + 'A';
        if (k == 'Q' || k == 27) { print("\r\n"); return; }
             print("\r\n\n");
             if (k == '1') run("CAL");
             if (k == '2') run("CONTACTS");
             if (k == '3') run("LTWRITER");
             if (k == '4') run("LTCALC");
             if (k == '5') run("LTPLAN");
             if (k == '6') run("NANO");
             if (k == '7') run("TODO");
             if (k == '8') run("IDE");
             if (k == '9') run("LC");

             if (k == 'A') run("MAN CAL");
             if (k == 'B') run("MAN CONTACTS");
             if (k == 'C') run("MAN LTWRITER");
             if (k == 'D') run("MAN LTCALC");
             if (k == 'E') run("MAN LTPLAN");
             if (k == 'F') run("MAN NANO");
             if (k == 'G') run("MAN TODO");
             if (k == 'H') run("MAN IDE");
             if (k == 'I') run("MAN LC");
        
    }
}
