/* selfmod.c - runtime code generation. The function that checks the key is not in the file as code: it is stored as masked data,
   decoded into a fresh page of memory at run time, made executable, and called through a pointer. Written for this book; harmless. */
#include <stdio.h>
#include <string.h>
#include <sys/mman.h>
#include "payload.h"

int main(int argc, char **argv) {
    if (argc < 2) { puts("usage: selfmod KEY"); return 2; }
    unsigned char *page = mmap(0, 4096, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
    if (page == MAP_FAILED) return 3;
    for (unsigned i = 0; i < sizeof blob; i++) page[i] = blob[i] ^ 0x5c;      /* decode */
    mprotect(page, 4096, PROT_READ | PROT_EXEC);                               /* writable -> executable */
    int (*hash)(const char *) = (int (*)(const char *))page;
    if (hash(argv[1]) == 0x8f6a7aff && strlen(argv[1]) == 8) { puts("selfmod: key accepted"); return 0; }
    puts("selfmod: key refused");
    return 1;
}
