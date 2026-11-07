/* test_abi.c: check the assembly functions of mathlib.asm against C implementations on random data, and check
   that none of them changes a callee-saved register (abi_check.asm). bad_count.asm is a deliberately wrong function. */
#include <stdio.h>
#include <stdint.h>
#include <stdlib.h>
#include "mathlib.h"

extern unsigned abi_check(void *function, long a, long b, long c);
extern size_t count_above_bad(const int *values, size_t count, int limit);

static uint64_t state = 88172645463325252ULL;
static uint64_t next(void) { state ^= state >> 12; state ^= state << 25; state ^= state >> 27; return state * 2685821657736338717ULL; }

static int failures;
static void expect(int ok, const char *what) { if (!ok) { printf("FAIL: %s\n", what); failures++; } }

int main(void) {
    for (int round = 0; round < 2000; round++) {
        size_t n = next() % 40;
        int values[40];
        long wide[40];
        long want_sum = 0, want_min = 0, want_max = 0;
        for (size_t i = 0; i < n; i++) {
            values[i] = (int)next();                       /* the whole range of int, negative values included */
            wide[i] = (long)next();
            want_sum += values[i];
            if (i == 0 || wide[i] < want_min) want_min = wide[i];
            if (i == 0 || wide[i] > want_max) want_max = wide[i];
        }
        expect(sum_ints(values, n) == want_sum, "sum_ints");
        int limit = (int)next();
        size_t want_above = 0;
        for (size_t i = 0; i < n; i++) want_above += values[i] > limit;
        expect(count_above(values, n, limit) == want_above, "count_above");
        if (n > 0) {
            struct min_max mm = min_max(wide, n);
            expect(mm.min == want_min && mm.max == want_max, "min_max");
        }
        int x = (int)next(), lo = (int)(next() % 100) - 50, hi = lo + (int)(next() % 100);
        int want = x < lo ? lo : (x > hi ? hi : x);
        expect(clamp(x, lo, hi) == want, "clamp");
    }
    int one[] = {1, 2, 3};
    expect(abi_check(sum_ints, (long)one, 3, 0) == 0, "sum_ints preserves callee-saved registers");
    expect(abi_check(clamp, 5, 1, 9) == 0, "clamp preserves callee-saved registers");
    expect(abi_check(min_max, (long)one, 3, 0) == 0, "min_max preserves callee-saved registers");
    expect(abi_check(count_above, (long)one, 3, 1) == 0, "count_above preserves callee-saved registers");
    unsigned bad = abi_check(count_above_bad, (long)one, 3, 1);
    expect(bad == 1, "abi_check catches the function that changes rbx (mask 1)");
    printf("abi_check(count_above_bad) = mask %u (bit 0 = rbx)\n", bad);
    printf(failures ? "%d failures\n" : "all checks passed\n", failures);
    return failures != 0;
}
