/* ref.c - a different small program, built against the same C library as keycheck, used only to *name* library functions (section 27.3). */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
int main(int argc, char **argv) {
    char *p = malloc(32);
    strcpy(p, "hello");
    puts(p);
    if (argc > 1 && !strcmp(argv[1], "x")) printf("%d\n", argc);
    free(p);
    return 0;
}
