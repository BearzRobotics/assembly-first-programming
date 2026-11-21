/* patterns.c - the sample of Chapter 7: small functions, each one a pattern a compiler treats in a recognizable way.
 * The reader meets the machine code first; this file is the answer key. Compiled, not linked (gcc -c, clang -c) at five
 * optimization levels, so the code of each function is all there is to look at. */
#include <stdio.h>
#include <string.h>

/* loops, closed forms, vectorization */
int sum_to(int n) { int s = 0; for (int i = 0; i < n; i++) s += i; return s; }
int dot(const int *a, const int *b, int n) { int s = 0; for (int i = 0; i < n; i++) s += a[i] * b[i]; return s; }

/* strength reduction: multiplying and dividing by constants */
int times10(int x) { return x * 10; }
int times7(int x) { return x * 7; }
unsigned div10(unsigned x) { return x / 10; }
int div100(int x) { return x / 100; }
int mod8(int x) { return x % 8; }

/* constant folding and dead code */
int fixed(void) { int a = 6, b = 7; return a * b; }
int dead(int x) { int unused = x * 37; (void)unused; return x + 1; }

/* calls: inlining and tail calls */
extern int helper(int);
int tail(int x) { return helper(x + 1); }
static int sq(int x) { return x * x; }
int sumsq(int a) { return sq(a) + sq(a + 1); }

/* switch lowering */
int classify(int c)
{
    switch (c) {
    case 0: return 10;
    case 1: return 20;
    case 2: return 30;
    case 3: return 45;
    case 4: return 5;
    case 5: return 99;
    default: return -1;
    }
}
int dispatch(int c, int x)
{
    switch (c) {
    case 0: return x + 1;
    case 1: return x * 3;
    case 2: return x ^ 0x55;
    case 3: return x - 7;
    case 4: return x << 2;
    case 5: return ~x;
    default: return x;
    }
}
int sparse(int c)
{
    switch (c) {
    case 3: return 1;
    case 100: return 2;
    case 5000: return 3;
    default: return 0;
    }
}

/* data layout: arrays of structures, tables of function pointers */
struct point { int x, y; };
int get_y(const struct point *p, int i) { return p[i].y; }
int add(int a, int b) { return a + b; }
int sub(int a, int b) { return a - b; }
int mul(int a, int b) { return a * b; }
int apply(int op, int a, int b)
{
    static int (*const ops[])(int, int) = {add, sub, mul};
    return ops[op](a, b);
}

/* library calls the compiler knows about */
void clear64(char *p) { memset(p, 0, 64); }
size_t hello_len(void) { return strlen("hello"); }
void greet(void) { printf("hello\n"); }

/* the stack protector, and position-independent addressing */
void readline(void) { char buf[16]; if (fgets(buf, sizeof buf, stdin)) puts(buf); }
int g;
int *addr_g(void) { return &g; }
