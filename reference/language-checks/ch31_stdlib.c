/* Chapter 31: what the C library gives you: qsort and bsearch, and nothing else from this book's list. Everything else you write. */
#include <stdio.h>
#include <stdlib.h>
static int cmp(const void *a, const void *b) { unsigned x = *(const unsigned *)a, y = *(const unsigned *)b; return (x > y) - (x < y); }
int main(void) {
    unsigned xs[] = {30, 10, 20};
    qsort(xs, 3, sizeof xs[0], cmp);
    unsigned key = 20;
    unsigned *hit = bsearch(&key, xs, 3, sizeof xs[0], cmp);
    printf("C qsort: %u %u %u; bsearch(20) found at index %ld\n", xs[0], xs[1], xs[2], (long)(hit - xs));
    printf("C has no dynamic array, hash map, heap, tree, arena or bitset in its standard library (hsearch is a single global table: see Chapter 17)\n");
    return 0;
}
