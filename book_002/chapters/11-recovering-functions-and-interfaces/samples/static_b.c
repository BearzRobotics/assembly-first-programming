/* static_b.c - the TARGET of the library-identification lab: a different program, statically linked with the SAME C library,
 * and stripped. The reader meets it as a file with no names; static_a is the reference that has them. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static unsigned my_hash(const char *s)          /* this program's own code: nothing in the reference matches it */
{
    unsigned h = 2166136261u;
    for (; *s; s++)
        h = (h ^ (unsigned char)*s) * 16777619u;
    return h;
}

int main(int argc, char **argv)
{
    char buf[32];
    strncpy(buf, argc > 1 ? argv[1] : "default", sizeof buf - 1);
    buf[sizeof buf - 1] = '\0';
    char *dup = strdup(buf);
    int n = atoi(strchr(buf, '=') ? strchr(buf, '=') + 1 : "0");
    printf("%s: %08x %d %s\n", dup, my_hash(buf), n, getenv("HOME") ? "home" : "nohome");
    free(dup);
    return memcmp(buf, "default", 7) != 0;
}
