/* flow.c - the lab program of Chapter 12: one control-flow idea per function. The reader works from the stripped binary. */
#include <setjmp.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define NOINLINE __attribute__((noinline))

/* ---- loops and branches -------------------------------------------------------------------------------------------------------- */
NOINLINE int collatz_steps(unsigned n)            /* a loop whose exit depends on the data */
{
    int steps = 0;
    while (n != 1) {
        n = (n & 1) ? 3 * n + 1 : n / 2;
        steps++;
    }
    return steps;
}

NOINLINE int first_negative(const int *v, int n)  /* a loop with an early exit */
{
    for (int i = 0; i < n; i++)
        if (v[i] < 0)
            return i;
    return -1;
}

NOINLINE int classify(int x)                      /* a chain of branches: three outcomes */
{
    if (x < 0)
        return -1;
    if (x == 0)
        return 0;
    return x > 100 ? 2 : 1;
}

/* ---- a dispatch table ---------------------------------------------------------------------------------------------------------- */
static int op_add(int a) { return a + 10; }
static int op_mul(int a) { return a * 3; }
static int op_neg(int a) { return -a; }
static int op_sq(int a) { return a * a; }

NOINLINE int run_op(unsigned op, int arg)         /* an array of function pointers, indexed by the command */
{
    static int (*const table[4])(int) = {op_add, op_mul, op_neg, op_sq};
    if (op >= 4)
        return -999;
    return table[op](arg);
}

/* ---- a state machine, written twice -------------------------------------------------------------------------------------------- */
/* parses "key=value;" with states 0 START, 1 KEY, 2 VALUE, 3 DONE, 4 BAD; returns the final state and counts value digits in *digits */
enum { ST_START, ST_KEY, ST_VALUE, ST_DONE, ST_BAD };

NOINLINE int parse_switch(const char *s, int *digits)
{
    int st = ST_START;
    *digits = 0;
    for (; *s && st != ST_DONE && st != ST_BAD; s++) {
        char c = *s;
        switch (st) {
        case ST_START:
            st = (c >= 'a' && c <= 'z') ? ST_KEY : ST_BAD;
            break;
        case ST_KEY:
            if (c == '=')
                st = ST_VALUE;
            else if (!(c >= 'a' && c <= 'z'))
                st = ST_BAD;
            break;
        case ST_VALUE:
            if (c >= '0' && c <= '9')
                (*digits)++;
            else if (c == ';')
                st = ST_DONE;
            else
                st = ST_BAD;
            break;
        }
    }
    return st;
}

/* the same machine as a table: next_state[state][class of the character], classes 0 letter 1 '=' 2 digit 3 ';' 4 other */
static const unsigned char next_state[3][5] = {
    /* START */ {ST_KEY, ST_BAD, ST_BAD, ST_BAD, ST_BAD},
    /* KEY   */ {ST_KEY, ST_VALUE, ST_BAD, ST_BAD, ST_BAD},
    /* VALUE */ {ST_BAD, ST_BAD, ST_VALUE, ST_DONE, ST_BAD},
};

NOINLINE int parse_table(const char *s, int *digits)
{
    int st = ST_START;
    *digits = 0;
    for (; *s && st < ST_DONE; s++) {
        char c = *s;
        int cls = (c >= 'a' && c <= 'z') ? 0 : c == '=' ? 1 : (c >= '0' && c <= '9') ? 2 : c == ';' ? 3 : 4;
        st = next_state[st][cls];
        if (st == ST_VALUE && cls == 2)
            (*digits)++;
    }
    return st;
}

/* ---- error handling and cleanup ------------------------------------------------------------------------------------------------ */
NOINLINE int load_first_line(const char *path, char *out, size_t cap)   /* a goto ladder: each failure undoes only what was done so far */
{
    int rc = -1;
    FILE *f = fopen(path, "r");
    if (!f)
        goto fail_open;
    char *buf = malloc(256);
    if (!buf)
        goto fail_alloc;
    if (!fgets(buf, 256, f)) {
        rc = -2;
        goto fail_read;
    }
    buf[strcspn(buf, "\n")] = 0;
    if (strlen(buf) >= cap) {
        rc = -3;
        goto fail_read;
    }
    strcpy(out, buf);
    rc = 0;
fail_read:
    free(buf);
fail_alloc:
    fclose(f);
fail_open:
    return rc;
}

