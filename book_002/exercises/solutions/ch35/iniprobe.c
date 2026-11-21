/* iniprobe.c - solution to the documentation exercise: does GetPrivateProfileStringA look in the current directory when the name has no path?
 * Usage: iniprobe FILENAME   -> prints the value of [store] name from that file name, or "(not found)". Built by check_ch35.py. */
#include <windows.h>
#include <stdio.h>
int main(int argc, char **argv) {
    char b[64];
    GetPrivateProfileStringA("store", "name", "(not found)", b, sizeof b, argc > 1 ? argv[1] : "stockroom.ini");
    printf("%s\n", b);
    return 0;
}
