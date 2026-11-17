/* plug2b.c - a DIFFERENT DLL with the same file name and export as plug2.dll (it triples instead of doubling), built into a decoy directory
   to show which copy a LoadLibrary("plug2.dll") picks. MinGW-w64 gcc, -O0. */
#include <windows.h>
__declspec(dllexport) int plug2_twice(int x) { return x * 3; }
BOOL WINAPI DllMain(HINSTANCE h, DWORD why, LPVOID r) { (void)h; (void)why; (void)r; return TRUE; }
