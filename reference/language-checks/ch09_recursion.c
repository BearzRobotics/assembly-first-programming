#include <stdio.h>
/* Infinite recursion: each call needs a stack frame, so the stack eventually runs out. */
long depth(long n, volatile char *p) { volatile char pad[64]; pad[0] = (char)n; return depth(n + 1, pad) + pad[0]; }
int main(void) { printf("%ld\n", depth(0, 0)); return 0; }
