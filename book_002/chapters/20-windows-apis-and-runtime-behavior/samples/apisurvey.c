/* apisurvey.c - one small program that uses each family of the Windows API that Chapter 20 studies: files, the registry, processes,
   handles, and DLL loading. It prints one line per step, so every claim of the chapter has an output. MinGW-w64 gcc, -O0.
   It touches only C:\ch20-note.txt and HKCU\Software\BookTwo\Ch20, and removes both before it ends. */
#include <windows.h>
#include <stdio.h>
#include <string.h>

static const char *base(const char *path)
{
    const char *p = strrchr(path, '\\');
    return p ? p + 1 : path;
}

int main(int argc, char **argv)
{
    char exe[MAX_PATH];
    GetModuleFileNameA(NULL, exe, sizeof exe);

    if (argc > 1 && !strcmp(argv[1], "child")) {          /* the process-creation step starts this program again */
        printf("child: running\n");
        return 7;
    }

    /* 1. files */
    HANDLE f = CreateFileW(L"C:\\ch20-note.txt", GENERIC_READ | GENERIC_WRITE, 0, NULL, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, NULL);
    DWORD n;
    WriteFile(f, "hello, handles", 14, &n, NULL);
    SetFilePointer(f, 0, NULL, FILE_BEGIN);
    char buf[32] = { 0 };
    ReadFile(f, buf, sizeof buf - 1, &n, NULL);
    printf("file: wrote 14 bytes, read back %lu: \"%s\", size %lu\n", n, buf, GetFileSize(f, NULL));
    printf("file: handle value is a multiple of 4: %s\n", ((ULONG_PTR)f & 3) == 0 ? "yes" : "no");

    /* 2. handles: a duplicate is a second handle to the same object */
    HANDLE d;
    DuplicateHandle(GetCurrentProcess(), f, GetCurrentProcess(), &d, 0, FALSE, DUPLICATE_SAME_ACCESS);
    printf("handle: duplicate differs from original: %s; both reach the file: size %lu\n", d != f ? "yes" : "no", GetFileSize(d, NULL));
    CloseHandle(d);
    printf("handle: after closing the duplicate, the original still works: size %lu\n", GetFileSize(f, NULL));
    CloseHandle(f);
    DWORD size_after = GetFileAttributesW(L"C:\\ch20-note.txt");
    printf("file: attributes after close: %s\n", size_after != INVALID_FILE_ATTRIBUTES ? "file exists" : "missing");
    DeleteFileW(L"C:\\ch20-note.txt");
    printf("file: after delete, attributes: %s\n", GetFileAttributesW(L"C:\\ch20-note.txt") == INVALID_FILE_ATTRIBUTES ? "missing" : "exists");

    /* 3. registry */
    HKEY k;
    RegCreateKeyExA(HKEY_CURRENT_USER, "Software\\BookTwo\\Ch20", 0, NULL, 0, KEY_ALL_ACCESS, NULL, &k, NULL);
    DWORD answer = 42;
    RegSetValueExA(k, "Answer", 0, REG_DWORD, (const BYTE *)&answer, sizeof answer);
    RegSetValueExA(k, "Name", 0, REG_SZ, (const BYTE *)"reverse", 8);
    DWORD got = 0, sz = sizeof got, type = 0;
    RegQueryValueExA(k, "Answer", NULL, &type, (BYTE *)&got, &sz);
    printf("registry: Answer = %lu (type %lu = REG_DWORD)\n", got, type);
    char name[32];
    sz = sizeof name;
    RegQueryValueExA(k, "Name", NULL, &type, (BYTE *)name, &sz);
    printf("registry: Name = \"%s\" (type %lu = REG_SZ)\n", name, type);
    RegCloseKey(k);
    RegDeleteKeyA(HKEY_CURRENT_USER, "Software\\BookTwo\\Ch20");
    RegDeleteKeyA(HKEY_CURRENT_USER, "Software\\BookTwo");

    /* 4. processes */
    char cmd[MAX_PATH + 16];
    snprintf(cmd, sizeof cmd, "\"%s\" child", exe);
    STARTUPINFOA si = { sizeof si };
    PROCESS_INFORMATION pi;
    if (CreateProcessA(NULL, cmd, NULL, NULL, FALSE, 0, NULL, NULL, &si, &pi)) {
        WaitForSingleObject(pi.hProcess, 20000);
        DWORD code = 0;
        GetExitCodeProcess(pi.hProcess, &code);
        printf("process: child %s exited with status %lu\n", base(exe), code);
        CloseHandle(pi.hThread);
        CloseHandle(pi.hProcess);
    }

    /* 5. DLL loading */
    HMODULE k32 = GetModuleHandleA("kernel32.dll");
    printf("dll: kernel32.dll is already loaded: %s\n", k32 ? "yes" : "no");
    HMODULE p = LoadLibraryA("plug2.dll");
    printf("dll: LoadLibrary(\"plug2.dll\") %s\n", p ? "found it" : "failed");
    if (p) {
        int (*fn)(int) = (int (*)(int))(void *)GetProcAddress(p, "plug2_twice");
        printf("dll: plug2_twice(21) = %d\n", fn ? fn(21) : -1);
        char path[MAX_PATH];
        GetModuleFileNameA(p, path, sizeof path);
        printf("dll: loaded from a file called %s\n", base(path));
        FreeLibrary(p);
    }
    return 0;
}
