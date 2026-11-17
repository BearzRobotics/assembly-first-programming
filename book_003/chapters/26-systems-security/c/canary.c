/* A deliberate mistake, for study: the name is copied into a 16-byte buffer without looking at its length. */
#include <stdio.h>
#include <string.h>

static void greet(const char *name) {
    char buf[16];
    strcpy(buf, name);
    printf("hello, %s\n", buf);
}

int main(int argc, char **argv) {
    greet(argc > 1 ? argv[1] : "world");
    puts("returned normally");
    return 0;
}
