/* faults.c - three ways to make a Windows program raise an exception, and a vectored exception handler that reports it.
   faults av     write to address 0           -> 0xC0000005 EXCEPTION_ACCESS_VIOLATION
   faults div0   integer division by zero      -> 0xC0000094 EXCEPTION_INT_DIVIDE_BY_ZERO
   faults raise  RaiseException(0xE0001234)    -> a code of the program's own
   The handler prints the code, the access (for a violation) and the faulting instruction's offset from the image base, then ends the
   process with status 2. MinGW-w64 gcc, -O0 -g. */
#include <windows.h>
#include <stdio.h>
#include <string.h>

static LONG WINAPI report(EXCEPTION_POINTERS *ep)
{
    EXCEPTION_RECORD *r = ep->ExceptionRecord;
    char line[128];
    int n = snprintf(line, sizeof line, "exception %08lX flags %lu rip=image+0x%llX", r->ExceptionCode, r->ExceptionFlags,
                     (unsigned long long)((char *)r->ExceptionAddress - (char *)GetModuleHandleA(NULL)));
    if (r->ExceptionCode == EXCEPTION_ACCESS_VIOLATION)
        n += snprintf(line + n, sizeof line - n, " %s address 0x%llX", r->ExceptionInformation[0] ? "write to" : "read from",
                      (unsigned long long)r->ExceptionInformation[1]);
    n += snprintf(line + n, sizeof line - n, "\r\n");
    DWORD w;
    WriteFile(GetStdHandle(STD_OUTPUT_HANDLE), line, (DWORD)n, &w, NULL);
    ExitProcess(2);
    return EXCEPTION_CONTINUE_SEARCH;
}

int crash_write(void)
{
    volatile int *p = NULL;
    *p = 1;
    return 0;
}

int crash_divide(int d)
{
    volatile int zero = d;
    return 100 / zero;
}

int main(int argc, char **argv)
{
    AddVectoredExceptionHandler(1, report);
    if (argc < 2) return 1;
    if (!strcmp(argv[1], "av")) return crash_write();
    if (!strcmp(argv[1], "div0")) return crash_divide(0);
    if (!strcmp(argv[1], "raise")) RaiseException(0xE0001234, 0, 0, NULL);
    return 1;
}
