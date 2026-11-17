/* shim_getenv.c: a shared library that logs the name of every environment variable the program asks for, then asks the real getenv. */
#define _GNU_SOURCE
#include <dlfcn.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>

char *getenv(const char *name) {
    static char *(*real)(const char *);
    if (!real) real = (char *(*)(const char *))dlsym(RTLD_NEXT, "getenv");
    char line[200];
    int n = snprintf(line, sizeof line, "getenv(\"%s\")\n", name);
    write(2, line, (size_t)n);
    return real(name);
}
