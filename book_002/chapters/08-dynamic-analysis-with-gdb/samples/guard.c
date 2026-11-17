/* guard.c - Chapter 8's anti-debugging lab. Refuses to reveal its code while a debugger is attached.
 * ptrace(PTRACE_TRACEME) fails (returns -1) if the process is already being traced, and a process can be traced by only one tracer. */
#include <stdio.h>
#include <sys/ptrace.h>

int main(void) {
    if (ptrace(PTRACE_TRACEME, 0, 0, 0) == -1) {
        puts("debugger detected");
        return 99;
    }
    puts("access code: 4711");
    return 0;
}
