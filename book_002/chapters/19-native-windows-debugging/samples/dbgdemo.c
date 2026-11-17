/* dbgdemo.c - the program the debugger sessions of Chapter 19 step through. MinGW-w64 gcc, -O0 -g: DWARF inside the PE file. */
#include <windows.h>
#include <stdio.h>

struct item {
    int id;
    char name[8];
    double weight;
};

static struct item items[3] = { { 1, "bolt", 0.5 }, { 2, "nut", 0.25 }, { 3, "washer", 0.125 } };
static int counter = 100;

int triple(int x)
{
    return x * 3;
}

double total_weight(const struct item *v, int n)
{
    double t = 0;
    for (int i = 0; i < n; i++)
        t += v[i].weight;
    return t;
}

int main(void)
{
    int sum = 0;
    for (int i = 1; i <= 3; i++)
        sum += triple(i);
    counter += sum;
    double w = total_weight(items, 3);
    char line[64];
    int n = snprintf(line, sizeof line, "sum=%d counter=%d weight=%.3f\r\n", sum, counter, w);
    DWORD written;
    WriteFile(GetStdHandle(STD_OUTPUT_HANDLE), line, (DWORD)n, &written, NULL);
    return sum;
}
