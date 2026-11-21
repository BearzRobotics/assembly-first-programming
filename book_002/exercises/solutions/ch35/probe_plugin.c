/* probe_plugin.c - solution to exercise 5: a plug-in of our own that proves the layout of the rows the program hands to Render.
 * It prints the distance between two consecutive rows and the numbers found at offsets 16 and 20 of the first row.
 * Built by check_ch35.py:  x86_64-w64-mingw32-gcc -shared probe_plugin.c -o probe.dll */
#include <windows.h>
#include <stdio.h>
__declspec(dllexport) int Render(const void *rows, int n, char *out, int cap) {
    const unsigned char *r = rows;
    int a = *(const int *)(r + 16), b = *(const int *)(r + 20);
    return snprintf(out, cap, "n=%d stride=%d first-sku=%.15s at16=%d at20=%d\n", n, (int)((r + 24) - r), (const char *)r, a, b);
}
