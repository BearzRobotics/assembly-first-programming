/* abi.c - small functions that show where two calling conventions put things (Chapter 22). Compiled, never linked, by clang
   for x86_64-linux-gnu (System V AMD64) and for x86_64-pc-windows-msvc (Microsoft x64). The arguments are int64_t on
   purpose: `long` is 64 bits on Linux and 32 bits on Windows, and long_bits() below shows that difference by itself. */
#include <stdarg.h>
#include <stdint.h>

struct pair { int64_t a, b; };
struct triple { int64_t a, b, c; };

/* six integer arguments */
int64_t sum6(int64_t a, int64_t b, int64_t c, int64_t d, int64_t e, int64_t f) { return a + b + c + d + e + f; }

/* eight: two of them do not fit in registers in either convention */
int64_t sum8(int64_t a, int64_t b, int64_t c, int64_t d, int64_t e, int64_t f, int64_t g, int64_t h) { return a + b + c + d + e + f + g + h; }

/* mixed integer and floating point arguments */
double mix(int64_t n, double x, int64_t m, double y) { return x * (double)n + y * (double)m; }

/* a 16-byte structure returned by value */
struct pair make_pair(int64_t a, int64_t b) { struct pair p = {a + 1, b + 2}; return p; }

/* a 24-byte structure passed by value */
int64_t take_triple(struct triple t) { return t.a + t.b * 2 + t.c * 3; }

/* a variadic function */
int64_t vsum(int n, ...) {
    va_list ap;
    va_start(ap, n);
    int64_t s = 0;
    for (int i = 0; i < n; i++) s += va_arg(ap, int64_t);
    va_end(ap);
    return s;
}

/* a leaf function with a local array: does it move the stack pointer? */
int64_t leaf(int64_t n) {
    volatile int64_t a[4];
    for (int64_t i = 0; i < 4; i++) a[i] = n + i;
    return a[n & 3];
}

/* uses many values at once, so a callee-saved register or two is needed across a call */
int64_t ext(int64_t);
int64_t keep(int64_t a, int64_t b, int64_t c) { return ext(a) + ext(b) + ext(c) + a + b + c; }

/* the size of `long` on this platform, in bits */
int long_bits(void) { return (int)sizeof(long) * 8; }

/* a structure of three `long` and an unsigned: its size is 32 bytes on Linux and 16 on Windows (wcount's `struct stats`) */
struct stats_like { long a, b, c; unsigned s; };
int stats_size(void) { return (int)sizeof(struct stats_like); }
