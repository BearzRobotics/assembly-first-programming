/* host.c - loads plug.dll at run time (LoadLibraryA, GetProcAddress) and calls it twice. MinGW-w64 gcc, -O0 -g. */
#include <windows.h>
#include <stdio.h>

typedef int (*scale_fn)(int);

int main(void)
{
    HMODULE m = LoadLibraryA("plug.dll");
    if (!m) { puts("host: plug.dll not found"); return 1; }
    scale_fn scale = (scale_fn)(void *)GetProcAddress(m, "plug_scale");
    if (!scale) { puts("host: no plug_scale"); return 1; }
    int a = scale(4);
    int b = scale(5);
    printf("host: scale(4)=%d scale(5)=%d\n", a, b);
    FreeLibrary(m);
    return 0;
}
