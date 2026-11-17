// Chapter 19: the same job as bench.asm in C: N objects of 56 bytes; allocate, store i, add the numbers up, release.
// malloc/free, a hand-written arena (a buffer and a cursor), glibc's obstack (an arena with a standard interface),
// and a pool with a free list and generational handles.
#define obstack_chunk_alloc malloc
#define obstack_chunk_free free
#include <obstack.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <time.h>

#define N 20000
typedef struct { uint32_t v; unsigned char rest[52]; } Obj;   // 56 bytes, like the graveyard entry

static double now_ms(void) { struct timespec ts; clock_gettime(CLOCK_MONOTONIC, &ts); return ts.tv_sec * 1e3 + ts.tv_nsec / 1e6; }

// --- an arena: the whole allocator is three lines
static unsigned char *arena_base; static size_t arena_used, arena_cap;
static void *arena_alloc(size_t n, size_t align) {
    size_t start = (arena_used + align - 1) & ~(align - 1);
    if (start + n > arena_cap) return NULL;
    arena_used = start + n;
    return arena_base + start;
}

// --- a pool with generational handles: slot i is in use when gens[i] is odd
typedef struct { uint32_t idx, gen; } Handle;
static Obj *slots; static uint32_t *gens, *next_free, cap, free_head = UINT32_MAX;
static void pool_init(uint32_t n) {
    slots = calloc(n, sizeof(Obj)); gens = calloc(n, 4); next_free = calloc(n, 4); cap = n;
    for (uint32_t i = 0; i < n; i++) next_free[i] = i + 1 < n ? i + 1 : UINT32_MAX;
    free_head = 0;
}
static Handle pool_alloc(void) { uint32_t i = free_head; free_head = next_free[i]; gens[i]++; return (Handle){i, gens[i]}; }
static Obj *pool_get(Handle h) { return h.idx < cap && (h.gen & 1) && gens[h.idx] == h.gen ? &slots[h.idx] : NULL; }
static int pool_free(Handle h) { if (!pool_get(h)) return 0; gens[h.idx]++; next_free[h.idx] = free_head; free_head = h.idx; return 1; }

static Obj *refs[N]; static Handle hs[N];

static void report(const char *what, uint64_t sum, double t0) { printf("C %-8s checksum %llu, %.2f ms\n", what, (unsigned long long)sum, now_ms() - t0); }

int main(void) {
    uint64_t sum;
    double t0 = now_ms();
    for (uint32_t i = 0; i < N; i++) { refs[i] = malloc(sizeof(Obj)); refs[i]->v = i; }
    sum = 0; for (uint32_t i = 0; i < N; i++) sum += refs[i]->v;
    for (uint32_t i = 0; i < N; i++) free(refs[i]);
    report("malloc", sum, t0);

    t0 = now_ms();
    arena_cap = N * sizeof(Obj); arena_base = malloc(arena_cap); arena_used = 0;
    for (uint32_t i = 0; i < N; i++) { refs[i] = arena_alloc(sizeof(Obj), 8); refs[i]->v = i; }
    sum = 0; for (uint32_t i = 0; i < N; i++) sum += refs[i]->v;
    arena_used = 0; free(arena_base);                      // "free everything": one assignment
    report("arena", sum, t0);

    t0 = now_ms();
    struct obstack ob; obstack_init(&ob);
    for (uint32_t i = 0; i < N; i++) { refs[i] = obstack_alloc(&ob, sizeof(Obj)); refs[i]->v = i; }
    sum = 0; for (uint32_t i = 0; i < N; i++) sum += refs[i]->v;
    obstack_free(&ob, NULL);
    report("obstack", sum, t0);

    t0 = now_ms();
    pool_init(N);
    for (uint32_t i = 0; i < N; i++) { hs[i] = pool_alloc(); pool_get(hs[i])->v = i; }
    sum = 0; for (uint32_t i = 0; i < N; i++) sum += pool_get(hs[i])->v;
    for (uint32_t i = 0; i < N; i++) pool_free(hs[i]);
    report("pool", sum, t0);

    pool_init(4);                                           // a fresh small pool for the stale-handle demonstration
    Handle a = pool_alloc(); (void)pool_free(a);
    Handle b = pool_alloc();                                // reuses the slot a had
    printf("C pool: a = {%u,%u}, b = {%u,%u}; pool_get(a) %s, pool_get(b) %s\n", a.idx, a.gen, b.idx, b.gen,
           pool_get(a) ? "found a slot (BUG)" : "is NULL (stale)", pool_get(b) ? "finds the slot" : "is NULL");
    return 0;
}
