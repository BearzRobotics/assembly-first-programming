/* ex3-fixed.c - the fix: look the value up again after the change (or copy it before). */
#include <stdio.h>
#include "tab.h"

int main(void)
{
    tab_t *t = NULL;
    tab_open(NULL, &t);
    tab_put(t, "k", "first");
    tab_put(t, "k", "second-value");
    const char *v = NULL;
    tab_get(t, "k", &v);                 /* after the last change */
    printf("%s\n", v);
    tab_close(t);
    return 0;
}
