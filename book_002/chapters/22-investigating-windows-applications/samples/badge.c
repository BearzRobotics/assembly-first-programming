/* badge.c - the challenge program of Chapter 22 (answer key). Original, deterministic, harmless.
   Its options are wide (UTF-16) strings and its messages live in the string table of the resource section. */
#include <windows.h>
#include <shellapi.h>
#include <stdio.h>
#include <wchar.h>

static void say(HANDLE out, UINT id, const char *arg) {
    char fmt[128], text[192];
    DWORD n;
    LoadStringA(GetModuleHandleA(NULL), id, fmt, sizeof fmt);
    int len = arg ? snprintf(text, sizeof text, fmt, arg) : snprintf(text, sizeof text, "%s", fmt);
    WriteFile(out, text, (DWORD)len, &n, NULL);
    WriteFile(out, "\r\n", 2, &n, NULL);
}

int main(void) {
    int argc;
    LPWSTR *argv = CommandLineToArgvW(GetCommandLineW(), &argc);
    HANDLE out = GetStdHandle(STD_OUTPUT_HANDLE);
    if (argc < 2) { say(out, 1, NULL); return 1; }
    if (wcscmp(argv[1], L"--list") == 0) { say(out, 3, NULL); return 0; }
    if (wcscmp(argv[1], L"--night") == 0) { say(out, 7, NULL); return 42; }
    if (wcsncmp(argv[1], L"--", 2) == 0) { say(out, 8, NULL); return 2; }
    char name[64];
    WideCharToMultiByte(CP_ACP, 0, argv[1], -1, name, sizeof name, NULL, NULL);
    say(out, 2, name);
    return 0;
}
