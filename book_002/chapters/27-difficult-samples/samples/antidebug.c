/* antidebug.c - three ways a program can notice that it is being watched. Written for this book; harmless: it prints text.
   (Chapter 9 showed the first one alone.)  Run normally it prints a token. Under a debugger or a tracer it refuses. */
#include <stdio.h>
#include <string.h>
#include <stdlib.h>
#include <unistd.h>
#include <sys/ptrace.h>

/* 1: a process can have only one tracer; if PTRACE_TRACEME fails, somebody already is one */
__attribute__((noinline)) int check_traceme(void) { return ptrace(PTRACE_TRACEME, 0, 0, 0) == -1; }

/* 2: the kernel says who traces us, in /proc/self/status: "TracerPid: 0" when nobody does */
__attribute__((noinline)) int check_tracerpid(void) {
    FILE *f = fopen("/proc/self/status", "r");
    char line[256];
    int pid = 0;
    if (!f) return 0;
    while (fgets(line, sizeof line, f))
        if (sscanf(line, "TracerPid: %d", &pid) == 1) break;
    fclose(f);
    return pid != 0;
}

/* 3: who started us? a debugger or tracer is often the parent process */
__attribute__((noinline)) int check_parent(void) {
    char path[64], name[64] = "";
    snprintf(path, sizeof path, "/proc/%d/comm", (int)getppid());
    FILE *f = fopen(path, "r");
    if (!f) return 0;
    if (fgets(name, sizeof name, f)) name[strcspn(name, "\n")] = 0;
    fclose(f);
    return !strcmp(name, "gdb") || !strcmp(name, "strace") || !strcmp(name, "ltrace") || !strcmp(name, "lldb");
}

int main(void) {
    /* the order matters: a successful PTRACE_TRACEME makes our parent our tracer, so asking /proc afterwards would always say "watched" */
    int b = check_tracerpid(), c = check_parent(), a = check_traceme();
    if (a || b || c) { printf("watched (%d%d%d): refusing to continue\n", a, b, c); return 99; }
    puts("clean: token=ZX-4711");
    return 0;
}
