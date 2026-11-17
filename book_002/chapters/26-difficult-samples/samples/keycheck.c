/* keycheck.c - a small "licence check" used to show packing and stripping. Written for this book; harmless.
   keycheck KEY   prints whether KEY is accepted. The right key is stored as a plain string: the point is how hard the program is to *reach*. */
#include <stdio.h>
#include <string.h>

static int check(const char *key) { return strcmp(key, "ember-37") == 0; }

int main(int argc, char **argv) {
    if (argc < 2) { puts("usage: keycheck KEY"); return 2; }
    if (check(argv[1])) { puts("access granted: vault opened"); return 0; }
    puts("access denied");
    return 1;
}
