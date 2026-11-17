/* old_caller.c - a C program written against libtally 1.0.0. Why C: the point of this file is what a compiled C caller assumes
 * about a structure, which only a C compiler can show. Its 24-byte struct tally_counts is copied from the 1.0.0 header. */
#include <stdint.h>
#include <stdio.h>
#include <string.h>

struct tally_counts { uint64_t lines, words, bytes; };               /* the 1.0.0 layout: 24 bytes */
int tally_count(const unsigned char *data, size_t len, struct tally_counts *out);

int main(void) {
    struct { struct tally_counts c; uint64_t canary; } f = { {0, 0, 0}, 0xC0FFEEULL };   /* the canary sits right behind the struct */
    const char *text = "one two\nthree\n";
    tally_count((const unsigned char *)text, strlen(text), &f.c);
    printf("lines %llu words %llu bytes %llu\n", (unsigned long long)f.c.lines, (unsigned long long)f.c.words, (unsigned long long)f.c.bytes);
    printf("canary %s\n", f.canary == 0xC0FFEEULL ? "intact" : "overwritten");
    return 0;
}
