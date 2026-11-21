/* greeter.c - a small Windows console program (Chapter 22). Original, deterministic, harmless.
   greeter [NAME]       writes "hello, NAME" (NAME defaults to the value of GREETER_NAME, then to "world"),
                        appends the same line to greeter.log in the current directory, exits with the length of NAME.
   greeter --version    prints the version line. */
#include <windows.h>
#include <string.h>

static void put(HANDLE h, const char *s) {
    DWORD n;
    WriteFile(h, s, (DWORD)strlen(s), &n, NULL);
}

int main(int argc, char **argv) {
    HANDLE out = GetStdHandle(STD_OUTPUT_HANDLE);
    char name[64] = "world";
    if (argc > 1 && strcmp(argv[1], "--version") == 0) {
        put(out, "greeter 1.0 (chapter 22)\r\n");
        return 0;
    }
    if (argc > 1) {
        lstrcpynA(name, argv[1], sizeof name);
    } else {
        char env[64];
        DWORD got = GetEnvironmentVariableA("GREETER_NAME", env, sizeof env);
        if (got > 0 && got < sizeof env) lstrcpynA(name, env, sizeof name);
    }
    char line[128] = "hello, ";
    lstrcatA(line, name);
    lstrcatA(line, "\r\n");
    put(out, line);
    HANDLE log = CreateFileA("greeter.log", FILE_APPEND_DATA, FILE_SHARE_READ, NULL, OPEN_ALWAYS, FILE_ATTRIBUTE_NORMAL, NULL);
    if (log != INVALID_HANDLE_VALUE) {
        put(log, line);
        CloseHandle(log);
    }
    return (int)strlen(name);
}
