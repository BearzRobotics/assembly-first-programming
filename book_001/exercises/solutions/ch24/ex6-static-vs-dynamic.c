/* Chapter 24, exercise 6.   gcc -o dyn ex6-static-vs-dynamic.c   and   gcc -static -o sta ex6-static-vs-dynamic.c
 * Compare: ls -l dyn sta ; readelf -h dyn sta | grep "section headers" ; ldd dyn ; ldd sta           */
#include <stdio.h>
int main(void) {
    puts("hello");
    return 7;
}
