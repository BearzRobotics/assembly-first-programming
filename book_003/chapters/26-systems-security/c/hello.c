/* A small program that copies strings, so that the compiler has something to protect:
   the length of the argument is trusted. */
#include <stdio.h>
#include <string.h>

int main(int argc, char **argv) {
    char buf[32] = "hello";
    if (argc > 1) {
        size_t n = strlen(argv[1]);
        memcpy(buf, argv[1], n + 1);
    }
    puts(buf);
    return 0;
}
