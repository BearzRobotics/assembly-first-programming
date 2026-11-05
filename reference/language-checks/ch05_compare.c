#include <stdio.h>
int main(void) {
    int a = -1; unsigned int b = 1;
    printf("a < b  (int -1 against unsigned 1) = %d\n", a < b);
    printf("a < (int)b                         = %d\n", a < (int)b);
    return 0;
}
