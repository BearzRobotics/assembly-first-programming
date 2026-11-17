// Chapter 20 in C: qsort (a comparison CALLBACK, like the book's), bsearch, and a bitset made of 64-bit words.
// qsort promises neither stability nor a particular algorithm, so this program counts and looks.
#include <stdio.h>
#include <stdint.h>
#include <stdlib.h>
#define N 2000
static long counter;
static int cmp_int(const void *a, const void *b) { counter++; uint32_t x = *(const uint32_t *)a, y = *(const uint32_t *)b; return (x > y) - (x < y); }
struct item { int key, index; };
static int cmp_item(const void *a, const void *b) { return ((const struct item *)a)->key - ((const struct item *)b)->key; }
static void fill(uint32_t *a, const char *kind) {
    uint32_t r = 12345;
    for (int i = 0; i < N; i++) {
        r = r * 1664525u + 1013904223u;
        a[i] = kind[0] == 'r' && kind[1] == 'a' ? r >> 8 : kind[0] == 's' ? (uint32_t)i : kind[0] == 'r' ? (uint32_t)(N - i) : 7u;
    }
}
static long count_for(const char *kind) {
    static uint32_t a[N];
    fill(a, kind);
    counter = 0;
    qsort(a, N, sizeof a[0], cmp_int);
    return counter;
}
int main(void) {
    struct item items[30];
    for (int i = 0; i < 30; i++) items[i] = (struct item){i % 3, i};
    qsort(items, 30, sizeof items[0], cmp_item);
    int stable = 1;
    for (int i = 1; i < 30; i++) if (items[i].key == items[i - 1].key && items[i].index < items[i - 1].index) stable = 0;
    printf("C       qsort (glibc)         random %ld  sorted %ld  reversed %ld  equal %ld  stable: %s\n",
           count_for("random"), count_for("sorted"), count_for("reversed"), count_for("equal"), stable ? "yes" : "no");
    static uint32_t s[N];
    fill(s, "random");
    qsort(s, N, sizeof s[0], cmp_int);
    uint32_t key = 5000000;
    size_t lo = 0, hi = N;                                   // lower_bound: C's library does not have one
    while (lo < hi) { size_t mid = (lo + hi) / 2; if (s[mid] < key) lo = mid + 1; else hi = mid; }
    printf("C       lower_bound(%u) = %zu (hand-written: the library has only bsearch, which %s)\n", key, lo, bsearch(&key, s, N, sizeof s[0], cmp_int) ? "found a match" : "found no match");
    uint64_t words[2] = {0, 0};
    int bits[] = {2, 5, 64, 69};
    for (int k = 0; k < 4; k++) words[bits[k] / 64] |= 1ull << (bits[k] % 64);
    int count = __builtin_popcountll(words[0]) + __builtin_popcountll(words[1]);
    int first = -1;
    for (int w = 0; w < 2 && first < 0; w++) {
        uint64_t x = words[w] & (w == 0 ? ~0ull << 6 : ~0ull);
        if (x) first = w * 64 + __builtin_ctzll(x);
    }
    printf("C       marks {2,5,64,69}: count %d, first set bit at or after 6: %d\n", count, first);
    return 0;
}
