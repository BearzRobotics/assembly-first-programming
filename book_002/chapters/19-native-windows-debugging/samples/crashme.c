/* crashme.c - Chapter 19's challenge. Answer key: which inputs make it fail, with which exception, in which function. The reader gets
   only the stripped crashme.exe. A vectored handler reports the exception code and the offset of the faulting instruction. */
#include <windows.h>
#include <stdio.h>
#include <stdlib.h>

static int a = 1, b = 2, c = 3;
static int *slots[4] = { &a, &b, &c, NULL };
static volatile int zero;

static LONG WINAPI report(EXCEPTION_POINTERS *ep)
{
    EXCEPTION_RECORD *r = ep->ExceptionRecord;
    printf("exception %08lX rip=image+0x%llX\n", r->ExceptionCode,
           (unsigned long long)((char *)r->ExceptionAddress - (char *)GetModuleHandleA(NULL)));
    fflush(stdout);
    ExitProcess(2);
    return EXCEPTION_CONTINUE_SEARCH;
}

static int stage_c(int k)
{
    if (k == 3) return *slots[k];            /* a null pointer in the table */
    if (k == 7) return 100 / zero;
    if (k == 9) RaiseException(0xE0000009, 0, 0, NULL);
    return k;
}

static int stage_b(int k) { return stage_c(k) + 1; }
static int stage_a(int k) { return stage_b(k) * 2; }

int main(int argc, char **argv)
{
    AddVectoredExceptionHandler(1, report);
    int k = argc > 1 ? atoi(argv[1]) : 0;
    printf("result %d\n", stage_a(k));
    return 0;
}
