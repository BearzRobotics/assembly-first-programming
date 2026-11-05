#include <stdio.h>
#include <limits.h>
int main(int argc, char **argv) {
    int x = INT_MAX;
    x += argc;                       /* argc is 1: so this is INT_MAX + 1, known only at run time */
    printf("INT_MAX + 1 = %d\n", x);
    return 0;
}
