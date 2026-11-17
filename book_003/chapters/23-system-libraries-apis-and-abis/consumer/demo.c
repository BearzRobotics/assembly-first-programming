/* demo.c - a consumer written against libtab 1.0 (compile with -Iinclude/v1_0). */
#include <stdio.h>
#include <stdlib.h>
#include "tab.h"

static int allocs, frees;
static void *counting_alloc(size_t n) { allocs++; return malloc(n); }
static void counting_free(void *p) { if (p) frees++; free(p); }

static int show(const char *key, const char *value, void *user)
{
    (*(int *)user)++;
    printf("  %s = %s\n", key, value);
    return 0;
}

int main(void)
{
    printf("libtab %s\n", tab_version());
    tab_t *t = NULL;
    tab_options o = TAB_OPTIONS_INIT;
    o.alloc = counting_alloc;
    o.release = counting_free;
    int rc = tab_open(&o, &t);
    if (rc != TAB_OK) { printf("open: %s\n", tab_strerror(rc)); return 1; }

    tab_put(t, "colour", "green");
    tab_put(t, "shape", "round");
    tab_put(t, "size", "small");
    tab_put(t, "colour", "blue");                      /* replaces the value */

    const char *v = NULL;
    rc = tab_get(t, "colour", &v);
    printf("get colour: %s (%s)\n", v, tab_strerror(rc));
    rc = tab_get(t, "weight", &v);
    printf("get weight: %s\n", tab_strerror(rc));

    int seen = 0;
    printf("entries:\n");
    tab_foreach(t, show, &seen);

    tab_stats st;
    tab_stats_get(t, &st);
    printf("stats: %u entries, %u bytes\n", st.entries, st.bytes);

    tab_del(t, "shape");
    tab_stats_get(t, &st);
    printf("after del: %u entries, %u bytes\n", st.entries, st.bytes);

    tab_close(t);
    printf("allocator calls: %d allocs, %d frees\n", allocs, frees);
    return 0;
}
