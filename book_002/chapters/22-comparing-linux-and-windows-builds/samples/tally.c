/* tally.c - the challenge program of Chapter 22 (answer key): reads standard input to the end and reports how many bytes it got and
   their sum. Nothing in the source mentions a platform. */
#include <stdio.h>

int main(void) {
    unsigned char buf[4096];
    size_t n = fread(buf, 1, sizeof buf, stdin);
    unsigned sum = 0;
    for (size_t i = 0; i < n; i++) sum += buf[i];
    printf("%zu bytes, sum %u\n", n, sum);
    return 0;
}