/* ---- recursion ----------------------------------------------------------------------------------------------------------------- */
NOINLINE long fib(int n)                          /* two recursive calls */
{
    return n < 2 ? n : fib(n - 1) + fib(n - 2);
}

NOINLINE unsigned gcd_rec(unsigned a, unsigned b) /* a tail call: at -O2 the compiler turns it into a loop */
{
    return b ? gcd_rec(b, a % b) : a;
}

/* ---- setjmp / longjmp ---------------------------------------------------------------------------------------------------------- */
static jmp_buf env;

static void bad_digit(void) { longjmp(env, 1); }

NOINLINE int parse_or_minus1(const char *s)       /* "try ... catch" in C */
{
    int v = 0;
    if (setjmp(env))
        return -1;
    for (; *s; s++) {
        if (*s < '0' || *s > '9')
            bad_digit();
        v = v * 10 + (*s - '0');
    }
    return v;
}

/* ---- global state, initialization and cleanup, a signal handler ---------------------------------------------------------------- */
static int calls;                                 /* .bss */
static int limit = 3;                             /* .data */
static volatile sig_atomic_t got_signal;

static void on_usr1(int sig) { got_signal = sig; }

__attribute__((constructor)) static void start_up(void) { limit += 1; }
__attribute__((destructor)) static void shut_down(void) { puts("shut down"); }
static void at_exit_report(void) { printf("calls %d\n", calls); }

NOINLINE int counted_call(int x)
{
    if (calls >= limit)
        return -1;
    calls++;
    return x * 2;
}

/* ---- a callback ---------------------------------------------------------------------------------------------------------------- */
static int by_value(const void *a, const void *b) { return *(const int *)a - *(const int *)b; }

int main(void)
{
    atexit(at_exit_report);
    signal(SIGUSR1, on_usr1);
    printf("collatz %d\n", collatz_steps(27));
    int v[6] = {4, 8, -2, 7, -9, 1};
    printf("first_negative %d\n", first_negative(v, 6));
    printf("classify %d %d %d %d\n", classify(-5), classify(0), classify(7), classify(700));
    printf("run_op %d %d %d %d %d\n", run_op(0, 5), run_op(1, 5), run_op(2, 5), run_op(3, 5), run_op(9, 5));
    int d, st;
    st = parse_switch("abc=123;", &d);
    printf("parse_switch %d %d\n", st, d);
    st = parse_table("abc=123;", &d);
    printf("parse_table  %d %d\n", st, d);
    st = parse_switch("ab1=2;", &d);
    printf("parse_switch %d\n", st);
    char line[32];
    FILE *in = fopen("flow-input.txt", "w");
    fputs("first line\nsecond\n", in);
    fclose(in);
    int r1 = load_first_line("/nonexistent", line, sizeof line);
    int r2 = load_first_line("flow-input.txt", line, 4);
    int r3 = load_first_line("flow-input.txt", line, sizeof line);
    printf("load_first_line %d %d %d \"%s\"\n", r1, r2, r3, line);
    remove("flow-input.txt");
    printf("fib %ld gcd %u\n", fib(15), gcd_rec(84, 36));
    printf("parse_or_minus1 %d %d\n", parse_or_minus1("1234"), parse_or_minus1("12x4"));
    for (int i = 0; i < 6; i++)
        counted_call(i);
    printf("limit %d calls %d\n", limit, calls);
    raise(SIGUSR1);
    printf("signal %d\n", got_signal);
    qsort(v, 6, sizeof v[0], by_value);
    printf("sorted %d %d %d %d %d %d\n", v[0], v[1], v[2], v[3], v[4], v[5]);
    return 0;
}
