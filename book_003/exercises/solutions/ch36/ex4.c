/* Exercise 4: how much memory does a set of timers need? */
#include <stdio.h>
#include "ztimer.h"

int main(void) {
    const unsigned caps[] = {1, 8, 9, 1000};
    for (int i = 0; i < 4; i++)
        printf("capacity %u: %zu bytes\n", caps[i], ztimer_memory_size(caps[i]));
    return 0;
}
