/* libgreet: a small shared library. Chapter 14's lab.
   Exports: greet (function), greet_count (data), greet_banner (a pointer in data).
   Does not export: helper (hidden visibility), hidden_total (static). */
#include <stdio.h>

int greet_count = 0;
static int hidden_total;
const char *greet_banner = "libgreet 1";

__attribute__((visibility("hidden"))) int helper(int x) { return x * 3 + 1; }

int greet(const char *name) {
    greet_count++;
    hidden_total += helper(greet_count);
    printf("hello, %s (%d)\n", name, hidden_total);
    return greet_count;
}

/* runs when the library is loaded, before main */
__attribute__((constructor)) static void libgreet_init(void) { greet_count = 100; }
