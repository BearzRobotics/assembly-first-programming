/* ex2-wordcount.c - count the words of standard input with libtab (written against the 1.0 header).
   The table stores each count as a decimal string, so every update is a get, a copy, and a put. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "tab.h"

static int print_entry(const char *key, const char *value, void *user)
{
    (void)user;
    printf("%s %s\n", key, value);
    return 0;
}

int main(void)
{
    tab_t *t = NULL;
    if (tab_open(NULL, &t) != TAB_OK) return 1;
    char word[256];
    while (scanf("%255s", word) == 1) {
        long n = 0;
        const char *old = NULL;
        if (tab_get(t, word, &old) == TAB_OK)
            n = strtol(old, NULL, 10);               /* use the borrowed pointer BEFORE the next put */
        char buf[32];
        snprintf(buf, sizeof buf, "%ld", n + 1);
        if (tab_put(t, word, buf) != TAB_OK) return 1;
    }
    tab_foreach(t, print_entry, NULL);
    tab_close(t);
    return 0;
}
