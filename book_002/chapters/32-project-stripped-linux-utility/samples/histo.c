/* histo: print a histogram of the numbers read from files or from standard input.
 * Project 1 sample (Book 2, Chapter 32). Written for the book. Build: see the Makefile.
 * With -DV2 it is "histo2", the variant of the independent challenge. */
#include <ctype.h>
#include <errno.h>
#include <getopt.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#define NOINLINE __attribute__((noinline))

struct config {
    double width;   /* bucket width */
    int max_bar;    /* longest bar, in characters */
    int max_bad;    /* percentage of bad lines tolerated */
    char fill;      /* bar character */
};
static struct config cfg = { 10.0, 40, 10, '#' };

static double *vals;
static size_t nvals, cap;
static long lines, bad;

static NOINLINE void usage(FILE *f)
{
    fprintf(f,
        "usage: histo [-w WIDTH] [-m BARLEN] [-s] [-q] [--csv] [-c FILE] [FILE...]\n"
        "  -w WIDTH   bucket width (default 10)\n"
        "  -m BARLEN  longest bar (default 40)\n"
        "  -s         print count, min, max, mean and standard deviation\n"
        "  -q         do not warn about bad lines\n"
        "  --csv      print lo,hi,count instead of bars\n"
        "  -c FILE    configuration file\n");
}

static NOINLINE void load_config(const char *path)
{
    FILE *f = fopen(path, "r");
    if (!f) {
        fprintf(stderr, "histo: cannot read config %s\n", path);
        exit(3);
    }
    char line[256];
    int n = 0;
    while (fgets(line, sizeof line, f)) {
        n++;
        char *p = line;
        while (isspace((unsigned char)*p)) p++;
        if (*p == '#' || *p == 0) continue;
        char *eq = strchr(p, '=');
        if (!eq) { fprintf(stderr, "histo: %s:%d: no '='\n", path, n); continue; }
        *eq = 0;
        char *val = eq + 1;
        size_t k = strlen(val);
        while (k && isspace((unsigned char)val[k - 1])) val[--k] = 0;
        if (!strcmp(p, "width")) cfg.width = atof(val);
        else if (!strcmp(p, "max_bar")) cfg.max_bar = atoi(val);
        else if (!strcmp(p, "max_bad")) cfg.max_bad = atoi(val);
        else if (!strcmp(p, "fill")) cfg.fill = val[0] ? val[0] : '#';
        else fprintf(stderr, "histo: %s:%d: unknown key '%s'\n", path, n, p);
    }
    fclose(f);
}

/* Where is the configuration? -c, then $HISTO_CONF, then ./histo.conf, then ~/.histo.conf. */
static NOINLINE const char *find_config(const char *opt, char *buf, size_t n)
{
    if (opt) return opt;
    const char *e = getenv("HISTO_CONF");
    if (e && *e) return e;
#ifdef V2
    const char *h = getenv("HOME");
    if (h) {
        snprintf(buf, n, "%s/.histo.conf", h);
        if (access(buf, R_OK) == 0) return buf;
    }
    if (access("histo.conf", R_OK) == 0) return "histo.conf";
#else
    if (access("histo.conf", R_OK) == 0) return "histo.conf";
    const char *h = getenv("HOME");
    if (h) {
        snprintf(buf, n, "%s/.histo.conf", h);
        if (access(buf, R_OK) == 0) return buf;
    }
#endif
    return NULL;
}

static NOINLINE void add_value(double v)
{
    if (nvals == cap) {
        cap = cap ? cap * 2 : 256;
        vals = realloc(vals, cap * sizeof *vals);
        if (!vals) { perror("histo"); exit(4); }
    }
    vals[nvals++] = v;
}

static NOINLINE int read_stream(FILE *f, const char *name, int quiet, int strict)
{
    char line[128];
    long ln = 0;
    while (fgets(line, sizeof line, f)) {
        ln++;
        char *p = line;
        while (isspace((unsigned char)*p)) p++;
        if (*p == '#' || *p == 0) continue;
        lines++;
        char *end;
        errno = 0;
        double v = strtod(p, &end);
        while (isspace((unsigned char)*end)) end++;
        if (end == p || *end != 0 || errno || !isfinite(v)) {
            bad++;
            if (!quiet) fprintf(stderr, "histo: %s:%ld: not a number\n", name, ln);
            if (strict) return -1;
            continue;
        }
        add_value(v);
    }
    return 0;
}

static int cmp_double(const void *a, const void *b)
{
    double x = *(const double *)a, y = *(const double *)b;
    return (x > y) - (x < y);
}

