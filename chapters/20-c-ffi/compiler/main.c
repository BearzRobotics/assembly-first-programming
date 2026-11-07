/* main.c: a small driver, so each compiled variant of sum.c can be run and compared. */
#include <stdio.h>
long sum_ints(const int *values, unsigned long count);
int clamp(int x, int low, int high);
int main(void) {
    int v[] = {14, 9, 17, 3, 12, 18, 8, -5};
    printf("%ld %d %d %d\n", sum_ints(v, 8), clamp(25, 3, 18), clamp(-4, 3, 18), clamp(10, 3, 18));
    return 0;
}
