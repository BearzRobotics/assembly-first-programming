/* unknown20.c - Chapter 20's challenge. The reader gets only the stripped unknown20.exe and observes it (apitrace.py, loadtrace.py, Wine's
   traces); this file is the answer key. Behaviour: two environment variables (the level, and a hold time that keeps the named event alive), a registry value, a file, a named event that makes a second
   copy exit, and a DLL that is loaded only at level 2 or more. MinGW-w64 gcc, -O0, stripped. */
#include <windows.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

int main(void)
{
    char lv[16];
    int level = GetEnvironmentVariableA("UNKNOWN20_LEVEL", lv, sizeof lv) ? atoi(lv) : 1;

    HANDLE once = CreateEventW(NULL, TRUE, FALSE, L"Local\\book2-unknown20");
    if (GetLastError() == ERROR_ALREADY_EXISTS) {
        puts("another copy is running");
        return 3;
    }

    if (GetEnvironmentVariableA("UNKNOWN20_HOLD", lv, sizeof lv))      /* keep the event alive for that many milliseconds */
        Sleep((DWORD)atoi(lv));

    char mode[16] = "quiet";
    HKEY k;
    if (RegOpenKeyExA(HKEY_CURRENT_USER, "Software\\BookTwo\\Unknown", 0, KEY_READ, &k) == ERROR_SUCCESS) {
        DWORD sz = sizeof mode, type;
        RegQueryValueExA(k, "Mode", NULL, &type, (BYTE *)mode, &sz);
        RegCloseKey(k);
    }

    HANDLE f = CreateFileW(L"C:\\ch20-unknown.txt", GENERIC_WRITE, 0, NULL, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, NULL);
    char line[64];
    DWORD n = (DWORD)snprintf(line, sizeof line, "level=%d mode=%s\r\n", level, mode);
    WriteFile(f, line, n, &n, NULL);
    CloseHandle(f);

    if (level >= 2) {
        HMODULE p = LoadLibraryA("plug2.dll");
        if (p) FreeLibrary(p);
    }
    if (!strcmp(mode, "verbose")) printf("unknown20: level %d\n", level);
    CloseHandle(once);
    return level;
}
