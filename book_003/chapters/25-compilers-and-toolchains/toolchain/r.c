#include <stdio.h>
#include <sys/random.h>

int main(void) {
    char b[4];
    long n = getrandom(b, sizeof b, 0);
    printf("%ld\n", n);
    return 0;
}
