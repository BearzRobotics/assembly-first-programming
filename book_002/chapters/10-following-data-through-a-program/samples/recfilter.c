/* recfilter.c - Chapter 10 lab: a small input-processing pipeline.
 *
 * Reads records from standard input, one per line:   NAME QTY CODE      (for example:  bolt 7 ff)
 *   NAME  a word, copied (in upper case, at most 15 characters) into a 16-byte buffer
 *   QTY   a decimal number from 1 to 99
 *   CODE  a hexadecimal number, not zero
 * Prints   OK NAME PRICE CHECKSUM   for a good record, or   REJECT reason   for a bad one.
 * The exit status is the number of rejected records.
 *
 * Each step is its own function (noinline), so that the data can be followed from one to the next. */
#include <stdio.h>
#include <string.h>

struct rec {
    char     name[16];
    int      qty;
    unsigned code;
};

/* decimal digits -> number; returns 0 if the text is not all digits (or empty) */
__attribute__((noinline)) static int parse_qty(const char *s, int *out)
{
    int v = 0;
    if (*s == '\0')
        return 0;
    for (; *s != '\0'; s++) {
        if (*s < '0' || *s > '9')
            return 0;
        v = v * 10 + (*s - '0');
    }
    *out = v;
    return 1;
}

/* hexadecimal digits -> number; returns 0 if the text is not all hex digits (or empty) */
__attribute__((noinline)) static int parse_code(const char *s, unsigned *out)
{
    unsigned v = 0;
    if (*s == '\0')
        return 0;
    for (; *s != '\0'; s++) {
        unsigned d;
        if (*s >= '0' && *s <= '9')
            d = *s - '0';
        else if (*s >= 'a' && *s <= 'f')
            d = *s - 'a' + 10;
        else
            return 0;
        v = v * 16 + d;
    }
    *out = v;
    return 1;
}

/* upper-case copy of at most n-1 characters, always terminated */
__attribute__((noinline)) static void copy_name(char *dst, const char *src, unsigned n)
{
    unsigned i;
    for (i = 0; i + 1 < n && src[i] != '\0'; i++)
        dst[i] = (src[i] >= 'a' && src[i] <= 'z') ? src[i] - 32 : src[i];
    dst[i] = '\0';
}

/* a checksum of the whole record */
__attribute__((noinline)) static unsigned checksum(const struct rec *r)
{
    unsigned h = 7;
    for (const char *p = r->name; *p != '\0'; p++)
        h = h * 31 + (unsigned char)*p;
    h ^= (unsigned)r->qty;
    return h * 33 + r->code;
}

/* splits the line into three words (in place), checks them and prints the result; returns 1 for a good record */
__attribute__((noinline)) static int handle_line(char *line)
{
    char *word[3];
    int n = 0;
    char *p = line;
    while (n < 3) {
        while (*p == ' ')
            p++;
        if (*p == '\0' || *p == '\n')
            break;
        word[n++] = p;
        while (*p != '\0' && *p != ' ' && *p != '\n')
            p++;
        if (*p != '\0')
            *p++ = '\0';
    }
    if (n < 3) {
        puts("REJECT too few fields");
        return 0;
    }
    struct rec r;
    copy_name(r.name, word[0], sizeof r.name);
    if (!parse_qty(word[1], &r.qty) || r.qty < 1 || r.qty > 99) {
        puts("REJECT bad quantity");
        return 0;
    }
    if (!parse_code(word[2], &r.code) || r.code == 0) {
        puts("REJECT bad code");
        return 0;
    }
    printf("OK %s %d %08x\n", r.name, r.qty * 3 + 1, checksum(&r));
    return 1;
}

int main(void)
{
    char line[128];
    int bad = 0;
    while (fgets(line, sizeof line, stdin) != NULL)
        if (!handle_line(line))
            bad++;
    return bad;
}
