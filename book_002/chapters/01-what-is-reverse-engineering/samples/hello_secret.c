/* hello_secret.c - Chapter 1's first sample: a door that opens for one passphrase.
 * The reader gets only the binary; this source is the answer key and is revealed at the end of the chapter. */
#include <stdio.h>
#include <string.h>

int main(int argc, char **argv) {
    if (argc != 2) {
        puts("usage: hello-secret PASSPHRASE");
        return 2;
    }
    if (strcmp(argv[1], "open-sesame") == 0) {
        puts("The door opens.");
        return 0;
    }
    puts("The door stays shut.");
    return 1;
}
