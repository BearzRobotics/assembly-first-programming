/* guard2.c - Chapter 8's independent challenge. Two checks: ptrace, and the TracerPid line of /proc/self/status
 * (the kernel writes the pid of the tracing process there, 0 if there is none). Prints the code only if both say "no debugger". */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ptrace.h>

static int traced_by_proc(void) {
    FILE *f = fopen("/proc/self/status", "r");
    char line[128];
    int pid = 0;
    while (f && fgets(line, sizeof line, f))
        if (strncmp(line, "TracerPid:", 10) == 0) pid = atoi(line + 10);
    if (f) fclose(f);
    return pid != 0;
}

int main(void) {
    if (traced_by_proc()) { puts("debugger detected (proc)"); return 98; }
    if (ptrace(PTRACE_TRACEME, 0, 0, 0) == -1) { puts("debugger detected (ptrace)"); return 99; }
    puts("access code: 2718");
    return 0;
}
