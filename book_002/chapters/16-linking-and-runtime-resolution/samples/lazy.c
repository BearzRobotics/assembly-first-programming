/* lazy.c: calls puts twice and strlen once, so the lazy binding of puts can be watched. */
#include <stdio.h>
#include <string.h>

int main(void) {
    puts("first");
    puts("second");
    return (int)strlen("abc");
}
