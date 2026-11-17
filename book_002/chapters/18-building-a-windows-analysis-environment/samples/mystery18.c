/* mystery18.c - Chapter 18's challenge. The reader gets only the .exe; this file is the answer key and what the checker compares with.
   Nothing here runs a window: the program only needs to LOAD user32 for the imports to be real. */
typedef void *HANDLE;
typedef unsigned long DWORD;
__declspec(dllimport) int __stdcall MessageBoxA(HANDLE owner, const char *text, const char *caption, unsigned type);
__declspec(dllimport) void __stdcall ExitProcess(unsigned code);
__declspec(dllimport) DWORD __stdcall GetTickCount(void);

void WinMainCRTStartup(void)
{
    MessageBoxA(0, "inventory ready", "vault", 0);
    ExitProcess(GetTickCount() == 0xFFFFFFFFu);
}
