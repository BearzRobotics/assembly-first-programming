/* challenge.c - Chapter 11's independent challenge: six functions whose prototypes do NOT read straight off the registers.
 * The reader gets the stripped program (out/challenge) and writes a header for the six functions; this file is the answer key. */
#include <stdarg.h>
#include <stddef.h>
#include <stdio.h>

struct big { long a, b, c; };               /* 24 bytes: too big to come back in rax:rdx */
struct pair { int a, b; };

#define NOINLINE __attribute__((noinline))

NOINLINE struct big make_big(int n) { struct big r = { n, n * 2L, n * 3L }; return r; }
NOINLINE int logf_like(const char *fmt, ...)
{
    char buf[64];
    va_list ap;
    va_start(ap, fmt);
    int n = vsnprintf(buf, sizeof buf, fmt, ap);
    va_end(ap);
    return n;
}
NOINLINE float half(float x) { return x * 0.5f; }
NOINLINE int clamp(int v, int lo, int hi) { return v < lo ? lo : v > hi ? hi : v; }
NOINLINE unsigned char checksum8(const unsigned char *p, size_t n)
{
    unsigned char s = 0;
    for (size_t i = 0; i < n; i++)
        s = (unsigned char)(s * 3 + p[i]);
    return s;
}
NOINLINE void swap_pair(struct pair *p) { int t = p->a; p->a = p->b; p->b = t; }

int main(int argc, char **argv)
{
    (void)argv;
    struct big b = make_big(argc + 6);
    printf("make_big %ld %ld %ld\n", b.a, b.b, b.c);
    printf("logf_like %d\n", logf_like("%d-%s-%.1f", 42, "x", 2.5));
    printf("half %.2f\n", half(argc + 4.0f));
    printf("clamp %d %d %d\n", clamp(5, 0, 3), clamp(-5, 0, 3), clamp(2, 0, 3));
    unsigned char data[5] = { 1, 2, 3, 4, 250 };
    printf("checksum8 %u\n", checksum8(data, 5));
    struct pair p = { argc, 9 };
    swap_pair(&p);
    printf("swap_pair %d %d\n", p.a, p.b);
    return 0;
}
