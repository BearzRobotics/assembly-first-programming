/* ledger.c - the sample of Chapter 5: a tiny account ledger. The reader works from the binary; this source is the answer key. */
#include <stdio.h>
#include <string.h>

#include "account.h"

static account_t accounts[4] = {
    {101, 5000, 0, "alice"},
    {102, 120, 1, "bob"},
    {103, 99999, 0, "carol"},
    {104, 0, 0, "dave"},
};

__attribute__((noinline)) unsigned checksum(const char *s)
{
    unsigned h = 5381;
    while (*s)
        h = h * 33 + (unsigned char)*s++;
    return h;
}

__attribute__((noinline)) account_t *find_account(unsigned id)
{
    for (int i = 0; i < 4; i++)
        if (accounts[i].id == id)
            return &accounts[i];
    return 0;
}

__attribute__((noinline)) int apply_fee(account_t *a, int percent)
{
    if (a->flags & 1) {
        puts("Account frozen");
        return -2;
    }
    int fee = a->balance * percent / 100;
    if (a->balance < fee) {
        puts("Insufficient funds");
        return -1;
    }
    a->balance -= fee;
    return fee;
}

int main(void)
{
    static const unsigned ids[] = {101, 102, 103, 104, 999};
    for (int i = 0; i < 5; i++) {
        account_t *a = find_account(ids[i]);
        if (!a) {
            printf("%u: no such account\n", ids[i]);
            continue;
        }
        int fee = apply_fee(a, 10);
        printf("%s (%08x): fee %d, balance %d\n", a->name, checksum(a->name), fee, a->balance);
    }
    return 0;
}
