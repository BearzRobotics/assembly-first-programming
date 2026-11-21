/* hello_msvc.c: a PE built for the x86_64-pc-windows-msvc target by clang and lld-link, with no Windows SDK and no C runtime:
   the three kernel32 functions are declared by hand and the import library is made from kernel32.def by llvm-dlltool. */
typedef void *HANDLE;
typedef unsigned long DWORD;
__declspec(dllimport) HANDLE __stdcall GetStdHandle(DWORD);
__declspec(dllimport) int __stdcall WriteFile(HANDLE, const void *, DWORD, DWORD *, void *);
__declspec(dllimport) void __stdcall ExitProcess(unsigned);

static const char msg[] = "hello from clang, lld-link, msvc target\r\n";

void mainCRTStartup(void) {
    DWORD n;
    WriteFile(GetStdHandle((DWORD)-11), msg, sizeof msg - 1, &n, 0);
    ExitProcess(0);
}
