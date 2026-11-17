/* abi_layout.c - print the layout of libtab's public structures as ONE header describes them.
   Compile once per revision: gcc -Iinclude/vX_Y [-DWITH_MAX] consumer/abi_layout.c */
#include <stdio.h>
#include <stddef.h>
#include "tab.h"

int main(void)
{
    printf("tab_options.size %zu\n", sizeof(tab_options));
    printf("tab_options.alloc.offset %zu\n", offsetof(tab_options, alloc));
    printf("tab_options.release.offset %zu\n", offsetof(tab_options, release));
#ifdef WITH_MAX
    printf("tab_options.max_entries.offset %zu\n", offsetof(tab_options, max_entries));
#endif
    printf("tab_stats.size %zu\n", sizeof(tab_stats));
    printf("tab_stats.bytes.offset %zu\n", offsetof(tab_stats, bytes));
    return 0;
}
