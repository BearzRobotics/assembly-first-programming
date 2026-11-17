/* hello_mingw.c - the same idea with a C runtime: built by the MinGW-w64 cross compiler (gcc 13-win32), which links the program
   against msvcrt.dll and produces DWARF debug information inside the PE file, not a PDB. */
#include <stdio.h>

int add(int a, int b) { return a + b; }

int main(void)
{
    printf("hello_mingw: 1 + 2 = %d\n", add(1, 2));
    return 0;
}
