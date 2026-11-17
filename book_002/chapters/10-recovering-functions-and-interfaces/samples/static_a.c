/* static_a.c - the REFERENCE program for the library-identification lab: statically linked, built with symbols.
 * It uses some of the C library; the library's functions arrive in the file under their own names. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static int cmp_int(const void *a, const void *b) { return *(const int *)a - *(const int *)b; }

int main(int argc, char **argv)
{
    int v[6] = { 5, 3, 9, 1, 7, argc };
    qsort(v, 6, sizeof v[0], cmp_int);
    char *copy = malloc(64);
    snprintf(copy, 64, "%d-%d-%d", v[0], v[1], v[5]);
    printf("%s %zu %ld\n", copy, strlen(copy), strtol(argv[0] + strlen(argv[0]) - 1, NULL, 16));
    free(copy);
    return 0;
}
