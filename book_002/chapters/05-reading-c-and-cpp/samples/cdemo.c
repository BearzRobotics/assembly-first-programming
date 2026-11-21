/* cdemo.c - the C of Chapter 5: every function is one idea, and every function is noinline so that it stays one function. */
#include <stdint.h>
#include <stdio.h>

typedef struct {
    uint32_t id;
    int32_t balance;
    uint16_t flags;
    char name[12];
} rec_t;

#define NOINLINE __attribute__((noinline))

NOINLINE int widths(signed char c, unsigned char uc, short s, unsigned u, long l)
{
    return c + uc + s + (int)(u >> 1) + (int)l;
}

NOINLINE int shifts(int a, unsigned b)
{
    return (a >> 2) + (int)(b >> 2) + (a << 3);
}

NOINLINE int logic(int a, int b)
{
    if (a > 0 && b > 0)
        return 1;
    if (a < 0 || b < 0)
        return -1;
    return 0;
}

NOINLINE int element(const int *p, int i)
{
    return p[i] + *(p + 1) + p[0];
}

NOINLINE int field(const rec_t *r)
{
    return r->balance + r->flags + r->name[3];
}

NOINLINE unsigned long count(const char *s)
{
    unsigned long n = 0;
    while (*s++)
        n++;
    return n;
}

NOINLINE int total(const int *a, int n)
{
    int sum = 0;
    for (int i = 0; i < n; i++)
        sum += a[i];
    return sum;
}

NOINLINE int pick(int k)
{
    switch (k) {
    case 0: return 10;
    case 1: return 20;
    case 2: return 35;
    case 3: return 50;
    case 4: return 80;
    default: return -1;
    }
}

NOINLINE int apply(int (*f)(int), int x)
{
    return f(x) + 1;
}

NOINLINE int fact(int n)
{
    if (n <= 1)
        return 1;
    return n * fact(n - 1);
}

int main(void)
{
    int v[4] = {3, 4, 5, 6};
    rec_t r = {7, 100, 2, "abcdef"};
    printf("widths   %d\n", widths(-1, 200, -300, 10, 5));
    printf("shifts   %d\n", shifts(-16, 64));
    printf("logic    %d %d %d\n", logic(1, 2), logic(-1, 2), logic(0, 0));
    printf("element  %d\n", element(v, 2));
    printf("field    %d\n", field(&r));
    printf("count    %lu\n", count("hello"));
    printf("total    %d\n", total(v, 4));
    printf("pick     %d %d\n", pick(3), pick(9));
    printf("apply    %d\n", apply(fact, 5));
    return 0;
}
