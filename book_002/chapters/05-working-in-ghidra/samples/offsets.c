/* offsets.c - what the C compiler says about account_t: the check for the structure the reader builds in Ghidra. */
#include <stddef.h>
#include <stdio.h>
#include "account.h"

int main(void)
{
    printf("sizeof(account_t) = %zu\n", sizeof(account_t));
    printf("id      offset %zu size %zu\n", offsetof(account_t, id), sizeof(((account_t *)0)->id));
    printf("balance offset %zu size %zu\n", offsetof(account_t, balance), sizeof(((account_t *)0)->balance));
    printf("flags   offset %zu size %zu\n", offsetof(account_t, flags), sizeof(((account_t *)0)->flags));
    printf("name    offset %zu size %zu\n", offsetof(account_t, name), sizeof(((account_t *)0)->name));
    return 0;
}
