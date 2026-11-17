/* padding.c - exercise 6: predict the layout, then let the compiler check you. */
#include <stddef.h>
#include <stdio.h>

struct a { char c; double d; char e; int f; };
struct b { double d; int f; char c; char e; };
struct c { char c; short s; char e; long l; short t; };

struct a ga;   /* objects of the three types, so that the symbol build carries their DWARF (the answer key) */
struct b gb;
struct c gc;

#define SHOW(t, f) printf("  %-3s offsetof %-2s = %2zu\n", #t, #f, offsetof(struct t, f))

int main(void)
{
    SHOW(a, c); SHOW(a, d); SHOW(a, e); SHOW(a, f);
    printf("  a   sizeof = %zu\n", sizeof(struct a));
    SHOW(b, d); SHOW(b, f); SHOW(b, c); SHOW(b, e);
    printf("  b   sizeof = %zu\n", sizeof(struct b));
    SHOW(c, c); SHOW(c, s); SHOW(c, e); SHOW(c, l); SHOW(c, t);
    printf("  c   sizeof = %zu\n", sizeof(struct c));
    return 0;
}
