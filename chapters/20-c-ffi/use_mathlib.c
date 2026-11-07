/* use_mathlib.c: C calling the assembly functions of mathlib.asm. */
#include <stdio.h>
#include "mathlib.h"

int main(void) {
    int scores[] = {14, 9, 17, 3, 12, 18, 8};
    long big[] = {40, -7, 1000000000000L, 5};
    size_t n = sizeof scores / sizeof scores[0];

    printf("sum_ints      = %ld\n", sum_ints(scores, n));
    printf("clamp(25,3,18) = %d, clamp(-4,3,18) = %d, clamp(10,3,18) = %d\n", clamp(25, 3, 18), clamp(-4, 3, 18), clamp(10, 3, 18));
    struct min_max mm = min_max(big, 4);
    printf("min_max       = %ld .. %ld\n", mm.min, mm.max);
    printf("count_above(10) = %zu\n", count_above(scores, n, 10));
    return 0;
}
