/* callconv_c.c - gcc calls the Zig functions of src/callconv.zig: two compilers, one calling convention. */
#include <stdint.h>
#include <stdio.h>

typedef struct { uint64_t a, b; } Pair;
typedef struct { uint64_t a, b, c; } Big;
Pair make_pair(uint64_t a, uint64_t b);
Big make_big(uint64_t a);
double sum_f(double a, double b);
uint64_t seventh(uint64_t, uint64_t, uint64_t, uint64_t, uint64_t, uint64_t, uint64_t);

int main(void)
{
    Pair p = make_pair(10, 20);
    Big b = make_big(100);
    printf("make_pair(10, 20) = {%lu, %lu}\n", p.a, p.b);
    printf("make_big(100)     = {%lu, %lu, %lu}\n", b.a, b.b, b.c);
    printf("sum_f(1.5, 2.25)  = %g\n", sum_f(1.5, 2.25));
    printf("seventh(1..7)     = %lu\n", seventh(1, 2, 3, 4, 5, 6, 7));
    return 0;
}
