/* iface.c - Chapter 10 lab: twelve small functions with different interfaces, and a main that uses them.
 * The reader gets the stripped program and has to recover each function's PROTOTYPE: how many arguments, of what kind,
 * and what comes back. Every function is noinline and called from main (so that it exists as a separate function). */
#include <stdio.h>
#include <stddef.h>

struct point { int x; int y; };

struct ops {                              /* a table of function pointers, like the one curl uses for its protocols */
    int  (*add)(int, int);
    int  (*sub)(int, int);
    const char *name;
};

#define NOINLINE __attribute__((noinline))

NOINLINE int add3(int a, int b, int c) { return a + b + c; }
NOINLINE long scale(long x, int k) { return x * k + 1; }
NOINLINE unsigned parity(unsigned x) { unsigned p = 0; while (x) { p ^= x & 1; x >>= 1; } return p; }
NOINLINE char first_upper(const char *s)
{
    for (; *s; s++)
        if (*s >= 'A' && *s <= 'Z')
            return *s;
    return 0;
}
NOINLINE void fill(int *dst, int n, int v) { for (int i = 0; i < n; i++) dst[i] = v + i; }
NOINLINE double mix(double a, double b, int t) { return a * t + b * (4 - t); }
NOINLINE int count_neg(const int *a, size_t n) { int c = 0; for (size_t i = 0; i < n; i++) c += a[i] < 0; return c; }
NOINLINE int dist2(const struct point *p, const struct point *q)
{
    int dx = p->x - q->x, dy = p->y - q->y;
    return dx * dx + dy * dy;
}
NOINLINE _Bool is_pow2(unsigned x) { return x != 0 && (x & (x - 1)) == 0; }
NOINLINE int apply(int (*f)(int), int x) { return f(x) + f(x + 1); }
NOINLINE void walk(const int *a, size_t n, void (*cb)(int, void *), void *ctx)
{
    for (size_t i = 0; i < n; i++)
        cb(a[i], ctx);
}
NOINLINE long sum7(long a, long b, long c, long d, long e, long f, long g) { return a + 2 * b + 3 * c + 4 * d + 5 * e + 6 * f + 7 * g; }
NOINLINE int run_op(const struct ops *o, int sel, int a, int b) { return sel ? o->sub(a, b) : o->add(a, b); }

static int plus(int a, int b) { return a + b; }
static int minus(int a, int b) { return a - b; }
static const struct ops table = { plus, minus, "arith" };

static int twice(int v) { return 2 * v; }
static void accumulate(int v, void *ctx) { *(int *)ctx += v; }

int main(int argc, char **argv)
{
    (void)argv;
    int a[5] = { 3, -1, 4, -1, 5 };
    int buf[4];
    struct point p = { 1, 2 }, q = { 4, 6 };
    int total = 0;
    fill(buf, 4, argc * 10);
    walk(a, 5, accumulate, &total);
    printf("add3 %d\n", add3(1, 2, 3));
    printf("scale %ld\n", scale(1000000000000L, argc + 6));
    printf("parity %u\n", parity(0xb7u + argc));
    printf("first_upper %c\n", first_upper("abcDef"));
    printf("fill %d %d %d %d\n", buf[0], buf[1], buf[2], buf[3]);
    printf("mix %.2f\n", mix(1.5, 2.5, argc + 1));
    printf("count_neg %d\n", count_neg(a, 5));
    printf("dist2 %d\n", dist2(&p, &q));
    printf("is_pow2 %d %d\n", is_pow2(64), is_pow2(65 + argc));
    printf("apply %d\n", apply(twice, 10));
    printf("walk %d\n", total);
    printf("sum7 %ld\n", sum7(1, 2, 3, 4, 5, 6, 7));
    printf("run_op %s %d %d\n", table.name, run_op(&table, 0, 7, 3), run_op(&table, 1, 7, 3));
    return 0;
}
