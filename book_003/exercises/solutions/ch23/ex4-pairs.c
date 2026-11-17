/* ex4-pairs.c - one consumer, built once per header revision (TAB_DEL is tab_del or tab_remove): used to fill the 4 x 4 table of exercise 4. */
#include <stdio.h>
#include "tab.h"

int main(void)
{
    tab_t *t = NULL;
    tab_open(NULL, &t);
    tab_put(t, "k", "value");
    tab_put(t, "gone", "x");
    TAB_DEL(t, "gone");
    struct { tab_stats st; uint64_t guard; } g = { { 0, 0 }, 0x1111111111111111ull };
    tab_stats_get(t, &g.st);
    printf("version %s\n", tab_version());
    printf("stats: entries %llu, bytes %llu, guard %#llx\n", (unsigned long long)g.st.entries, (unsigned long long)g.st.bytes, (unsigned long long)g.guard);
    tab_close(t);
    return 0;
}
