/* challenge-consumer.c - a program that uses the new function (compile with the 1.3 header). */
#include <stdio.h>
#include "tab.h"

int main(void)
{
    tab_t *t = NULL;
    tab_open(NULL, &t);
    tab_put(t, "a", "1");
    tab_put(t, "b", "2");
    printf("libtab %s: %zu entries\n", tab_version(), tab_count(t));
    tab_clear(t);
    printf("after tab_clear: %zu entries\n", tab_count(t));
    tab_put(t, "c", "3");
    printf("after one more put: %zu entries\n", tab_count(t));
    tab_close(t);
    return 0;
}
