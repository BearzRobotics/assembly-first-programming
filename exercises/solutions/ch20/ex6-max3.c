/* ex6: test max3 (assembly) against the obvious C version on random inputs, including negative ones. */
#include <stdio.h>
#include <stdlib.h>
int max3(int a, int b, int c);
static int ref(int a, int b, int c) { int m = a > b ? a : b; return m > c ? m : c; }
int main(void) {
    srand(7);
    for (int i = 0; i < 100000; i++) {
        int a = rand() - RAND_MAX / 2, b = rand() - RAND_MAX / 2, c = rand() - RAND_MAX / 2;
        if (i % 3 == 0) { a = -a; c = -c; }
        if (max3(a, b, c) != ref(a, b, c)) { printf("FAIL %d %d %d\n", a, b, c); return 1; }
    }
    printf("max3 agrees with C on 100000 random triples\n");
    return 0;
}
