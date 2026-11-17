/* Exercise 3: a handle that outlives its timer. */
#include <stdio.h>
#include <stdlib.h>
#include "ztimer.h"

int main(void) {
    ztimer *t = ztimer_init(malloc(ztimer_memory_size(1)), ztimer_memory_size(1), 1); /* room for ONE timer: every add reuses the slot */
    ztimer_handle h1, h2;
    ztimer_add(t, 10, NULL, &h1);
    printf("h1 = slot %u, generation %u\n", h1.index, h1.generation);
    printf("cancel h1: %s\n", ztimer_strerror(ztimer_cancel(t, h1)));
    ztimer_add(t, 20, NULL, &h2);
    printf("h2 = slot %u, generation %u\n", h2.index, h2.generation);
    printf("cancel h1 again: %s\n", ztimer_strerror(ztimer_cancel(t, h1)));
    printf("cancel h2: %s\n", ztimer_strerror(ztimer_cancel(t, h2)));
    return 0;
}
