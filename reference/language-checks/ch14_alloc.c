// Chapter 14: which system call does malloc use? A small block, then a big one, with markers for strace.
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>
int main(void) {
    char *small, *big;
    puts("");                                  // get stdout's own buffer allocated first
    write(2, "== malloc(100)\n", 15);
    small = malloc(100);
    write(2, "== malloc(1 MiB)\n", 17);
    big = malloc(1 << 20);
    write(2, "== free(1 MiB)\n", 15);
    free(big);
    write(2, "== free(100)\n", 13);
    free(small);
    write(2, "== done\n", 8);
    return 0;
}
