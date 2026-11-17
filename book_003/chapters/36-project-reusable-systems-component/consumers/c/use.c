/* A C program using libztimer through include/ztimer.h only: it knows nothing of Zig. */
#include <stdio.h>
#include <stdlib.h>
#include "ztimer.h"

static void fire_all(ztimer *t, uint64_t now) {
    void *user;
    printf("at t=%llu fired:", (unsigned long long)now);
    int any = 0;
    while (ztimer_pop_expired(t, now, &user, NULL) == ZTIMER_OK) {
        printf(" %s", (const char *)user);
        any = 1;
    }
    printf("%s\n", any ? "" : " nothing");
}

int main(void) {
    if ((ztimer_abi_version() >> 16) != ZTIMER_ABI_MAJOR) {
        fprintf(stderr, "libztimer has another major version\n");
        return 2;
    }
    printf("library ABI %u.%u, handle is %zu bytes\n", ztimer_abi_version() >> 16, ztimer_abi_version() & 0xFFFF, sizeof(ztimer_handle));

    uint32_t cap = 8;
    void *mem = malloc(ztimer_memory_size(cap)); /* the caller owns the memory: malloc, a static array, a stack buffer, a shared mapping */
    ztimer *t = ztimer_init(mem, ztimer_memory_size(cap), cap);
    if (!t) return 1;

    ztimer_handle heartbeat;
    ztimer_add(t, 500, "connect-timeout", NULL);
    ztimer_add(t, 200, "retry-1", NULL);
    ztimer_add(t, 1000, "heartbeat", &heartbeat);
    ztimer_add(t, 200, "retry-2", NULL);
    printf("scheduled 4 timers, %u waiting\n", ztimer_count(t));

    uint64_t next;
    ztimer_next_deadline(t, &next);
    printf("next deadline: %llu\n", (unsigned long long)next);

    printf("cancel heartbeat: %s\n", ztimer_strerror(ztimer_cancel(t, heartbeat)));
    printf("cancel it again: %s\n", ztimer_strerror(ztimer_cancel(t, heartbeat)));

    fire_all(t, 100);
    fire_all(t, 250);
    fire_all(t, 600);
    printf("%u waiting; next deadline: %s\n", ztimer_count(t), ztimer_strerror(ztimer_next_deadline(t, &next)));

    free(mem);
    return 0;
}
