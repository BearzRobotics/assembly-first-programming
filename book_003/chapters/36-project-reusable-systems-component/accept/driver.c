/* driver.c - a command interpreter over the C interface of ztimer.h, for the acceptance test.  It reads commands on standard
 * input and prints one line per command; accept.py runs the same commands through a model of the specification and compares.
 * Any library that has this header's interface can be tested with it. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "ztimer.h"

static void need(int got, int want) {
    if (got != want) exit(3);
}

static ztimer_handle handles[100000]; /* every handle that ztimer_add gave, in order: commands refer to them by number */
static unsigned nhandles;

int main(void) {
    ztimer *t = NULL;
    void *mem = NULL;
    char cmd[16];
    while (scanf("%15s", cmd) == 1) {
        if (!strcmp(cmd, "init")) {
            unsigned cap;
            need(scanf("%u", &cap), 1);
            free(mem);
            mem = malloc(ztimer_memory_size(cap));
            t = ztimer_init(mem, ztimer_memory_size(cap), cap);
            nhandles = 0;
            puts(t ? "ok" : "fail");
        } else if (!strcmp(cmd, "add")) {
            unsigned long long deadline;
            unsigned long user;
            need(scanf("%llu %lu", &deadline, &user), 2);
            ztimer_handle h;
            int r = ztimer_add(t, deadline, (void *)(uintptr_t)user, &h);
            if (r == ZTIMER_OK) {
                handles[nhandles] = h;
                printf("add ok %u\n", nhandles++);
            } else {
                printf("add %s\n", r == ZTIMER_ERR_FULL ? "full" : "error");
            }
        } else if (!strcmp(cmd, "addn")) { /* the same, without asking for the handle */
            unsigned long long deadline;
            unsigned long user;
            need(scanf("%llu %lu", &deadline, &user), 2);
            int r = ztimer_add(t, deadline, (void *)(uintptr_t)user, NULL);
            printf("addn %s\n", r == ZTIMER_OK ? "ok" : r == ZTIMER_ERR_FULL ? "full" : "error");
        } else if (!strcmp(cmd, "cancel")) {
            unsigned k;
            need(scanf("%u", &k), 1);
            int r = ztimer_cancel(t, handles[k]);
            puts(r == ZTIMER_OK ? "cancel ok" : r == ZTIMER_ERR_STALE ? "cancel stale" : "cancel error");
        } else if (!strcmp(cmd, "pop")) {
            unsigned long long now;
            need(scanf("%llu", &now), 1);
            void *user;
            int r = ztimer_pop_expired(t, now, &user, NULL);
            if (r == ZTIMER_OK) printf("pop %lu\n", (unsigned long)(uintptr_t)user); else puts("pop none");
        } else if (!strcmp(cmd, "drain")) {
            unsigned long long now;
            need(scanf("%llu", &now), 1);
            void *user;
            printf("drain");
            while (ztimer_pop_expired(t, now, &user, NULL) == ZTIMER_OK) printf(" %lu", (unsigned long)(uintptr_t)user);
            printf("\n");
        } else if (!strcmp(cmd, "next")) {
            uint64_t d;
            if (ztimer_next_deadline(t, &d) == ZTIMER_OK) printf("next %llu\n", (unsigned long long)d); else puts("next none");
        } else if (!strcmp(cmd, "count")) {
            printf("count %u\n", ztimer_count(t));
        } else {
            printf("unknown command %s\n", cmd);
            return 2;
        }
    }
    free(mem);
    return 0;
}
