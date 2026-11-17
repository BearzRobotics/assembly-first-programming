/* hello_vault.c - Chapter 1's independent challenge: the same kind of door, but the passphrase is not in the file
 * as text. It is stored XOR 0x2A and compared one byte at a time, so neither `strings` nor a trace of strcmp shows it. */
#include <stdio.h>
#include <string.h>

/* "lantern-42" with every byte XORed with 0x2A */
static const unsigned char locked[10] = { 0x46, 0x4b, 0x44, 0x5e, 0x4f, 0x58, 0x44, 0x07, 0x1e, 0x18 };

int main(int argc, char **argv) {
    if (argc != 2) {
        puts("usage: hello-vault PASSPHRASE");
        return 2;
    }
    size_t n = strlen(argv[1]);
    if (n != sizeof locked) {
        puts("The vault stays shut.");
        return 1;
    }
    for (size_t i = 0; i < n; i++) {
        if ((argv[1][i] ^ 0x2a) != locked[i]) {
            puts("The vault stays shut.");
            return 1;
        }
    }
    puts("The vault opens.");
    return 0;
}
