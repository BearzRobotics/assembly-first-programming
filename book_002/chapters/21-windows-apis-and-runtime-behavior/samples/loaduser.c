/* loaduser.c - loads USER32 at run time and says so. Used to see, with Wine's loader trace, what loading the window system's DLL pulls in.
   MinGW-w64 gcc, -O0. */
#include <windows.h>
#include <stdio.h>

int main(void)
{
    HMODULE u = LoadLibraryA("user32.dll");
    printf("user32.dll %s\n", u ? "loaded" : "not loaded");
    return 0;
}
