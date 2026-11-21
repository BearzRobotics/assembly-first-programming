/* wcount.c - the portable core of wcount (Chapter 23): counts lines, words and bytes of a file and prints a checksum.
   wcount [-b] FILE      -b writes the report with binary stdout (plat_binary_stdout) */
#include <stdio.h>
#include <string.h>
#include "plat.h"

#define CAP 65536

struct stats { long lines, words, bytes; unsigned sum; };

/* count lines (newline characters), words (runs of non-blank bytes) and bytes; sum is the FNV-1a hash of the bytes */
void count_text(const char *buf, long n, struct stats *s) {
    int in_word = 0;
    unsigned h = 2166136261u;
    s->lines = s->words = 0;
    for (long i = 0; i < n; i++) {
        unsigned char c = (unsigned char)buf[i];
        if (c == '\n') s->lines++;
        if (c == ' ' || c == '\n' || c == '\t' || c == '\r') in_word = 0;
        else if (!in_word) { in_word = 1; s->words++; }
        h = (h ^ c) * 16777619u;
    }
    s->bytes = n;
    s->sum = h;
}

int main(int argc, char **argv) {
    static char buf[CAP];
    int binary = argc > 2 && strcmp(argv[1], "-b") == 0;
    if (argc < 2) { fprintf(stderr, "usage: wcount [-b] FILE\n"); return 2; }
    const char *path = argv[binary ? 2 : 1];
    long n = plat_read_file(path, buf, CAP);
    if (n < 0) { fprintf(stderr, "wcount: cannot read %s\n", path); return 1; }
    struct stats s;
    count_text(buf, n, &s);
    if (binary) plat_binary_stdout();
    printf("wcount (%s): %ld lines, %ld words, %ld bytes, sum %08x\n", plat_name(), s.lines, s.words, s.bytes, s.sum);
    return 0;
}
