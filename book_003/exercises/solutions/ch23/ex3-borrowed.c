/* ex3-borrowed.c - the bug: a borrowed pointer used after the table changed. */
#include <stdio.h>
#include "tab.h"

int main(void)
{
    tab_t *t = NULL;
    tab_open(NULL, &t);
    tab_put(t, "k", "first");
    const char *v = NULL;
    tab_get(t, "k", &v);                 /* v points INTO the table */
    tab_put(t, "k", "second-value");     /* replaces the value: the library frees what v points to */
    printf("%s\n", v);                   /* use after free */
    tab_close(t);
    return 0;
}
