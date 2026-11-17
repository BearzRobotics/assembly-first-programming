/* plughost.c: loads libNAME.so from the directory in PLUG_DIR (default ./out), looks up NAME_apply, calls it with argv[2].
   Used as the independent challenge: the reader gets it stripped. */
#include <dlfcn.h>
#include <stdio.h>
#include <stdlib.h>

int main(int argc, char **argv) {
    if (argc < 3) { fprintf(stderr, "usage: plughost NAME NUMBER\n"); return 2; }
    const char *dir = getenv("PLUG_DIR");
    if (!dir) dir = "./out";
    char path[256], sym[128];
    snprintf(path, sizeof path, "%s/lib%s.so", dir, argv[1]);
    snprintf(sym, sizeof sym, "%s_apply", argv[1]);
    void *h = dlopen(path, RTLD_NOW);
    if (!h) { fprintf(stderr, "no plugin %s\n", argv[1]); return 1; }
    int (*f)(int) = (int (*)(int))dlsym(h, sym);
    if (!f) { fprintf(stderr, "plugin %s has no %s\n", argv[1], sym); return 1; }
    printf("%d\n", f(atoi(argv[2])));
    return 0;
}
