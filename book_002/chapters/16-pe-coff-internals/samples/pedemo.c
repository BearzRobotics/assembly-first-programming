/* pedemo.exe: the program Chapter 16 takes apart. It calls kernel32 and the C runtime (msvcrt), links to widget.dll by name,
   and looks one function of widget.dll up by ordinal at run time. */
#include <stdio.h>
#include <windows.h>

__declspec(dllimport) int widget_add(int a, int b);
__declspec(dllimport) const char *widget_name(int i);

int table[4] = {10, 20, 30, 40};
const char banner[] = "pedemo 1.0";
char scratch[512];

int main(void) {
    HANDLE out = GetStdHandle(STD_OUTPUT_HANDLE);
    DWORD written = 0;
    WriteFile(out, banner, (DWORD)sizeof banner - 1, &written, NULL);
    WriteFile(out, "\r\n", 2, &written, NULL);
    printf("widget_add(2, 3) = %d, widget_name(1) = %s\n", widget_add(2, 3), widget_name(1));
    HMODULE h = GetModuleHandleA("widget.dll");
    int (*secret)(void) = (int (*)(void))GetProcAddress(h, MAKEINTRESOURCEA(7));
    printf("ordinal 7 = %d\n", secret());
    char title[64];
    LoadStringA(GetModuleHandleA(NULL), 1, title, sizeof title);
    printf("%s, table[2] = %d\n", title, table[2]);
    return 0;
}
