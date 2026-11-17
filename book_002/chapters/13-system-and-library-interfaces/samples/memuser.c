/* memuser.c - small and large allocations, a direct mmap, and the frees. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>

int main(void) {
    char *small = malloc(100);          /* from the heap (brk) */
    char *big = malloc(1 << 20);        /* 1 MiB: above the mmap threshold, so a separate mapping */
    memset(small, 1, 100);
    memset(big, 2, 1 << 20);
    void *m = mmap(NULL, 8192, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
    printf("%d %d %d\n", small[99], big[(1 << 20) - 1], m != MAP_FAILED);
    munmap(m, 8192);
    free(big);
    free(small);
    return 0;
}
