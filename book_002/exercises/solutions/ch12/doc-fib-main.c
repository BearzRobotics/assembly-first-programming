/* doc-fib-main.c - the driver of the Chapter 12 documentation exercise: prints fib(10) from the assembly implementation linked with it. */
#include <stdio.h>
long fib(long n);
int main(void) { printf("fib(10) = %ld\n", fib(10)); return 0; }
