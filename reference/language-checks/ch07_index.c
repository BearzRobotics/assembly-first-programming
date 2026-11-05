#include <stdio.h>
int main(void) {
    int a[4] = {10, 20, 30, 40};
    int i = 2;
    printf("a[2] = %d   *(a + 2) = %d   2[a] = %d\n", a[i], *(a + i), i[a]);
    return 0;
}
