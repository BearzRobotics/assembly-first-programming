#!/usr/bin/env python3
"""imports.py BINARY [GROUP ...] - what does this program ask the C library (and other shared libraries) for, grouped by what it lets the program do.

The dynamic symbol table lists every function a dynamically linked program imports (`nm -D --undefined-only`). The names are the
clearest statement of capabilities a stripped program makes: a program that imports `socket` and `connect` can talk to a network;
one that imports `execve` can start other programs. This script only groups the names; reading them is the analyst's job.
With group names (network, files, processes, environment, memory, text, time, other) only those groups are printed.
A statically linked program has no such table (Chapter 3): there the same question is asked of the strings and the system calls.
"""
import re
import subprocess
import sys

GROUPS = [
    ("network", r"socket|connect|bind|listen|accept|send|recv|getaddrinfo|gethostby|getsockopt|setsockopt|getpeername|getsockname|inet_|htons|ntohs|poll|select|epoll"),
    ("files", r"fopen|fclose|fread|fwrite|fgets|fputs|fseek|ftell|open|openat|close|read|write|stat|unlink|rename|mkdir|opendir|readdir|lseek|fsync|ftruncate"),
    ("processes", r"fork|exec|system|popen|wait|kill|signal|sigaction|raise|exit|abort|getpid|prctl|ptrace"),
    ("environment", r"getenv|setenv|putenv|getcwd|chdir|getuid|geteuid|getpwuid|uname|gethostname|isatty|tcgetattr|ioctl"),
    ("memory", r"malloc|calloc|realloc|free|mmap|munmap|mprotect|memcpy|memmove|memset|memcmp|strdup"),
    ("text", r"str[a-z_]*|sscanf|scanf|printf|fprintf|puts|putchar|fputc|sprintf|snprintf|vsnprintf|atoi|atol|strto[a-z]+|isalpha|isdigit|isspace|toupper|tolower|qsort|bsearch"),
    ("time", r"time|clock|gettimeofday|localtime|gmtime|strftime|nanosleep|sleep|usleep"),
]


def imports(path):
    out = subprocess.run(["nm", "-D", "--undefined-only", path], capture_output=True, text=True).stdout
    names = []
    for line in out.splitlines():
        m = re.match(r"\s*(?:w|U)\s+([A-Za-z0-9_]+)(?:@\S+)?$", line)
        if not m:
            continue
        name = re.sub(r"^__isoc(?:23|99)_", "", m.group(1))     # sscanf is imported as __isoc23_sscanf (glibc's C23 flavour)
        name = re.sub(r"_chk$", "", re.sub(r"^__", "", name))   # printf is imported as __printf_chk (fortified)
        if name in ("libc_start_main", "gmon_start", "cxa_finalize", "stack_chk_fail", "gmon_start__") or name.startswith("_ITM_"):
            continue
        names.append(name)
    return sorted(set(names))


def wrap(group, names, width=100):
    """One group per paragraph, wrapped so that no line is wider than `width`."""
    import textwrap
    return textwrap.fill(" ".join(names), width=width, initial_indent=f"  {group:12} ", subsequent_indent=" " * 15)


if __name__ == "__main__":
    path = sys.argv[1]
    only = sys.argv[2:]
    names = imports(path)
    if not names:
        print(f"{path}: no dynamic imports (statically linked, or not a dynamic ELF file)")
        sys.exit(0)
    print(f"{path}: {len(names)} imported functions")
    left = list(names)
    for group, pattern in GROUPS:
        hit = [n for n in left if re.fullmatch(pattern, n)]
        left = [n for n in left if n not in hit]
        if hit and (not only or group in only):
            print(wrap(group, hit))
    if left and (not only or "other" in only):
        print(wrap("other", left))