struct bucket { double lo; size_t count; };

static NOINLINE void print_stats(void)
{
    double sum = 0, mn = vals[0], mx = vals[0];
    for (size_t i = 0; i < nvals; i++) {
        sum += vals[i];
        if (vals[i] < mn) mn = vals[i];
        if (vals[i] > mx) mx = vals[i];
    }
    double mean = sum / nvals, ss = 0;
    for (size_t i = 0; i < nvals; i++) ss += (vals[i] - mean) * (vals[i] - mean);
    printf("n=%zu min=%g max=%g mean=%.3f sd=%.3f\n", nvals, mn, mx, mean, sqrt(ss / nvals));
}

static NOINLINE void print_histogram(int csv)
{
    qsort(vals, nvals, sizeof *vals, cmp_double);
    struct bucket *b = calloc(nvals, sizeof *b);
    if (!b) { perror("histo"); exit(4); }
    size_t nb = 0, maxc = 0;
    for (size_t i = 0; i < nvals; i++) {
#ifdef V2
        double lo = (ceil(vals[i] / cfg.width) - 1) * cfg.width;
#else
        double lo = floor(vals[i] / cfg.width) * cfg.width;
#endif
        if (nb == 0 || b[nb - 1].lo != lo) { b[nb].lo = lo; b[nb].count = 0; nb++; }
        if (++b[nb - 1].count > maxc) maxc = b[nb - 1].count;
    }
    for (size_t i = 0; i < nb; i++) {
        double hi = b[i].lo + cfg.width;
        if (csv) { printf("%g,%g,%zu\n", b[i].lo, hi, b[i].count); continue; }
        size_t len = (b[i].count * cfg.max_bar + maxc - 1) / maxc;
        printf("[%g,%g) %5zu ", b[i].lo, hi, b[i].count);
        for (size_t k = 0; k < len; k++) putchar(cfg.fill);
        putchar('\n');
    }
    free(b);
}

int main(int argc, char **argv)
{
    static const struct option longopts[] = {
        { "csv", no_argument, 0, 'C' },
        { "help", no_argument, 0, 'h' },
        { "audit", no_argument, 0, 'A' },
        { 0, 0, 0, 0 }
    };
    const char *conf = NULL;
    int stats = 0, quiet = 0, csv = 0, audit = 0;
    double w = 0;
    int m = 0, opt;
    while ((opt = getopt_long(argc, argv, "w:m:sqc:h", longopts, NULL)) != -1) {
        switch (opt) {
        case 'w': w = atof(optarg); break;
        case 'm': m = atoi(optarg); break;
        case 's': stats = 1; break;
        case 'q': quiet = 1; break;
        case 'c': conf = optarg; break;
        case 'C': csv = 1; break;
        case 'A': audit = 1; break;
        case 'h': usage(stdout); return 0;
        default: usage(stderr); return 1;
        }
    }
    char buf[512];
    const char *path = find_config(conf, buf, sizeof buf);
    if (path) load_config(path);
    if (w > 0) cfg.width = w;         /* the command line wins over the file */
    if (m > 0) cfg.max_bar = m;
    if (cfg.width <= 0) { fprintf(stderr, "histo: width must be positive\n"); return 1; }
    int strict = getenv("HISTO_STRICT") != NULL;

    if (optind == argc) {
        if (read_stream(stdin, "<stdin>", quiet, strict) < 0) goto strict_fail;
    }
    for (int i = optind; i < argc; i++) {
        FILE *f = strcmp(argv[i], "-") ? fopen(argv[i], "r") : stdin;
        if (!f) { fprintf(stderr, "histo: %s: %s\n", argv[i], strerror(errno)); return 3; }
        int r = read_stream(f, f == stdin ? "<stdin>" : argv[i], quiet, strict);
        if (f != stdin) fclose(f);
        if (r < 0) goto strict_fail;
    }
    if (audit) {
        FILE *a = fopen("histo.audit", "w");
        if (a) { fprintf(a, "lines=%ld bad=%ld values=%zu\n", lines, bad, nvals); fclose(a); }
    }
    if (nvals == 0) { fprintf(stderr, "histo: no data\n"); return 2; }
    if (csv) print_histogram(1);
    else print_histogram(0);
    if (stats) print_stats();
    if (lines && bad * 100 > (long)cfg.max_bad * lines) {
        fprintf(stderr, "histo: too many bad lines (%ld of %ld)\n", bad, lines);
        return 2;
    }
    return 0;
strict_fail:
    fprintf(stderr, "histo: strict mode: stopping at the first bad line\n");
    return 2;
}
