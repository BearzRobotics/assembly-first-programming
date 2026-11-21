/* vault.c - the independent challenge of Chapter 6. Run: vault KEY. The reader works from the stripped binary and has to
 * discover what makes a key valid; this source is the answer key. */
#include <stdio.h>
#include <string.h>

__attribute__((noinline)) static int check_key(const char *k)
{
    if (strlen(k) != 8)
        return 0;
    if (k[0] != 'K')
        return 0;
    unsigned sum = 0;
    for (int i = 0; i < 8; i++)
        sum += (unsigned char)k[i];
    if (sum % 7 != 3)
        return 0;
    if ((k[1] ^ k[6]) != 0x1f)
        return 0;
    return 1;
}

int main(int argc, char **argv)
{
    if (argc != 2) {
        puts("usage: vault KEY");
        return 2;
    }
    if (check_key(argv[1])) {
        puts("Access granted");
        return 0;
    }
    puts("Access denied");
    return 1;
}
