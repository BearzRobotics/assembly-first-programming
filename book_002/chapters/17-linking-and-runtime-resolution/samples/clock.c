/* clock.c: prints the time it gets from time(), and says what it did. */
#include <stdio.h>
#include <time.h>

int main(void) {
    time_t t = time(NULL);
    printf("year %d\n", 1970 + (int)(t / 31556952));
    return 0;
}
