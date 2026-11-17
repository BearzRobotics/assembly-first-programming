/* plug2.c - the DLL that apisurvey loads by name. MinGW-w64 gcc, -O0. */
#include <windows.h>
__declspec(dllexport) int plug2_twice(int x) { return x * 2; }
BOOL WINAPI DllMain(HINSTANCE h, DWORD why, LPVOID r) { (void)h; (void)why; (void)r; return TRUE; }
