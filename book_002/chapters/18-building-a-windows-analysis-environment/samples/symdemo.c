/* symdemo.c - the smallest useful Windows program for Chapter 18: no C runtime, three imports from KERNEL32, three functions of
   our own. Built by clang for x86_64-pc-windows-msvc and linked by lld-link (see the Makefile); the Makefile makes the import
   library kernel32.lib from kernel32.def, because there is no Windows SDK on this machine. */
typedef void *HANDLE;
typedef unsigned long DWORD;
__declspec(dllimport) HANDLE __stdcall GetStdHandle(DWORD which);
__declspec(dllimport) int __stdcall WriteFile(HANDLE h, const void *buf, DWORD n, DWORD *written, void *overlapped);
__declspec(dllimport) void __stdcall ExitProcess(unsigned code);

static const char banner[] = "symdemo: checksum of \"PE\" is ";

int add(int a, int b) { return a + b; }

unsigned checksum(const unsigned char *p, int n)
{
    unsigned s = 0;
    for (int i = 0; i < n; i++)
        s = s * 31 + p[i];
    return s;
}

static int to_decimal(unsigned v, char *out)
{
    char tmp[12];
    int n = 0, len = 0;
    do { tmp[n++] = (char)('0' + v % 10); v /= 10; } while (v);
    while (n) out[len++] = tmp[--n];
    out[len++] = '\r';
    out[len++] = '\n';
    return len;
}

void mainCRTStartup(void)
{
    char line[16];
    DWORD written;
    unsigned c = checksum((const unsigned char *)"PE", 2);
    int n = to_decimal(c, line);
    HANDLE out = GetStdHandle((DWORD)-11);
    WriteFile(out, banner, sizeof banner - 1, &written, 0);
    WriteFile(out, line, (DWORD)n, &written, 0);
    ExitProcess((unsigned)add(1, 2));
}
