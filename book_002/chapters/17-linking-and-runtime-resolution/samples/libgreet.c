/* libgreet.c: a plugin for plughost: exports greet_name and greet_apply. */
#include <stdio.h>
const char *greet_name(void) { return "greet"; }
int greet_apply(int x) { return x * 3 + 1; }
