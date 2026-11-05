// Chapter 13: the C library's qsort and bsearch, with the comparisons counted.
#include <stdio.h>
#include <stdlib.h>
static long calls;
static int cmp(const void *a, const void *b) {
    calls++;
    unsigned x = *(const unsigned *)a, y = *(const unsigned *)b;
    return (x > y) - (x < y);
}
int main(void) {
    static unsigned small[1000];
    unsigned x = 12345;
    for (int i = 0; i < 1000; i++) { x = x * 1664525u + 1013904223u; small[i] = x >> 16; }
    qsort(small, 1000, sizeof small[0], cmp);
    printf("C   qsort 1000 pseudo-random numbers: %ld comparisons\n", calls);
    static unsigned big[1000000];
    for (unsigned i = 0; i < 1000000; i++) big[i] = 2 * i;
    unsigned targets[] = {1999998u, 7u};
    for (int t = 0; t < 2; t++) {
        calls = 0;
        unsigned *p = bsearch(&targets[t], big, 1000000, sizeof big[0], cmp);
        printf("C   bsearch for %u in 1000000: %s, %ld comparisons\n", targets[t], p ? "found" : "not found", calls);
    }
    return 0;
}
