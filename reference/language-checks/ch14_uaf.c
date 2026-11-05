// Chapter 14: use after free. Plain build: it "works" (the memory is still mapped). With AddressSanitizer: caught.
#include <stdio.h>
#include <stdlib.h>
int main(void) {
    int *p = malloc(4 * sizeof *p);
    p[0] = 42;
    free(p);
    printf("read after free: %d\n", p[0]);
    return 0;
}
