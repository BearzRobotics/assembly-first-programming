/* conv.c - seven small functions that show the Microsoft x64 calling convention, compiled (not linked) for Windows and, for comparison,
   for Linux. Built with -O1 -fno-asynchronous-unwind-tables so that only the convention is visible. */
struct pair { long long x, y; };
struct small { int a, b; };

long long six(long long a, long long b, long long c, long long d, long long e, long long f) { return a + b * c + d * e + f; }

double mix(int a, double b, int c, double d) { return a + b + c + d; }

long long pair_sum(struct pair p) { return p.x + p.y; }

int small_sum(struct small s) { return s.a + s.b; }

extern long long ext(long long, long long, long long, long long, long long);
long long caller(long long a) { return ext(a, a + 1, a + 2, a + 3, a + 4); }

int long_size(void) { return sizeof(long); }

/* an empty function that tells the compiler it destroys rsi, rdi and xmm6: the target's convention decides which of those it must save */
void clobber(void) { __asm__ volatile("" ::: "rsi", "rdi", "xmm6"); }
