#include <stdio.h>
#include <limits.h>
int f(int x) { return x + 1 > x; }          /* "is x+1 bigger than x?" */
int main(void) {
    unsigned char u = 0xF0; signed char s = (signed char)0xF0;
    printf("0xF0 as unsigned char = %d, as signed char = %d\n", u, s);
    unsigned int m = UINT_MAX; printf("UINT_MAX + 1 = %u  (defined: wraps)\n", m + 1u);
    printf("f(INT_MAX) = %d\n", f(INT_MAX));
    return 0;
}
