// Chapter 15: C has no list type, but glibc ships the BSD <sys/queue.h> macros: an intrusive singly linked tail queue.
#include <stdio.h>
#include <stdlib.h>
#include <sys/queue.h>
struct item { int value; STAILQ_ENTRY(item) link; };
STAILQ_HEAD(items, item);
int main(void) {
    struct items q = STAILQ_HEAD_INITIALIZER(q);
    for (int i = 1; i <= 3; i++) {
        struct item *it = malloc(sizeof *it);
        it->value = i * 10;
        STAILQ_INSERT_TAIL(&q, it, link);
    }
    printf("C STAILQ (sys/queue.h), front to back:");
    struct item *p;
    STAILQ_FOREACH(p, &q, link) printf(" %d", p->value);
    printf("   (sizeof(struct item) = %zu: the link is a field of the item)\n", sizeof(struct item));
    while (!STAILQ_EMPTY(&q)) { p = STAILQ_FIRST(&q); STAILQ_REMOVE_HEAD(&q, link); free(p); }
    return 0;
}
