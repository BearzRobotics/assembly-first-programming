/* funcs.c - the lab program of Chapter 4: a handful of small functions, each showing one pattern the compiler produces.
 * Every function is marked noinline so that it stays a function at every optimization level. */
#include <stdio.h>

#define NOINLINE __attribute__((noinline))

/* a loop that adds 1..n */
NOINLINE int sum_to(int n) {
    int s = 0;
    for (int i = 1; i <= n; i++)
        s += i;
    return s;
}

/* the largest of three: compare and branch (or compare and cmov when optimized) */
NOINLINE int max3(int a, int b, int c) {
    int m = a;
    if (b > m)
        m = b;
    if (c > m)
        m = c;
    return m;
}

/* a three-way decision: -1, 0 or 1 */
NOINLINE int classify(int x) {
    if (x < 0)
        return -1;
    else if (x == 0)
        return 0;
    return 1;
}

/* arithmetic the compiler does with lea and shifts instead of imul */
NOINLINE int scale(int x) {
    return x * 10 + 7;
}

/* a dense switch: the compiler builds a jump table */
NOINLINE const char *day_name(int d) {
    switch (d) {
    case 0: return "Mon";
    case 1: return "Tue";
    case 2: return "Wed";
    case 3: return "Thu";
    case 4: return "Fri";
    case 5: return "Sat";
    case 6: return "Sun";
    default: return "???";
    }
}

/* a loop over a string, with a char argument and a pointer */
NOINLINE int count_char(const char *s, char c) {
    int n = 0;
    while (*s) {
        if (*s == c)
            n++;
        s++;
    }
    return n;
}

int main(int argc, char **argv) {
    (void)argv;
    printf("sum_to(10) = %d\n", sum_to(10));
    printf("max3(4, 9, 2) = %d\n", max3(4, 9, 2));
    printf("classify(-5) = %d\n", classify(-5));
    printf("scale(6) = %d\n", scale(6));
    printf("day_name(2) = %s\n", day_name(2));
    printf("count_char(\"banana\", 'a') = %d\n", count_char("banana", 'a'));
    return argc - 1;
}
