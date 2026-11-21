/* helper.c - helper.dll (Chapter 22): one exported function. */
#include <windows.h>
__declspec(dllexport) int helper_scale(int x) { return x * 10 + 3; }
