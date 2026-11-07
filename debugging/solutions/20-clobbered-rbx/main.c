/* main.c: report, for three limits, how many scores are above each. */
#include <stdio.h>
#include <stddef.h>

size_t count_above(const int *values, size_t count, int limit);

int main(void) {
    int scores[] = {14, 9, 17, 3, 12, 18, 8};
    size_t n = sizeof scores / sizeof scores[0];
    for (int limit = 5; limit <= 15; limit += 5)
        printf("scores above %2d: %zu\n", limit, count_above(scores, n, limit));
    return 0;
}
