/* bits.c - the sample of section 6.11: two small functions the decompiler describes in a misleading way.
 * float_bits returns the bit pattern of a float (the bits, not the value converted to an integer);
 * sign_of_byte says whether a char is negative. */
#include <stdio.h>
#include <string.h>

__attribute__((noinline)) unsigned float_bits(float f)
{
    unsigned u;
    memcpy(&u, &f, sizeof u);
    return u;
}

__attribute__((noinline)) int sign_of_byte(const char *p)
{
    return p[0] < 0;
}

int main(int argc, char **argv)
{
    (void)argc;
    printf("%08x %d\n", float_bits(1.5f), sign_of_byte(argv[0]));
    return 0;
}
