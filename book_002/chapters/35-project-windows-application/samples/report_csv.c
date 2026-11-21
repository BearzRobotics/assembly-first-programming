/* report_csv.c - plug-in for stockroom: semicolon-separated lines, a header first. Exports Render and Version. */
#include <windows.h>
#include <stdio.h>
typedef struct { char sku[16]; int qty; int price; } Row;
__declspec(dllexport) int Render(const Row *r, int n, char *out, int cap) {
    int len = snprintf(out, cap, "sku;qty;cents\n");
    for (int i = 0; i < n && len < cap - 64; i++)
        len += snprintf(out + len, cap - len, "%s;%d;%d\n", r[i].sku, r[i].qty, r[i].qty * r[i].price);
    return len;
}
__declspec(dllexport) int Version(void) { return 2; }
