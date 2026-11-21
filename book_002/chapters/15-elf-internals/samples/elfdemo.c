/* elfdemo: the program Chapter 15 takes apart. It uses one function and one variable of libgreet. */
#include <stdio.h>
#include <string.h>

extern int greet(const char *name);
extern int greet_count;
extern const char *greet_banner;

int table[4] = {10, 20, 30, 40};     /* initialized data: .data */
const char motd[] = "elf demo";      /* constant data: .rodata */
char scratch[256];                   /* zero-initialized data: .bss */
int *tp = &table[2];                 /* data that holds an address: needs a relocation in a PIE */

static int square(int x) { return x * x; }
int cube(int x) { return x * square(x); }

int main(void) {
    strcpy(scratch, motd);
    printf("%s: %s, cube(3) = %d, *tp = %d\n", scratch, greet_banner, cube(3), *tp);
    int n = greet("reader");
    printf("greet returned %d, greet_count is %d\n", n, greet_count);
    return 0;
}
