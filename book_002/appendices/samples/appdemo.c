/* appdemo.c: the one small program the reference appendices (C to L) use for their checked examples.
 * Everything here is written for this book; one function per compiler pattern. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stddef.h>

struct node { int key; struct node *next; };                     /* 16 bytes: 4 + 4 padding + 8 */
struct rec { char tag; int count; double weight; char name[6]; };  /* padding after tag and at the end */
struct vec { int *data; unsigned len, cap; };                    /* a growable array */
struct ops { int (*apply)(int); const char *label; };            /* function pointers in a table */

__attribute__((noinline)) int mul5(int x) { return x * 5; }                 /* lea */
__attribute__((noinline)) unsigned div10(unsigned x) { return x / 10; }    /* multiply by a magic number */
__attribute__((noinline)) int absval(int x) { return x < 0 ? -x : x; }     /* branch-free */
__attribute__((noinline)) int classify(int x) {                             /* dense switch: jump table */
    switch (x) {
    case 0: return 10;
    case 1: return 21;
    case 2: return 32;
    case 3: return 43;
    case 4: return 54;
    case 5: return 65;
    default: return -1;
    }
}
__attribute__((noinline)) struct node *push(struct node *head, int key) {  /* malloc + list link */
    struct node *n = malloc(sizeof *n);
    n->key = key;
    n->next = head;
    return n;
}
__attribute__((noinline)) int sum(const struct node *n) {                  /* pointer-chasing loop */
    int s = 0;
    for (; n; n = n->next) s += n->key;
    return s;
}
__attribute__((noinline)) void vec_push(struct vec *v, int x) {            /* grow-and-append */
    if (v->len == v->cap) {
        v->cap = v->cap ? v->cap * 2 : 4;
        v->data = realloc(v->data, v->cap * sizeof *v->data);
    }
    v->data[v->len++] = x;
}
static int twice(int x) { return 2 * x; }
static int neg(int x) { return -x; }
static const struct ops table[2] = { { twice, "twice" }, { neg, "neg" } };

int main(int argc, char **argv) {
    if (argc > 1 && strcmp(argv[1], "layout") == 0) {
        printf("node %zu key@%zu next@%zu\n", sizeof(struct node), offsetof(struct node, key), offsetof(struct node, next));
        printf("rec %zu tag@%zu count@%zu weight@%zu name@%zu\n", sizeof(struct rec), offsetof(struct rec, tag),
               offsetof(struct rec, count), offsetof(struct rec, weight), offsetof(struct rec, name));
        printf("vec %zu data@%zu len@%zu cap@%zu\n", sizeof(struct vec), offsetof(struct vec, data),
               offsetof(struct vec, len), offsetof(struct vec, cap));
        printf("ops %zu apply@%zu label@%zu\n", sizeof(struct ops), offsetof(struct ops, apply), offsetof(struct ops, label));
        printf("long %zu pointer %zu int %zu\n", sizeof(long), sizeof(void *), sizeof(int));
        return 0;
    }
    struct node *head = NULL;
    struct vec v = { 0 };
    for (int i = 1; i <= argc + 3; i++) { head = push(head, mul5(i)); vec_push(&v, absval(-i)); }
    printf("%d %d %u %d\n", sum(head), classify(argc), div10(12345u), table[argc & 1].apply((int)v.len));
    return 0;
}
