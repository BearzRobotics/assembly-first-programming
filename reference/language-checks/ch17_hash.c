// Chapter 17: C has no hash table in its standard library, so you write one. This is the table of Chapter 17: FNV-1a, a power-of-two
// number of slots, linear probing, and doubling when more than three quarters full. It holds {hash, row + 1} slots and no keys.
// It inserts the keys "key0" .. "key999" and reports the same statistics as hashquality.asm (HASH=0).
// Then it tries the one hash table that POSIX does provide, hsearch(3), which has no way to delete an entry.
#define _GNU_SOURCE
#include <search.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static uint32_t fnv1a(const char *s, size_t n) {
    uint32_t h = 0x811c9dc5u;
    for (size_t i = 0; i < n; i++) { h ^= (uint8_t)s[i]; h *= 0x01000193u; }
    return h;
}

typedef struct { uint32_t hash; uint32_t row1; } slot;     // 8 bytes; row1 == 0 means empty
typedef struct { slot *slots; uint32_t mask; uint32_t count; } table;

static void grow(table *t, uint32_t cap) {
    slot *fresh = calloc(cap, sizeof(slot));
    if (t->slots)
        for (uint32_t i = 0; i <= t->mask; i++)
            if (t->slots[i].row1) {
                uint32_t j = t->slots[i].hash & (cap - 1);
                while (fresh[j].row1) j = (j + 1) & (cap - 1);
                fresh[j] = t->slots[i];
            }
    free(t->slots);
    t->slots = fresh;
    t->mask = cap - 1;
}

static void insert(table *t, uint32_t hash, uint32_t row) {
    uint64_t cap = t->slots ? (uint64_t)t->mask + 1 : 0;
    uint64_t want = cap;
    while ((uint64_t)(t->count + 1) * 4 > want * 3) want = want < 16 ? 16 : want * 2;
    if (want != cap) grow(t, (uint32_t)want);
    uint32_t i = hash & t->mask;
    while (t->slots[i].row1) i = (i + 1) & t->mask;
    t->slots[i] = (slot){hash, row + 1};
    t->count++;
}

int main(void) {
    table t = {0};
    char key[16];
    for (uint32_t i = 0; i < 1000; i++) {
        int n = snprintf(key, sizeof key, "key%u", i);
        insert(&t, fnv1a(key, (size_t)n), i);
    }
    uint64_t total = 0;
    uint32_t longest = 0;
    for (uint32_t i = 0; i <= t.mask; i++)
        if (t.slots[i].row1) {
            uint32_t d = (i - (t.slots[i].hash & t.mask)) & t.mask;
            total += d;
            if (d > longest) longest = d;
        }
    uint64_t avg100 = total * 100 / t.count;
    printf("C: %u keys in %u slots, longest displacement %u, average displacement %llu.%02llu (hashquality.asm printed the same)\n",
           t.count, t.mask + 1, longest, (unsigned long long)(avg100 / 100), (unsigned long long)(avg100 % 100));
    printf("C: sizeof(slot) = %zu, so %zu slots fill one 64-byte cache line\n", sizeof(slot), 64 / sizeof(slot));
    printf("C: fnv1a(\"foobar\") = 0x%08x\n", fnv1a("foobar", 6));
    free(t.slots);

    // hsearch(3): one global table, no resizing, no deletion.
    hcreate(10);
    ENTRY e = {.key = "apple", .data = (void *)3};
    hsearch(e, ENTER);
    ENTRY probe = {.key = "apple"};
    ENTRY *found = hsearch(probe, FIND);
    ENTRY missing = {.key = "pear"};
    printf("C: hsearch found apple -> %ld; pear -> %s; there is no function to delete an entry (man 3 hsearch)\n",
           found ? (long)found->data : -1L, hsearch(missing, FIND) ? "found" : "not found");
    hdestroy();
    return 0;
}
