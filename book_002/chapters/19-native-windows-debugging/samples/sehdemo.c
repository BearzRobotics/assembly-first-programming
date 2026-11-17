/* sehdemo.c - structured exception handling (__try / __except), the Microsoft way, compiled by clang for x86_64-pc-windows-msvc.
   Needs -fms-extensions -fexceptions -fasync-exceptions: without the last flag clang assumes that only a CALL can raise an exception
   and drops the handler, so an access violation in plain code is not caught. The program prints the exception code that the filter saw. */
typedef void *HANDLE;
typedef unsigned long DWORD;
__declspec(dllimport) HANDLE __stdcall GetStdHandle(DWORD which);
__declspec(dllimport) int __stdcall WriteFile(HANDLE h, const void *buf, DWORD n, DWORD *written, void *overlapped);
__declspec(dllimport) void __stdcall ExitProcess(unsigned code);

static unsigned long seen;

static int filter(unsigned long code)
{
    seen = code;
    return 1;                       /* EXCEPTION_EXECUTE_HANDLER: run the __except block */
}

static void hex(unsigned long v, char *out)
{
    for (int i = 7; i >= 0; i--, v >>= 4)
        out[i] = "0123456789ABCDEF"[v & 15];
}

void mainCRTStartup(void)
{
    char line[] = "caught 00000000\r\n";
    DWORD n;
    volatile int *p = 0;
    __try {
        *p = 1;
    } __except (filter(__exception_code())) {
        hex(seen, line + 7);
    }
    WriteFile(GetStdHandle((DWORD)-11), line, sizeof line - 1, &n, 0);
    ExitProcess(seen == 0xC0000005ul ? 0 : 1);
}
