// Chapter 18: what C's tools say about two classic bugs. Build:  gcc -g -fsanitize=address,undefined ch18_bugs.c
#include <assert.h>
#include <stdio.h>
#include <stdlib.h>
int main(int argc, char **argv) {
    int table[3] = {10, 20, 30};
    int which = argc > 1 ? atoi(argv[1]) : 0;
    if (which == 0) {
        assert(which != 0 && "an invariant that does not hold");
    } else if (which == 1) {
        volatile int i = 3;
        table[i] = 99;                       // one past the end: a stack buffer overflow
        printf("%d\n", table[i]);
    }
    return 0;
}
