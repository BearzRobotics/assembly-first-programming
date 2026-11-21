/* plug.c - a tiny DLL for the "debugging DLLs" section: two exported functions. MinGW-w64 gcc, -O0 -g. */
#include <windows.h>

static int calls;

__declspec(dllexport) int plug_scale(int x)
{
    calls++;
    return x * 10 + calls;
}

__declspec(dllexport) int plug_calls(void)
{
    return calls;
}

BOOL WINAPI DllMain(HINSTANCE h, DWORD reason, LPVOID reserved)
{
    (void)h; (void)reserved;
    if (reason == DLL_PROCESS_ATTACH) calls = 0;
    return TRUE;
}
