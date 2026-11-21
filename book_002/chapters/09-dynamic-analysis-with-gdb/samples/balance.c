/* balance.c - Chapter 9's watchpoint lab. A tiny account simulator that prints its balance at the end.
 * One of its functions changes the balance without the user's input. The reader finds out which with a watchpoint.
 * Not position independent (-no-pie) so that the address of `balance` is the same in the file and in the process. */
#include <stdio.h>

int balance = 1000;
static int fee_count;

static void deposit(int n)  { balance += n; }
static void withdraw(int n) { balance -= n; }
static void month_end(void) {
    fee_count++;
    if (balance < 2000) balance -= 5;                /* the hidden maintenance fee */
}

int main(void) {
    deposit(500);
    withdraw(200);
    month_end();
    deposit(1000);
    month_end();
    withdraw(50);
    month_end();
    printf("final balance: %d (after %d months)\n", balance, fee_count);
    return 0;
}
