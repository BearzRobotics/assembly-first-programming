/* challenge.c - the program inside the independent challenge's file. The reader is not given this source. */
#include <stdio.h>
#include <string.h>

static const char *secret = "ledger-2026-q3";

int main(int argc, char **argv) {
    if (argc > 1 && strcmp(argv[1], secret) == 0) {
        puts("access granted: the quarterly totals are in /tmp/totals.csv");
        return 0;
    }
    puts("usage: tool KEY");
    return 1;
}
