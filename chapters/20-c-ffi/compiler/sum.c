/* sum.c: the function of mathlib.asm, written in C, to see what a compiler makes of it. */
long sum_ints(const int *values, unsigned long count) {
    long total = 0;
    for (unsigned long i = 0; i < count; i++)
        total += values[i];
    return total;
}

int clamp(int x, int low, int high) {
    if (x < low) return low;
    if (x > high) return high;
    return x;
}
