/* libshout.c: a second plugin. */
#include <stdio.h>
const char *shout_name(void) { return "shout"; }
int shout_apply(int x) { return x * x; }
