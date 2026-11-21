/* plain.c - the same program as flat.c written the ordinary way. It is the answer key for the obfuscated version (section 27.6). */
#include <stdio.h>
#include <stdlib.h>

/* score: 3 points for every digit, 1 for every letter; stops at the first other character; the result is capped at 100 */
int score(const char *s) {
    int total = 0;
    for (int i = 0; s[i]; i++) {
        char c = s[i];
        if (c >= '0' && c <= '9') total += 3;
        else if ((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')) total += 1;
        else break;
        if (total > 100) total = 100;
    }
    return total;
}

int main(int argc, char **argv) {
    if (argc < 2) { puts("usage: plain TEXT"); return 2; }
    printf("score %d\n", score(argv[1]));
    return 0;
}
