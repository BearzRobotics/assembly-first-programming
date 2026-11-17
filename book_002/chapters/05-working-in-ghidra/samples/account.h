/* account.h - the record of the ledger sample (Chapter 5). */
#pragma once
typedef struct {
    unsigned id;
    int balance;            /* in cents */
    unsigned short flags;   /* bit 0: frozen */
    char name[12];
} account_t;                /* 4 + 4 + 2 + 12 = 22 bytes of fields, 24 with padding */
