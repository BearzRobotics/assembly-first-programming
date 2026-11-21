/* fmtnum.c - ANSWER KEY for the Chapter 37 project: a number formatter (written for this book; harmless).
 *   fmtnum [-s SEP] [-d DEC] [-p PLACES] [-w WIDTH] [-n] [-z]      reads one number per line on standard input, writes one formatted line each.
 * The reader gets the stripped binary only. The reference clone (solutions/ch37/fmtnum_clone.py) is written from the behavioural specification alone. */
#include <ctype.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static char sep = ',', dec = '.';
static int places = -1, width = 0, paren = 0, dash = 0;

static int usage(const char *m) { if (m) fprintf(stderr, "fmtnum: %s\n", m); fprintf(stderr, "usage: fmtnum [-s SEP] [-d DEC] [-p PLACES] [-w WIDTH] [-n] [-z]\n"); return 2; }

/* parse one line into sign, integer digits and fraction digits; returns 0 when the line is not a number */
static int parse(const char *s, int *neg, char *ip, char *fp) {
    while (*s == ' ' || *s == '\t') s++;
    size_t n = strlen(s);
    while (n && (s[n - 1] == ' ' || s[n - 1] == '\t')) n--;
    char t[200]; if (n >= sizeof t) return 0;
    memcpy(t, s, n); t[n] = 0;
    char *p = t; *neg = 0;
    if (*p == '+' || *p == '-') { *neg = (*p == '-'); p++; }
    int ni = 0, nf = 0, seen = 0, lastus = 0;
    for (; isdigit((unsigned char)*p) || (*p == '_' && seen && !lastus); p++) {
        if (*p == '_') { lastus = 1; continue; }
        lastus = 0; seen = 1; if (ni < 190) ip[ni++] = *p;
    }
    if (lastus) return 0;
    if (*p == '.') { p++; for (; isdigit((unsigned char)*p); p++) if (nf < 190) fp[nf++] = *p; }
    if (*p || (!seen && !nf)) return 0;
    ip[ni] = fp[nf] = 0;
    char *z = ip; while (*z == '0' && z[1]) z++;                    /* leading zeros */
    memmove(ip, z, strlen(z) + 1);
    if (!strcmp(ip, "") ) strcpy(ip, "0");
    if (strlen(ip) > 30 || strlen(fp) > 30) return 0;
    return 1;
}

/* round the fraction to `pl` places, half to even, on the decimal digits; may carry into the integer part */
static void roundit(char *ip, char *fp, int pl) {
    size_t nf = strlen(fp);
    if ((size_t)pl >= nf) { while ((int)strlen(fp) < pl) strcat(fp, "0"); return; }
    int up = 0; char d = fp[pl];
    int rest = 0; for (size_t i = (size_t)pl + 1; i < nf; i++) if (fp[i] != '0') rest = 1;
    if (d > '5' || (d == '5' && rest)) up = 1;
    else if (d == '5') { char last = pl ? fp[pl - 1] : ip[strlen(ip) - 1]; up = ((last - '0') & 1); }
    fp[pl] = 0;
    if (!up) return;
    int i = pl - 1;
    for (; i >= 0; i--) { if (fp[i] == '9') fp[i] = '0'; else { fp[i]++; return; } }
    int j = (int)strlen(ip) - 1;
    for (; j >= 0; j--) { if (ip[j] == '9') ip[j] = '0'; else { ip[j]++; return; } }
    memmove(ip + 1, ip, strlen(ip) + 1); ip[0] = '1';
}

static void emit(const char *s) { int len = (int)strlen(s); for (int i = len; i < width; i++) putchar(' '); fputs(s, stdout); putchar('\n'); }

int main(int argc, char **argv) {
    for (int i = 1; i < argc; i++) {
        char *a = argv[i];
        if (!strcmp(a, "--")) break;
        if (!strcmp(a, "-n")) paren = 1;
        else if (!strcmp(a, "-z")) dash = 1;
        else if (!strcmp(a, "-h")) { usage(NULL); return 0; }
        else if ((!strcmp(a, "-s") || !strcmp(a, "-d") || !strcmp(a, "-p") || !strcmp(a, "-w")) && i + 1 < argc) {
            char *v = argv[++i];
            if (a[1] == 's' || a[1] == 'd') { if (strlen(v) != 1) return usage("separator must be one character"); if (a[1] == 's') sep = v[0]; else dec = v[0]; }
            else { char *e; long x = strtol(v, &e, 10); if (*e || !*v) return usage("bad number"); 
                   if (a[1] == 'p') { if (x < 0 || x > 9) return usage("places must be 0-9"); places = (int)x; }
                   else { if (x < 0 || x > 40) return usage("width must be 0-40"); width = (int)x; } }
        } else { char m[64]; snprintf(m, sizeof m, "bad option %s", a); return usage(m); }
    }
    if (sep == dec) return usage("separator equals decimal point");
    char line[256]; int bad = 0;
    while (fgets(line, sizeof line, stdin)) {
        line[strcspn(line, "\r\n")] = 0;
        const char *q = line; while (*q == ' ' || *q == '\t') q++;
        if (!*q) { putchar('\n'); continue; }
        int neg; char ip[200], fp[200];
        if (!parse(line, &neg, ip, fp)) { bad++; emit("?"); continue; }
        if (places >= 0) roundit(ip, fp, places);
        int zero = 1; for (char *c = ip; *c; c++) if (*c != '0') zero = 0; for (char *c = fp; *c; c++) if (*c != '0') zero = 0;
        char out[300]; int o = 0;
        if (zero && dash) { emit("-"); continue; }
        if (neg && !zero) out[o++] = paren ? '(' : '-';
        int il = (int)strlen(ip);
        for (int i = 0; i < il; i++) { if (i && (il - i) % 3 == 0) out[o++] = sep; out[o++] = ip[i]; }
        if (fp[0]) { out[o++] = dec; for (char *c = fp; *c; c++) out[o++] = *c; }
        if (neg && !zero && paren) out[o++] = ')';
        out[o] = 0; emit(out);
    }
    return bad ? 1 : 0;
}
