/* host.c - host.exe (Chapter 21): loads a plugin DLL by name at run time (LoadLibraryA + GetProcAddress),
   so the plugin is NOT in host.exe's import table. Usage: host [DLL]  (default plugin.dll). */
#include <windows.h>
#include <stdio.h>

typedef const char *(*name_fn)(void);
typedef int (*run_fn)(int, int);

int main(int argc, char **argv) {
    const char *path = argc > 1 ? argv[1] : "plugin.dll";
    HMODULE mod = LoadLibraryA(path);
    if (!mod) {
        printf("cannot load %s\n", path);
        return 2;
    }
    name_fn name = (name_fn)GetProcAddress(mod, "plugin_name");
    run_fn run = (run_fn)GetProcAddress(mod, "plugin_run");
    if (!name || !run) {
        printf("%s is not a plugin\n", path);
        return 3;
    }
    printf("plugin %s: run(2, 3) = %d\n", name(), run(2, 3));
    FreeLibrary(mod);
    return 0;
}
