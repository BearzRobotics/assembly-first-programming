/* mystery.c - the independent challenge of Chapter 4. The reader gets only the stripped binary; this is the answer key.
 *
 *   ./mystery a N        prints f_a(N)
 *   ./mystery b A B      prints f_b(A, B)
 *   ./mystery c TEXT     prints f_c(TEXT)
 *   ./mystery d N        prints f_d(N)
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define NOINLINE __attribute__((noinline))

/* the number of 1 bits (Kernighan's loop: each pass clears the lowest set bit) */
NOINLINE unsigned f_a(unsigned x) {
    unsigned n = 0;
    while (x) {
        x &= x - 1;
        n++;
    }
    return n;
}

/* the greatest common divisor (Euclid) */
NOINLINE int f_b(int a, int b) {
    while (b != 0) {
        int t = a % b;
        a = b;
        b = t;
    }
    return a;
}

/* a string hash: h = h * 31 + byte, starting from 7 */
NOINLINE unsigned f_c(const unsigned char *s, int n) {
    unsigned h = 7;
    for (int i = 0; i < n; i++)
        h = h * 31 + s[i];
    return h;
}

/* the absolute value, limited to 100 */
NOINLINE int f_d(int x) {
    if (x < 0)
        x = -x;
    if (x > 100)
        x = 100;
    return x;
}

int main(int argc, char **argv) {
    if (argc < 3) {
        fprintf(stderr, "usage: mystery a N | b A B | c TEXT | d N\n");
        return 2;
    }
    switch (argv[1][0]) {
    case 'a': printf("%u\n", f_a((unsigned)strtoul(argv[2], NULL, 10))); return 0;
    case 'b':
        if (argc < 4) return 2;
        printf("%d\n", f_b(atoi(argv[2]), atoi(argv[3])));
        return 0;
    case 'c': printf("%u\n", f_c((const unsigned char *)argv[2], (int)strlen(argv[2]))); return 0;
    case 'd': printf("%d\n", f_d(atoi(argv[2]))); return 0;
    }
    return 2;
}
