/* tally.c - Chapter 8's first lab. Reads "name score" lines and prints the best scores.
 *   tally [-q] [-t N] [FILE]       (reads standard input if there is no FILE)
 * A hidden extra: if the environment variable TALLY_AUDIT is set, it also prints how many lines it read and skipped.
 * The reader meets only the stripped binary; this source is the answer key. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

struct entry { char name[24]; int score; };

static int by_score(const void *a, const void *b) {
    const struct entry *x = a, *y = b;
    return y->score - x->score;                       /* highest first */
}

static void usage(void) {
    fprintf(stderr, "usage: tally [-q] [-t N] [FILE]\n");
    exit(2);
}

int main(int argc, char **argv) {
    int top = 3, quiet = 0, i;
    const char *path = NULL;
    for (i = 1; i < argc; i++) {
        if (strcmp(argv[i], "-q") == 0) quiet = 1;
        else if (strcmp(argv[i], "-t") == 0 && i + 1 < argc) top = atoi(argv[++i]);
        else if (argv[i][0] == '-') usage();
        else path = argv[i];
    }
    FILE *in = path ? fopen(path, "r") : stdin;
    if (!in) { perror("tally"); return 1; }

    struct entry list[64];
    int n = 0, skipped = 0;
    char line[128];
    while (fgets(line, sizeof line, in) && n < 64) {
        char name[24];
        int score;
        if (sscanf(line, "%23s %d", name, &score) == 2) {
            strcpy(list[n].name, name);
            list[n].score = score;
            n++;
        } else {
            skipped++;
        }
    }
    qsort(list, n, sizeof list[0], by_score);
    if (!quiet) printf("best %d of %d scores:\n", top, n);
    for (i = 0; i < n && i < top; i++) printf("%d. %s %d\n", i + 1, list[i].name, list[i].score);
    if (getenv("TALLY_AUDIT")) fprintf(stderr, "audit: read %d, skipped %d\n", n, skipped);
    return 0;
}
