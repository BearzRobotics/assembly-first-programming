/* lab.c - the lab program of Chapter 12: one data structure per function.
 * Everything here is a structure you built in Book 1 (Chapters 12, 15, 17, 18); the exercise is to see it again from the outside,
 * in compiled code, with the source withheld. Every function is noinline so that each one stays a separate thing to read. */
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

#define NOINLINE __attribute__((noinline))

/* ---- a record with padding ------------------------------------------------------------------------------------------------- */
struct item {
    uint32_t id;
    uint8_t kind;
    uint16_t qty;
    char name[12];
    double price;
};

NOINLINE double total_value(const struct item *v, int n)   /* array of structures: the stride is sizeof(struct item) */
{
    double t = 0;
    for (int i = 0; i < n; i++)
        t += v[i].price * v[i].qty;
    return t;
}

NOINLINE double total_columns(const double *price, const uint16_t *qty, int n)   /* the same sum over columns (Book 1, Chapter 16) */
{
    double t = 0;
    for (int i = 0; i < n; i++)
        t += price[i] * qty[i];
    return t;
}

/* ---- a singly linked list ---------------------------------------------------------------------------------------------------- */
struct node {
    int value;
    struct node *next;
};

NOINLINE struct node *list_push(struct node *head, int value)
{
    struct node *n = malloc(sizeof *n);
    n->value = value;
    n->next = head;
    return n;
}

NOINLINE long list_sum(const struct node *p)
{
    long s = 0;
    for (; p; p = p->next)
        s += p->value;
    return s;
}

/* ---- a binary search tree ---------------------------------------------------------------------------------------------------- */
struct tnode {
    int key;
    struct tnode *left, *right;
};

NOINLINE struct tnode *tree_insert(struct tnode *t, int key)
{
    if (!t) {
        t = calloc(1, sizeof *t);
        t->key = key;
    } else if (key < t->key)
        t->left = tree_insert(t->left, key);
    else
        t->right = tree_insert(t->right, key);
    return t;
}

NOINLINE int tree_depth(const struct tnode *t)
{
    if (!t)
        return 0;
    int l = tree_depth(t->left), r = tree_depth(t->right);
    return 1 + (l > r ? l : r);
}

/* ---- a chained hash table with a power-of-two bucket array ------------------------------------------------------------------- */
struct entry {
    struct entry *next;
    uint32_t key;
    uint32_t value;
};

struct table {
    struct entry **bucket;
    uint32_t mask;
    uint32_t count;
};

NOINLINE void table_put(struct table *t, uint32_t key, uint32_t value)
{
    struct entry **b = &t->bucket[(key * 2654435761u) & t->mask];
    struct entry *e = malloc(sizeof *e);
    e->next = *b;
    e->key = key;
    e->value = value;
    *b = e;
    t->count++;
}

NOINLINE struct entry *table_find(const struct table *t, uint32_t key)
{
    for (struct entry *e = t->bucket[(key * 2654435761u) & t->mask]; e; e = e->next)
        if (e->key == key)
            return e;
    return NULL;
}

/* ---- a growable array -------------------------------------------------------------------------------------------------------- */
struct vec {
    int *data;
    uint32_t len, cap;
};

NOINLINE void vec_push(struct vec *v, int x)
{
    if (v->len == v->cap) {
        v->cap = v->cap ? v->cap * 2 : 4;
        v->data = realloc(v->data, v->cap * sizeof(int));
    }
    v->data[v->len++] = x;
}

/* ---- a ring buffer ----------------------------------------------------------------------------------------------------------- */
struct ring {
    uint8_t buf[8];
    uint32_t head, count;
};

NOINLINE int ring_put(struct ring *r, uint8_t b)
{
    if (r->count == 8)
        return 0;
    r->buf[(r->head + r->count) & 7] = b;
    r->count++;
    return 1;
}

NOINLINE int ring_get(struct ring *r)
{
    if (r->count == 0)
        return -1;
    int b = r->buf[r->head];
    r->head = (r->head + 1) & 7;
    r->count--;
    return b;
}

/* ---- a tagged union ---------------------------------------------------------------------------------------------------------- */
enum { SHAPE_CIRCLE = 1, SHAPE_RECT = 2, SHAPE_SEGMENT = 3 };

struct shape {
    int tag;
    union {
        struct { double r; } circle;
        struct { double w, h; } rect;
        struct { int x0, y0, x1, y1; } segment;
    } u;
};

NOINLINE double shape_measure(const struct shape *s)
{
    switch (s->tag) {
    case SHAPE_CIRCLE:
        return 3.14159 * s->u.circle.r * s->u.circle.r;
    case SHAPE_RECT:
        return s->u.rect.w * s->u.rect.h;
    case SHAPE_SEGMENT: {
        int dx = s->u.segment.x1 - s->u.segment.x0, dy = s->u.segment.y1 - s->u.segment.y0;
        return (dx < 0 ? -dx : dx) + (dy < 0 ? -dy : dy);
    }
    default:
        return -1;
    }
}

int main(void)
{
    struct item items[3] = {{1, 7, 3, "bolt", 0.25}, {2, 7, 10, "nut", 0.1}, {3, 9, 2, "washer", 0.05}};
    double price[3] = {0.25, 0.1, 0.05};
    uint16_t qty[3] = {3, 10, 2};
    printf("total_value   %.2f\n", total_value(items, 3));
    printf("total_columns %.2f\n", total_columns(price, qty, 3));

    struct node *list = NULL;
    for (int i = 1; i <= 4; i++)
        list = list_push(list, i * 10);
    printf("list_sum      %ld\n", list_sum(list));

    struct tnode *tree = NULL;
    int keys[] = {50, 30, 70, 20, 40, 60, 80, 10};
    for (int i = 0; i < 8; i++)
        tree = tree_insert(tree, keys[i]);
    printf("tree_depth    %d\n", tree_depth(tree));

    struct table t = {calloc(8, sizeof(struct entry *)), 7, 0};
    for (uint32_t k = 100; k < 110; k++)
        table_put(&t, k, k * 2);
    printf("table_find    %u\n", table_find(&t, 104)->value);

    struct vec v = {0};
    for (int i = 0; i < 9; i++)
        vec_push(&v, i * i);
    printf("vec           len %u cap %u\n", v.len, v.cap);

    struct ring r = {{0}, 0, 0};
    for (int i = 0; i < 10; i++)
        ring_put(&r, 'a' + i);
    printf("ring_get      %c%c\n", ring_get(&r), ring_get(&r));

    struct shape shapes[3] = {{SHAPE_CIRCLE, {.circle = {2.0}}}, {SHAPE_RECT, {.rect = {3.0, 4.0}}},
                              {SHAPE_SEGMENT, {.segment = {1, 2, 4, -2}}}};
    double sum = 0;
    for (int i = 0; i < 3; i++)
        sum += shape_measure(&shapes[i]);
    printf("shape_measure %.2f\n", sum);
    return 0;
}
