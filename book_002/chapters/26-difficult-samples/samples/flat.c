/* flat.c - plain.c after two obfuscations done by hand (the same things tools do automatically):
   control-flow flattening (the function's blocks sit in one switch inside one loop, and a state variable chooses the next block),
   an opaque predicate (a condition that is always true but looks as if it depended on the input), and encoded strings.
   Same behaviour as plain.c on every input. Compile with -O0: the optimizer would undo part of this (section 26.6). */
#include <stdio.h>
#include <stdlib.h>

enum { S_INIT, S_TEST, S_BODY, S_DIGIT, S_NOTDIGIT, S_LETTER, S_CAP, S_NEXT, S_DONE, S_JUNK };

int score(const char *s) {
    int total = 0, i = 0, state = S_INIT;
    char c = 0;
    for (;;) {
        switch (state) {
        case S_INIT:  state = S_TEST; break;
        case S_TEST:  state = s[i] ? S_BODY : S_DONE; break;
        case S_BODY:  c = s[i];
                      /* opaque predicate: x * (x + 1) is always even, so this always takes the first branch */
                      state = ((c * (c + 1)) % 2 == 0) ? ((c >= '0' && c <= '9') ? S_DIGIT : S_NOTDIGIT) : S_JUNK;
                      break;
        case S_DIGIT: total += 3; state = S_CAP; break;
        case S_NOTDIGIT: state = ((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')) ? S_LETTER : S_DONE; break;
        case S_LETTER: total += 1; state = S_CAP; break;
        case S_CAP:   if (total > 100) total = 100; state = S_NEXT; break;
        case S_NEXT:  i++; state = S_TEST; break;
        case S_JUNK:  total = total * 7 + 1; state = S_DONE; break;       /* never executed */
        case S_DONE:  return total;
        }
    }
}

/* the strings of the program, XORed byte by byte with a rolling key (key starts at 0x37 and grows by 0x11 for every byte) */
static const unsigned char usage_enc[] = { 0x42, 0x3b, 0x38, 0x0d, 0x1e, 0xb6, 0xbd, 0xc8, 0xd3, 0xb1, 0x95, 0xd2, 0x57, 0x51, 0x7d, 0x62 };
static const unsigned char fmt_enc[]   = { 0x44, 0x2b, 0x36, 0x18, 0x1e, 0xac, 0xb8, 0xca, 0xb5 };

static void unmask(const unsigned char *src, int n, char *dst) {
    unsigned char key = 0x37;
    for (int i = 0; i < n; i++) { dst[i] = (char)(src[i] ^ key); key = (unsigned char)(key + 0x11); }
    dst[n] = 0;
}

int main(int argc, char **argv) {
    char usage[32], fmt[32];
    unmask(usage_enc, sizeof usage_enc, usage);
    unmask(fmt_enc, sizeof fmt_enc, fmt);
    if (argc < 2) { puts(usage); return 2; }
    printf(fmt, score(argv[1]));
    return 0;
}
