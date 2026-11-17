/* plat_win.c - wcount's platform layer for Windows: the same three functions on top of the Win32 file API. */
#include <windows.h>
#include <fcntl.h>
#include <io.h>
#include <stdio.h>
#include "plat.h"

long plat_read_file(const char *path, char *buf, size_t cap) {
    HANDLE h = CreateFileA(path, GENERIC_READ, FILE_SHARE_READ, NULL, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, NULL);
    if (h == INVALID_HANDLE_VALUE) return -1;
    size_t got = 0;
    for (;;) {
        DWORD n = 0;
        if (!ReadFile(h, buf + got, (DWORD)(cap - got), &n, NULL)) { CloseHandle(h); return -1; }
        if (n == 0 || (got += n) == cap) break;
    }
    CloseHandle(h);
    return (long)got;
}

const char *plat_name(void) { return "windows"; }
void plat_binary_stdout(void) { _setmode(_fileno(stdout), _O_BINARY); }
