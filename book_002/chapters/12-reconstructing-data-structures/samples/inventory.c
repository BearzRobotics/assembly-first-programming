/* inventory.c - the independent challenge of Chapter 12. A program with three data structures and the functions that use them; the reader
 * gets only the stripped binary and recovers the declarations. The answer key is the symbol build (gdb's ptype /o). */
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define NOINLINE __attribute__((noinline))

struct sample {              /* a sensor reading */
    uint64_t t;
    int16_t v[3];
    uint8_t ok;
};

struct chunk {               /* a buffer chunk in a chain */
    struct chunk *next;
    uint32_t used;
    uint8_t data[28];
};

struct cmd {                 /* a command with a tag */
    uint8_t op;
    union {
        struct { uint32_t addr; uint16_t len; } read;
        struct { uint32_t addr; uint32_t val; } write;
        struct { uint16_t ms; } wait;
    } a;
};

NOINLINE long sample_sum(const struct sample *s, int n)
{
    long t = 0;
    for (int i = 0; i < n; i++)
        if (s[i].ok)
            t += s[i].v[0] + s[i].v[1] + s[i].v[2];
    return t;
}

NOINLINE struct chunk *chunk_append(struct chunk *head, const void *p, uint32_t n)
{
    struct chunk *c = head;
    while (c && c->next)
        c = c->next;
    if (!c || c->used + n > sizeof c->data) {
        struct chunk *fresh = calloc(1, sizeof *fresh);
        if (c)
            c->next = fresh;
        else
            head = fresh;
        c = fresh;
    }
    memcpy(c->data + c->used, p, n);
    c->used += n;
    return head;
}

NOINLINE uint32_t cmd_cost(const struct cmd *c)
{
    switch (c->op) {
    case 'R': return 10 + c->a.read.len;
    case 'W': return 20 + (c->a.write.val != 0);
    case 'D': return c->a.wait.ms;
    default: return 0;
    }
}

int main(void)
{
    struct sample s[3] = {{100, {1, 2, 3}, 1}, {200, {10, 20, 30}, 0}, {300, {-5, 5, 7}, 1}};
    printf("sample_sum %ld\n", sample_sum(s, 3));
    struct chunk *head = NULL;
    for (int i = 0; i < 5; i++)
        head = chunk_append(head, "0123456789", 10);
    int chunks = 0;
    for (struct chunk *c = head; c; c = c->next)
        chunks++;
    printf("chunks %d used %u\n", chunks, head->used);
    struct cmd cmds[3] = {{'R', {.read = {0x1000, 64}}}, {'W', {.write = {0x2000, 7}}}, {'D', {.wait = {250}}}};
    uint32_t cost = 0;
    for (int i = 0; i < 3; i++)
        cost += cmd_cost(&cmds[i]);
    printf("cost %u\n", cost);
    return 0;
}
