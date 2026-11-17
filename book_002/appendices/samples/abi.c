/* abi.c: the calling-convention examples of Appendices D and E, compiled for System V (gcc) and for Microsoft x64 (mingw-w64 gcc). */
struct pair { long long a, b; };          /* 16 bytes: two registers in System V, a hidden pointer in Microsoft x64 */
struct big { long long a, b, c; };        /* 24 bytes: memory in both */

long long seven(long long a, long long b, long long c, long long d, long long e, long long f, long long g) { return a + b + c + d + e + f + g; }
struct pair make_pair(long long x) { struct pair p = { x, x + 1 }; return p; }
struct big make_big(long long x) { struct big p = { x, x + 1, x + 2 }; return p; }
double scale(double x, int n, float y) { return x * n + y; }
extern long long callee(long long);
long long keep(long long x) { long long y = callee(x); return y + x; }   /* x must survive the call: a callee-saved register */
extern int printf(const char *, ...);
void say(double d) { printf("%f\n", d); }                  /* variadic: System V sets al to the number of vector registers */
