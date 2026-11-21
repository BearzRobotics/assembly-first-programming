/* mystery_pipe.c - Chapter 10's independent challenge. Reads one line from standard input and prints it enciphered as
 * hexadecimal bytes. The reader gets only the stripped program (and a ciphertext) and must recover the transformation. */
#include <stdio.h>
#include <string.h>

static const unsigned char K[8] = { 0x5a, 0x11, 0xc3, 0x7e, 0x08, 0xf2, 0x39, 0xa4 };

__attribute__((noinline)) static unsigned char rotl8(unsigned char v, unsigned n)
{
    return (unsigned char)((v << n) | (v >> (8 - n)));
}

__attribute__((noinline)) static unsigned char step(unsigned char c, size_t i)
{
    return rotl8(c ^ K[i % 8], (unsigned)(i % 3) + 1);
}

int main(void)
{
    char line[256];
    if (fgets(line, sizeof line, stdin) == NULL)
        return 1;
    size_t n = strcspn(line, "\n");
    for (size_t i = 0; i < n; i++)
        printf("%02x", step((unsigned char)line[i], i));
    putchar('\n');
    return 0;
}
