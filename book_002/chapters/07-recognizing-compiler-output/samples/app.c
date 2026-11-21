/* app.c - a small whole program (linked, not stripped) for section 7.11: the functions a compiler and linker add or split off. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static int scale(int x, int k) { return x * k + (x >> 3); }          /* called with a constant k: a ".constprop" clone */

__attribute__((noinline)) static int parse(const char *s, int base)
{
    char *end;
    long v = strtol(s, &end, base);
    if (*end) {                                                        /* the unlikely path is moved out of line: ".cold" */
        fprintf(stderr, "bad number: %s\n", s);
        exit(3);
    }
    return scale((int)v, 10) + scale((int)v, 10) / 3;
}

__attribute__((noinline)) static int check(const char *s, int n)
{
    if (!s || n < 0 || strlen(s) > 64) {                               /* a guard that can be split from the rest: ".part" */
        fputs("invalid\n", stderr);
        abort();
    }
    return parse(s, 10) + n;
}

int main(int argc, char **argv)
{
    int total = 0;
    if (argc > 100) {                                                  /* ends in exit(): the compiler treats it as unlikely */
        fputs("too many arguments\n", stderr);
        exit(2);
    }
    for (int i = 1; i < argc; i++)
        total += check(argv[i], i);
    printf("%d\n", total);
    return 0;
}
