/* demo11.c - a consumer written against libtab 1.1 (compile with -Iinclude/v1_1): a table limited to two entries. */
#include <stdio.h>
#include "tab.h"

int main(void)
{
    tab_t *t = NULL;
    tab_options o = TAB_OPTIONS_INIT;
    o.max_entries = 2;
    if (tab_open(&o, &t) != TAB_OK) return 1;
    printf("libtab %s\n", tab_version());
    printf("put a: %s\n", tab_strerror(tab_put(t, "a", "1")));
    printf("put b: %s\n", tab_strerror(tab_put(t, "b", "2")));
    printf("put c: %s\n", tab_strerror(tab_put(t, "c", "3")));
    printf("count: %zu\n", tab_count(t));
    tab_close(t);
    return 0;
}
