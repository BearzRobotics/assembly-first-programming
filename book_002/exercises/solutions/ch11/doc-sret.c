/* doc-sret.c - Chapter 11's documentation exercise: what does the System V ABI do with (a) a 24-byte structure returned by value and
 * (b) a variadic call with a floating-point argument?  gcc -O1 -S -masm=intel doc-sret.c  and read the assembly. */
#include <stdio.h>
struct big { long a, b, c; };
__attribute__((noinline)) struct big make(int n) { struct big r = { n, n + 1, n + 2 }; return r; }
int main(int argc, char **argv)
{
    (void)argv;
    struct big b = make(argc);
    printf("%ld %f\n", b.a + b.b + b.c, 2.5 * argc);
    return 0;
}
