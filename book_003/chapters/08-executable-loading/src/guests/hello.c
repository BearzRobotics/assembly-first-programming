/* The same program built as C against glibc: the "legacy implementation" the loader must also handle (statically and dynamically). */
#include <stdio.h>
#include <stdlib.h>

int main(int argc, char **argv) {
    printf("hello from glibc; %d argument(s), malloc says %s\n", argc - 1, malloc(100) ? "yes" : "no");
    return 0;
}
