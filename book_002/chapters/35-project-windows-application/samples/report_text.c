/* report_text.c - plug-in for stockroom: one text line per item, with the sub-total. Exports Render and Version. */
#include <windows.h>
#include <stdio.h>
typedef struct { char sku[16]; int qty; int price; } Row;
__declspec(dllexport) int Render(const Row *r, int n, char *out, int cap) {
    int len = 0;
    for (int i = 0; i < n && len < cap - 64; i++)
        len += snprintf(out + len, cap - len, "%s x%d = %d\n", r[i].sku, r[i].qty, r[i].qty * r[i].price);
    return len;
}
__declspec(dllexport) int Version(void) { return 1; }
