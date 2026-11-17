/* fmtnum_clone.c - an independent implementation of fmtnum, written from spec.md ONLY (Chapter 36 reference solution, the implementer's work).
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
    int len = (int)strlen(s);
    printf("%*s\n", len < g_width ? g_width : len, s);
}

static int is_zero(const Num *r) {                                    /* the value is zero when no digit is non-zero */
    int sum = 0;
    for (int k = 0; k < r->ni; k++) sum += r->id[k];
    for (int k = 0; k < r->nf; k++) sum += r->fd[k];
    return sum == 0;
}

/* F5: append the integer digits to buf, a separator before every complete group of three counted from the right */
static int append_integer(const Num *r, char *buf, int n) {
    for (int k = 0; k < r->ni; k++) {
        int left = r->ni - k;
        if (k && left % 3 == 0) buf[n++] = g_sep;
        buf[n++] = (char)('0' + r->id[k]);
    }
    return n;
}

static int append_fraction(const Num *r, char *buf, int n) {
    if (!r->nf) return n;
    buf[n++] = g_dec;
    for (int k = 0; k < r->nf; k++) buf[n++] = (char)('0' + r->fd[k]);
    return n;
}

static void format_line(const Num *r) {
    if (is_zero(r)) {                                                  /* F7, F8: a zero has no sign; with -z it is a dash */
        if (g_dash) { put_padded("-"); return; }
    }
    int negative = r->neg && !is_zero(r);
    char buf[400];
    int n = 0;
    if (negative) buf[n++] = g_paren ? '(' : '-';
    n = append_integer(r, buf, n);
    n = append_fraction(r, buf, n);
    if (negative && g_paren) buf[n++] = ')';
    buf[n] = '\0';
    put_padded(buf);
}

/* F11: a table of the options; each has a kind: flag, character, or bounded number */
typedef struct { const char *name; enum { FLAG, CHAR, NUMBER } kind; int lo, hi; void *target; } Option;

static int apply_option(const Option *o, const char *value) {
    if (o->kind == FLAG) { *(int *)o->target = 1; return 0; }
    if (o->kind == CHAR) {
        if (strlen(value) != 1) return fail_usage("separator must be one character");
        *(char *)o->target = value[0];
        return 0;
    }
    char *end;
    long x = strtol(value, &end, 10);
    if (*value == '\0' || *end != '\0') return fail_usage("bad number");
    if (x < o->lo || x > o->hi) return fail_usage(o->hi == 9 ? "places must be 0-9" : "width must be 0-40");
    *(int *)o->target = (int)x;
    return 0;
}

/* returns -1 to carry on, or the exit status the program must end with right now */
static int read_options(int argc, char **argv) {
    static const Option table[] = {
        { "-n", FLAG, 0, 0, &g_paren }, { "-z", FLAG, 0, 0, &g_dash },
        { "-s", CHAR, 0, 0, &g_sep }, { "-d", CHAR, 0, 0, &g_dec },
        { "-p", NUMBER, 0, 9, &g_places }, { "-w", NUMBER, 0, 40, &g_width },
    };
    for (int k = 1; k < argc; k++) {
        if (strcmp(argv[k], "--") == 0) break;
        if (strcmp(argv[k], "-h") == 0) { fputs(USAGE, stderr); return 0; }
        const Option *hit = NULL;
        for (size_t t = 0; t < sizeof table / sizeof table[0]; t++) if (strcmp(table[t].name, argv[k]) == 0) hit = &table[t];
        int needs_value = hit && hit->kind != FLAG;
        if (!hit || (needs_value && k + 1 >= argc)) {
            char m[80];
            snprintf(m, sizeof m, "bad option %s", argv[k]);
            return fail_usage(m);
        }
        int rc = apply_option(hit, needs_value ? argv[++k] : NULL);
        if (rc) return rc;
    }
    return g_sep == g_dec ? fail_usage("separator equals decimal point") : -1;
}

/* F2, F13: one piece of input (a line, or at most 255 characters of a longer one) -> 1 when it was invalid */
static int handle_piece(char *piece) {
    size_t n = strlen(piece);
    if (n > 0 && piece[n - 1] == '\n') {
        piece[--n] = '\0';
        if (n > 0 && piece[n - 1] == '\r') piece[--n] = '\0';
    }
    char *b = piece, *e = piece + n;
    while (b < e && (*b == ' ' || *b == '\t')) b++;
    while (e > b && (e[-1] == ' ' || e[-1] == '\t')) e--;
    if (b == e) { putchar('\n'); return 0; }
    Num r;
    if (!parse(b, (size_t)(e - b), &r)) { put_padded("?"); return 1; }
    if (g_places >= 0) set_places(&r, g_places);
    format_line(&r);
    return 0;
}

int main(int argc, char **argv) {
    int status = read_options(argc, argv);
    if (status >= 0) return status;
    char piece[256];                                                   /* F13: a 256-byte buffer, so pieces of 255 characters */
    int errors = 0;
    while (fgets(piece, sizeof piece, stdin)) errors += handle_piece(piece);
    return errors > 0;
}
