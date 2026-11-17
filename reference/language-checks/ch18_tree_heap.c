/* Chapter 18 in C: the same binary heap and binary search tree, written by hand (C's standard library has neither; qsort and
 * bsearch work on arrays). The comparisons are counted exactly as the assembly counts them, so the numbers must match
 * the ones printed by chapters/18-trees-and-heaps/heap and bst. */
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>

static uint64_t cmps;

static void sift_up(uint64_t *h, size_t i) {
    uint64_t x = h[i];
    while (i > 0) {
        size_t p = (i - 1) / 2;
        cmps++;
        if (h[p] <= x) break;
        h[i] = h[p];
        i = p;
    }
    h[i] = x;
}

static void sift_down(uint64_t *h, size_t n, size_t i) {
    uint64_t x = h[i];
    for (;;) {
        size_t c = 2 * i + 1;
        if (c >= n) break;
        if (c + 1 < n) { cmps++; if (!(h[c + 1] >= h[c])) c++; }
        cmps++;
        if (x <= h[c]) break;
        h[i] = h[c];
        i = c;
    }
    h[i] = x;
}

typedef struct { uint32_t key, left, right; } Node;
#define NONE 0xFFFFFFFFu

static uint32_t tree_insert(Node *t, uint32_t *n, uint32_t *root, uint32_t key) {
    uint32_t idx = (*n)++;
    t[idx] = (Node){key, NONE, NONE};
    if (idx == 0) { *root = 0; return idx; }
    uint32_t cur = *root;
    for (;;) {
        cmps++;
        uint32_t *link = key < t[cur].key ? &t[cur].left : &t[cur].right;
        if (*link == NONE) { *link = idx; return idx; }
        cur = *link;
    }
}

static uint32_t height(const Node *t, uint32_t i) {
    if (i == NONE) return 0;
    uint32_t l = height(t, t[i].left), r = height(t, t[i].right);
    return 1 + (l > r ? l : r);
}

static void balanced_order(uint32_t *out, uint32_t *n, uint32_t lo, uint32_t hi) {
    /* the order that builds the shortest tree: the middle first, then the middle of each half (level by level) */
    uint32_t qlo[2048], qhi[2048], head = 0, tail = 0;
    qlo[tail] = lo; qhi[tail++] = hi;
    while (head < tail) {
        uint32_t a = qlo[head], b = qhi[head++];
        if (a > b) continue;
        uint32_t mid = (a + b) / 2;
        out[(*n)++] = mid;
        qlo[tail] = a; qhi[tail++] = mid - 1;
        qlo[tail] = mid + 1; qhi[tail++] = b;
    }
}

int main(void) {
    uint32_t vals[9] = {9, 4, 7, 1, 8, 2, 6, 3, 5};
    uint64_t h[9], g[9];
    for (int i = 0; i < 9; i++) { h[i] = (uint64_t)vals[i] << 32 | (uint32_t)i; g[i] = h[i]; }
    cmps = 0;
    for (int i = 9 / 2 - 1; i >= 0; i--) sift_down(h, 9, i);
    printf("C heap: heapify of 9 numbers: %llu comparisons\n", (unsigned long long)cmps);
    cmps = 0;
    uint64_t p[9];
    for (int i = 0; i < 9; i++) { p[i] = g[i]; sift_up(p, i); }
    printf("C heap: 9 pushes: %llu comparisons\n", (unsigned long long)cmps);

    static Node t[1023];
    uint32_t n = 0, root = NONE;
    cmps = 0;
    for (uint32_t k = 1; k <= 1023; k++) tree_insert(t, &n, &root, k);
    printf("C tree: 1023 keys in sorted order: height %u, %llu comparisons\n", height(t, root), (unsigned long long)cmps);
    uint32_t order[1023], m = 0;
    balanced_order(order, &m, 1, 1023);
    n = 0; root = NONE; cmps = 0;
    for (uint32_t i = 0; i < m; i++) tree_insert(t, &n, &root, order[i]);
    printf("C tree: 1023 keys in balanced order: height %u, %llu comparisons\n", height(t, root), (unsigned long long)cmps);
    return 0;
}
