/* challenge-tabfmt.c - an independent implementation of tabfmt in C, written from spec/tabfmt-spec.md (version 2) only.
   Differences from the first implementations: the whole input is read with read(2), lines are cut by hand, and the table is
   built in flat arrays.  Deviation D1 (a -w value that is not a plain integer is a usage error) is implemented as in tabfmt.py. */
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

typedef struct { const unsigned char *p; size_t n; } Span;
typedef struct { Span *cell; size_t ncell; int blank; } Row;

static void die(int code, const char *fmt, ...) __attribute__((noreturn, format(printf, 2, 3)));
#include <stdarg.h>
static void die(int code, const char *fmt, ...)
{
    va_list ap;
    fputs("tabfmt: ", stderr);
    va_start(ap, fmt);
    vfprintf(stderr, fmt, ap);
    va_end(ap);
    fputc('\n', stderr);
    exit(code);
}

static int plain_integer(const char *s, long *out)
{
    const char *q = s;
    if (*q == '+' || *q == '-') q++;
    if (!*q) return 0;
    for (const char *t = q; *t; t++) if (*t < '0' || *t > '9') return 0;
    *out = strtol(s, NULL, 10);
    return 1;
}

static int is_number(Span s)
{
    size_t i = 0;
    if (s.n && s.p[0] == '-') i = 1;
    if (i == s.n) return 0;
    for (; i < s.n; i++) if (s.p[i] < '0' || s.p[i] > '9') return 0;
    return 1;
}

int main(int argc, char **argv)
{
    unsigned char sep = '\t';
    long maxw = 0;
    int right = 0, header = 0, nfiles = 0;
    const char *file = NULL;
    for (int i = 1; i < argc; i++) {                                  /* R1: GNU getopt behaviour */
        const char *a = argv[i];
        if (!strcmp(a, "--")) { for (i++; i < argc; i++) { file = argv[i]; nfiles++; } break; }
        if (a[0] != '-' || a[1] == 0) { file = a; nfiles++; continue; }
        for (const char *c = a + 1; *c; c++) {
            if (*c == 's' || *c == 'w') {
                const char *val;
                if (c[1]) val = c + 1;
                else if (i + 1 < argc) val = argv[++i];
                else die(2, "option -%c needs an argument", *c);
                if (*c == 's') {
                    if (strlen(val) != 1) die(2, "separator must be one character");
                    sep = (unsigned char)val[0];
                } else {
                    long v;
                    if (!plain_integer(val, &v) || v < 0) die(2, "bad width");
                    maxw = v;
                }
                break;                                                /* the rest of the word was the argument */
            } else if (*c == 'r') right = 1;
            else if (*c == 'H') header = 1;
            else die(2, "unknown option -%c", *c);
        }
    }
    if (nfiles > 1) die(2, "too many arguments");

    int fd = 0;
    if (file && strcmp(file, "-")) {
        fd = open(file, O_RDONLY);
        if (fd < 0) die(1, "%s: %s", file, strerror(errno));
    }
    size_t cap = 1 << 16, len = 0;
    unsigned char *data = malloc(cap);
    for (;;) {
        if (len == cap) data = realloc(data, cap *= 2);
        ssize_t r = read(fd, data + len, cap - len);
        if (r <= 0) break;                                            /* r < 0 with EISDIR: R5, read as empty */
        len += (size_t)r;
    }

    Row *rows = NULL;
    size_t nrows = 0, ncols = 0;
    for (size_t pos = 0; pos < len;) {                                /* R6 */
        const unsigned char *nl = memchr(data + pos, '\n', len - pos);
        size_t end = nl ? (size_t)(nl - data) : len;
        size_t n = end - pos;
        if (n >= 4096) die(3, "line %zu is too long", nrows + 1);     /* R7 */
        const unsigned char *p = data + pos;
        if (n && p[n - 1] == '\r') n--;                               /* R8 */
        const unsigned char *z = memchr(p, 0, n);
        if (z) n = (size_t)(z - p);                                   /* R9 */
        rows = realloc(rows, (nrows + 1) * sizeof *rows);
        Row *r = &rows[nrows++];
        r->blank = (n == 0);
        r->cell = NULL;
        r->ncell = 0;
        if (!r->blank) {                                              /* R11 */
            size_t k = 1;
            for (size_t i = 0; i < n; i++) if (p[i] == sep) k++;
            r->cell = malloc(k * sizeof(Span));
            size_t start = 0;
            for (size_t i = 0; i <= n; i++)
                if (i == n || p[i] == sep) { r->cell[r->ncell++] = (Span){p + start, i - start}; start = i + 1; }
            if (r->ncell > ncols) ncols = r->ncell;
        }
        pos = nl ? end + 1 : len;
    }

    size_t *width = calloc(ncols + 1, sizeof *width);
    int *has_num = calloc(ncols + 1, sizeof(int)), *has_text = calloc(ncols + 1, sizeof(int));
    for (size_t i = 0; i < nrows; i++) {
        if (rows[i].blank) continue;
        for (size_t j = 0; j < rows[i].ncell; j++) {
            Span s = rows[i].cell[j];
            size_t w = (maxw > 0 && s.n > (size_t)maxw) ? (size_t)maxw : s.n;      /* R13, R14 */
            if (w > width[j]) width[j] = w;
            if (i == 0 && header) continue;                           /* R16 */
            if (s.n) { if (is_number(s)) has_num[j] = 1; else has_text[j] = 1; }
        }
    }

    for (size_t i = 0; i < nrows; i++) {
        Row *r = &rows[i];
        if (!r->blank) {
            size_t cap_line = 8;                                      /* build the line, then drop trailing spaces */
            for (size_t j = 0; j < ncols; j++) cap_line += width[j] + 2;
            unsigned char *line = malloc(cap_line);
            size_t o = 0;
            for (size_t j = 0; j < r->ncell; j++) {
                Span s = r->cell[j];
                const unsigned char *t = s.p;
                size_t n = s.n;
                int tilde = 0;
                if (maxw > 0 && n > (size_t)maxw) { n = (size_t)maxw - 1; tilde = 1; }
                size_t shown = n + tilde, pad = width[j] - shown;
                int num = right && has_num[j] && !has_text[j];
                if (j) { line[o++] = ' '; line[o++] = ' '; }
                if (num) { memset(line + o, ' ', pad); o += pad; }
                memcpy(line + o, t, n); o += n;
                if (tilde) line[o++] = '~';
                if (!num) { memset(line + o, ' ', pad); o += pad; }
            }
            while (o > 0 && line[o - 1] == ' ') o--;
            fwrite(line, 1, o, stdout);
            free(line);
        }
        fputc('\n', stdout);
        if (i == 0 && header) {                                       /* R17 */
            for (size_t j = 0; j < ncols; j++) {
                if (j) fputs("  ", stdout);
                for (size_t k = 0; k < width[j]; k++) fputc('-', stdout);
            }
            fputc('\n', stdout);
        }
    }
    return 0;
}
