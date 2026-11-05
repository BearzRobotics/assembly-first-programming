#include <stdio.h>
#include <stdlib.h>
int main(void) { printf("arc4random_uniform(6) = %u (declared in stdlib.h in this glibc)\n", arc4random_uniform(6)); return 0; }
