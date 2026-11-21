/* challenge-solutions.c - Chapter 7, independent challenge: the three functions of challenge.c as recovered from the machine code.
 *   c1: a hash finalizer ("mixer"): x ^= x >> 16, multiply by 0x45d9f3b, x ^= x >> 16
 *   c2: the maximum of an array of ints (the loop starts at element 1; n >= 1)
 *   c3: the bits of x reversed *within its own length*: shift the lowest bit of x into the result until x is zero */
unsigned c1_sol(unsigned x)
{
    x = x ^ (x >> 16);
    x = x * 0x045d9f3bu;
    return x ^ (x >> 16);
}
int c2_sol(const int *a, int n)
{
    int best = a[0];
    for (int i = 1; i < n; i++)
        if (best < a[i])
            best = a[i];
    return best;
}
unsigned c3_sol(unsigned x)
{
    unsigned r = 0;
    for (; x; x >>= 1)
        r = r * 2 + (x & 1);
    return r;
}
