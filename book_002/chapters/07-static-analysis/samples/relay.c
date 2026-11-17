/* relay.c - Chapter 7's independent challenge. A tiny command relay. Reads one command per line from standard input.
 *   ping          -> pong
 *   echo TEXT     -> TEXT
 *   quit          -> bye
 * And one command that is not in the usage text: it is only available when the program is started with --maintenance,
 * and then  sweep  prints the line "sweep complete: 7 files removed". The reader finds that out without running the program. */
#include <stdio.h>
#include <string.h>

static int maintenance;

static void sweep(void) { puts("sweep complete: 7 files removed"); }

int main(int argc, char **argv) {
    char line[200];
    if (argc > 1 && strcmp(argv[1], "--maintenance") == 0) maintenance = 1;
    puts("relay ready (ping, echo TEXT, quit)");
    while (fgets(line, sizeof line, stdin)) {
        line[strcspn(line, "\n")] = 0;
        if (strcmp(line, "ping") == 0) puts("pong");
        else if (strncmp(line, "echo ", 5) == 0) puts(line + 5);
        else if (maintenance && strcmp(line, "sweep") == 0) sweep();
        else if (strcmp(line, "quit") == 0) { puts("bye"); return 0; }
        else puts("?");
    }
    return 0;
}
