/* tabfmt.c - the reference program of Chapter 30 (the "original": the reader gets it stripped, this is the answer key).
   Aligns separator-delimited text into columns.  Built with: gcc -O1 -Wall -o tabfmt_key tabfmt.c */
#define _GNU_SOURCE
#include <ctype.h>
#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#define MAXLINE 4096          /* a line of MAXLINE bytes or more is rejected */

struct row { char **f; int n; int blank; };

static int is_number(const char *s)
{
    if (*s == '-') s++;
    if (!*s) return 0;
    for (; *s; s++)
        if (!isdigit((unsigned char)*s)) return 0;
    return 1;
}

int main(int argc, char **argv)
{
    char sep = '\t';
    long maxw = 0;
    int right = 0, header = 0, c;

    opterr = 0;
    while ((c = getopt(argc, argv, ":s:w:rH")) != -1) {
        switch (c) {
        case 's':
            if (strlen(optarg) != 1) { fputs("tabfmt: separator must be one character\n", stderr); return 2; }
            sep = optarg[0];
            break;
        case 'w':
            maxw = atoi(optarg);
            if (maxw < 0) { fputs("tabfmt: bad width\n", stderr); return 2; }
            break;
        case 'r': right = 1; break;
        case 'H': header = 1; break;
        case ':': fprintf(stderr, "tabfmt: option -%c needs an argument\n", optopt); return 2;
        default:  fprintf(stderr, "tabfmt: unknown option -%c\n", optopt); return 2;
        }
    }
    if (argc - optind > 1) { fputs("tabfmt: too many arguments\n", stderr); return 2; }

    FILE *in = stdin;
    const char *name = "-";
    if (optind < argc && strcmp(argv[optind], "-") != 0) {
        name = argv[optind];
        in = fopen(name, "r");
        if (!in) { fprintf(stderr, "tabfmt: %s: %s\n", name, strerror(errno)); return 1; }
    }

    struct row *rows = NULL;
    int nrows = 0, cap = 0, ncols = 0;
    char *line = NULL;
    size_t lcap = 0;
    ssize_t got;
    while ((got = getline(&line, &lcap, in)) != -1) {
        if (got > 0 && line[got - 1] == '\n') got--;
        if (got >= MAXLINE) {
            fprintf(stderr, "tabfmt: line %d is too long\n", nrows + 1);
            return 3;
        }
        line[got] = 0;
        if (got > 0 && line[got - 1] == '\r') line[--got] = 0;
        char *text = strdup(line);          /* strdup stops at the first NUL byte */
        if (nrows == cap) { cap = cap ? cap * 2 : 64; rows = realloc(rows, cap * sizeof *rows); }
        struct row *r = &rows[nrows++];
        r->f = NULL; r->n = 0; r->blank = (text[0] == 0);
        if (!r->blank) {
            int fc = 1;
            for (char *p = text; *p; p++) if (*p == sep) fc++;
            r->f = malloc(fc * sizeof(char *));
            char *p = text;
            for (;;) {
                r->f[r->n++] = p;
                char *q = strchr(p, sep);
                if (!q) break;
                *q = 0;
                p = q + 1;
            }
            if (r->n > ncols) ncols = r->n;
        }
    }

    long *w = calloc(ncols ? ncols : 1, sizeof *w);
    int *num = calloc(ncols ? ncols : 1, sizeof *num);
    int *seen = calloc(ncols ? ncols : 1, sizeof *seen);
    for (int j = 0; j < ncols; j++) num[j] = 1;
    for (int i = 0; i < nrows; i++) {
        if (rows[i].blank) continue;
        for (int j = 0; j < rows[i].n; j++) {
            long l = (long)strlen(rows[i].f[j]);
            if (maxw > 0 && l > maxw) l = maxw;
            if (l > w[j]) w[j] = l;
            if (i == 0 && header) continue;
            if (rows[i].f[j][0]) {
                seen[j] = 1;
                if (!is_number(rows[i].f[j])) num[j] = 0;
            }
        }
    }
    for (int j = 0; j < ncols; j++) if (!seen[j]) num[j] = 0;

    size_t need = 8;                              /* one output line never exceeds the sum of the widths and the gaps */
    for (int j = 0; j < ncols; j++) need += (size_t)w[j] + 2;
    char *buf = malloc(need);
    for (int i = 0; i < nrows; i++) {
        struct row *r = &rows[i];
        size_t o = 0;
        for (int j = 0; j < r->n; j++) {
            char cell[MAXLINE + 1];
            const char *s = r->f[j];
            size_t l = strlen(s);
            if (maxw > 0 && (long)l > maxw) {
                memcpy(cell, s, maxw - 1);
                cell[maxw - 1] = '~';
                l = maxw;
                cell[l] = 0;
                s = cell;
            }
            long pad = w[j] - (long)l;
            if (j) { buf[o++] = ' '; buf[o++] = ' '; }
            if (right && num[j]) { while (pad-- > 0) buf[o++] = ' '; memcpy(buf + o, s, l); o += l; }
            else { memcpy(buf + o, s, l); o += l; while (pad-- > 0) buf[o++] = ' '; }
        }
        while (o > 0 && buf[o - 1] == ' ') o--;
        buf[o] = 0;
        puts(buf);
        if (i == 0 && header) {
            o = 0;
            for (int j = 0; j < ncols; j++) {
                if (j) { buf[o++] = ' '; buf[o++] = ' '; }
                for (long k = 0; k < w[j]; k++) buf[o++] = '-';
            }
            buf[o] = 0;
            puts(buf);
        }
    }
    return 0;
}
