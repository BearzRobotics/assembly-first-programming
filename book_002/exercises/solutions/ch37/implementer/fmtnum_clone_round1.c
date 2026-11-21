/* fmtnum_clone.c - an independent implementation of fmtnum, written from spec.md ONLY (Chapter 37 reference solution, the implementer's work).
 * The implementer never saw the target's source, disassembly or decompilation; the rule numbers F1-F14 below are the specification's. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define MAXDIG 190                       /* F14 */
typedef struct { int neg; int ni; int nf; unsigned char id[MAXDIG + 1]; unsigned char fd[MAXDIG + 1]; } Num;

static int g_places = -1, g_width = 0, g_paren = 0, g_dash = 0;
static char g_sep = ',', g_dec = '.';
static const char *USAGE = "usage: fmtnum [-s SEP] [-d DEC] [-p PLACES] [-w WIDTH] [-n] [-z]\n";

static int fail_usage(const char *msg) { if (msg) fprintf(stderr, "fmtnum: %s\n", msg); fputs(USAGE, stderr); return 2; }   /* F11 */

static int is_digit(int c) { return c >= '0' && c <= '9'; }

/* F2-F4, F14: parse the trimmed text; 1 when it is a number */
static int parse(const char *t, size_t n, Num *r) {
    memset(r, 0, sizeof *r);
    if (n >= 200) return 0;                                         /* F4: the trimmed line must be shorter than 200 */
    size_t i = 0;
    if (i < n && (t[i] == '+' || t[i] == '-')) r->neg = (t[i++] == '-');
    int digits_seen = 0;
    while (i < n) {
        if (is_digit(t[i])) { if (r->ni < MAXDIG) r->id[r->ni++] = (unsigned char)(t[i] - '0'); digits_seen++; i++; }
        else if (t[i] == '_') {                                        /* F3: only between two integer digits */
            if (i == 0 || !is_digit(t[i - 1]) || i + 1 >= n || !is_digit(t[i + 1])) return 0;
            i++;
        } else break;
    }
    if (i < n && t[i] == '.') {
        i++;
        while (i < n && is_digit(t[i])) { if (r->nf < MAXDIG) r->fd[r->nf++] = (unsigned char)(t[i] - '0'); digits_seen++; i++; }
    }
    if (i != n || digits_seen == 0) return 0;
    int lead = 0;                                                      /* leading zeros do not count (F4, F5) */
    while (lead < r->ni - 1 && r->id[lead] == 0) lead++;
    if (r->ni == 0) { r->id[0] = 0; r->ni = 1; lead = 0; }
    memmove(r->id, r->id + lead, (size_t)(r->ni - lead)); r->ni -= lead;
    if (r->ni > 30 || r->nf > 30) return 0;
    return 1;
}

/* F6: bring the fraction to p digits; exact decimal rounding, ties to the even digit */
static void set_places(Num *r, int p) {
    if (r->nf <= p) { while (r->nf < p) r->fd[r->nf++] = 0; return; }
    int first = r->fd[p], more = 0;
    for (int k = p + 1; k < r->nf; k++) if (r->fd[k]) more = 1;
    int kept_last = p > 0 ? r->fd[p - 1] : r->id[r->ni - 1];
    int up = first > 5 || (first == 5 && (more || (kept_last & 1)));
    r->nf = p;
    if (!up) return;
    for (int k = p - 1; k >= 0; k--) { if (r->fd[k] < 9) { r->fd[k]++; return; } r->fd[k] = 0; }
    for (int k = r->ni - 1; k >= 0; k--) { if (r->id[k] < 9) { r->id[k]++; return; } r->id[k] = 0; }
    memmove(r->id + 1, r->id, (size_t)r->ni); r->id[0] = 1; r->ni++;
}

static void put_padded(const char *s) {                              /* F9 */
    for (int k = (int)strlen(s); k < g_width; k++) putchar(' ');
    puts(s);
}

static void format_line(const Num *r) {
    int zero = 1;
    for (int k = 0; k < r->ni; k++) if (r->id[k]) zero = 0;
    for (int k = 0; k < r->nf; k++) if (r->fd[k]) zero = 0;
    if (zero && g_dash) { put_padded("-"); return; }                    /* F8 */
    char buf[400]; int n = 0;
    int negative = r->neg && !zero;                                      /* F7 */
    if (negative) buf[n++] = g_paren ? '(' : '-';
    for (int k = 0; k < r->ni; k++) {
        if (k > 0 && (r->ni - k) % 3 == 0) buf[n++] = g_sep;            /* F5 */
        buf[n++] = (char)('0' + r->id[k]);
    }
    if (r->nf > 0) { buf[n++] = g_dec; for (int k = 0; k < r->nf; k++) buf[n++] = (char)('0' + r->fd[k]); }
    if (negative && g_paren) buf[n++] = ')';
    buf[n] = 0;
    put_padded(buf);
}

int main(int argc, char **argv) {
    int k = 1;
    for (; k < argc; k++) {                                            /* F11: options, from the left; the first problem ends the program */
        const char *a = argv[k];
        if (!strcmp(a, "--")) break;
        if (!strcmp(a, "-n")) { g_paren = 1; continue; }
        if (!strcmp(a, "-z")) { g_dash = 1; continue; }
        if (!strcmp(a, "-h")) { fputs(USAGE, stderr); return 0; }
        if ((!strcmp(a, "-s") || !strcmp(a, "-d") || !strcmp(a, "-p") || !strcmp(a, "-w")) && k + 1 < argc) {
            const char *v = argv[++k];
            if (a[1] == 's' || a[1] == 'd') {
                if (strlen(v) != 1) return fail_usage("separator must be one character");
                if (a[1] == 's') g_sep = v[0]; else g_dec = v[0];
            } else {
                char *end; long x = strtol(v, &end, 10);
                if (*v == 0 || *end) return fail_usage("bad number");
                if (a[1] == 'p') { if (x < 0 || x > 9) return fail_usage("places must be 0-9"); g_places = (int)x; }
                else { if (x < 0 || x > 40) return fail_usage("width must be 0-40"); g_width = (int)x; }
            }
            continue;
        }
        char m[80]; snprintf(m, sizeof m, "bad option %s", a);
        return fail_usage(m);
    }
    if (g_sep == g_dec) return fail_usage("separator equals decimal point");
    char piece[256]; int errors = 0;                                   /* F13: a 256-byte buffer, so pieces of 255 characters */
    while (fgets(piece, sizeof piece, stdin)) {
        size_t n = strlen(piece);
        if (n && piece[n - 1] == '\n') { piece[--n] = 0; if (n && piece[n - 1] == '\r') piece[--n] = 0; }   /* F2 */
        size_t b = 0, e = n;
        while (b < e && (piece[b] == ' ' || piece[b] == '\t')) b++;
        while (e > b && (piece[e - 1] == ' ' || piece[e - 1] == '\t')) e--;
        if (b == e) { putchar('\n'); continue; }                        /* F2 */
        Num r;
        if (!parse(piece + b, e - b, &r)) { errors++; put_padded("?"); continue; }   /* F3 */
        if (g_places >= 0) set_places(&r, g_places);
        format_line(&r);
    }
    return errors ? 1 : 0;
}
