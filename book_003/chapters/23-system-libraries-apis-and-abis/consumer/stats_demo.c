/* stats_demo.c - written against libtab 1.1: how does it get on with a library whose tab_stats has grown? */
#include <stdio.h>
#include "tab.h"

int main(void)
{
    tab_t *t = NULL;
    tab_open(NULL, &t);
    tab_put(t, "k", "value");                          /* 2 + 6 = 8 bytes of text in the table */
    struct { tab_stats st; uint64_t guard; } g = { { 0, 0 }, 0x1111111111111111ull };
    tab_stats_get(t, &g.st);
    printf("libtab %s: entries %u, bytes %u, guard %#llx\n", tab_version(), g.st.entries, g.st.bytes, (unsigned long long)g.guard);
    tab_close(t);
    return 0;
}
