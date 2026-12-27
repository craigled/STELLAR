// MENU.C - A simple flexible menu app that uses a text file called MENU.DEF that lists, 
// describes and instructs the menu app what to present to a user as far as available apps
// and commands in the LTOS system. 
// Lines consist of text, separated by a colon ':' delimeter:  1:CAL:Show this month:A:CAL
// The number (part 1 of the line) runs the app in part 5; the letter (part 4) shows its 
// manual page: MAN CAL
// By Craig Ledbetter, Dec 2026

extern "STD.LIB";
extern void copy(u16 to, u16 from);     // strcpy
extern u16 len(u16 t);                  // strlen
extern void exit(u16 n);                // ends the program, with status n

u8 ln[128];                             // a line of the file
u8 part[41];                            // one part of it
u8 cmd[46];                             // MAN and the app's name

void cls() {                            // Vt100 Escape sequence to clear the screen
    print("\e[2J\e[H");
}

void printsp(u16 c, u16 n) {		// Prints a set number of specified characters
    while(n > 0) {
        putc(c);
        n--;
    }
}

void field(u16 n) {                     // part n (1 to 5) of ln -> part
    u16 i = 0, j = 0, k = 1;
    while (ln[i] && k < n) { if (ln[i] == ':') k++; i++; }
    while (ln[i] && ln[i] != ':' && j < 40) { part[j] = ln[i]; i++; j++; }
    part[j] = 0;
}

void man() {                            // runs MAN for the app in part; never comes back
    copy(cmd, "MAN ");                  // strcpy(cmd, "MAN ")
    copy(cmd + len(cmd), part);         // strcat(cmd, part)
    run(cmd);
}

void col(u16 n, u16 wide) {             // shows part n, filled out to wide
    u16 w = 0;
    field(n);
    print(part);
    while (part[w]) w++;
    while (w < wide) { putc(' '); w++; }
}

void main() {
    u16 c = 0, letter = 0;
    cls();

    print("\r\n\n");                    // Display Title Heading
    printsp(' ',19);
    printsp('=',11);
    print(" 1802 LTOS APP MENU ");
    printsp('=',11);
    print("\r\n\n");
    printsp(' ',19);
    print("APP");
    printsp(' ',34);
    print("HELP\r\n");

    if (!fopen("/BIN/MENU.DEF")) { 
        print("There is no /BIN/MENU.DEF\r\n"); 
        exit(1); 
    }

    while (fgets(ln) != 65535) {                // First thing, list all the lines as a menu
        printsp(' ',15);
        col(1, 4);
        col(2, 10);
        col(3, 28); 
        col(4, 1); 
        print("\r\n");
    }

    while (1) {
        print("\r\n");
        printsp(' ',15);
        print("Your choice: ");
        c = getc();
        print("\r\n");
        if (c == 27) exit(0);                    // Esc
        if (c >= 'a' && c <= 'z') c -= 32;      // Convert a -> A
        fopen("/BIN/MENU.DEF");                      // back to the top
        while (fgets(ln) != 65535) {
            field(4); 
            letter = part[0];
            field(1);
            if (part[0] == c || letter == c) {  // its number or its letter
                field(5);
                if (part[0] == 0) exit(1);       // no program: Quit
                if (letter == c) man();         // the letter: its manual
                run(part);                      // the number: runs it; never comes back
            }
        }
        print("No such choice");
    }
}
