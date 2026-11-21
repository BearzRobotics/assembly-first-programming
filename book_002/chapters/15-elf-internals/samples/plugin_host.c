/* plugin_host: loads plugin.so with dlopen and calls it (shows that the exported interface is the contract). */
#include <dlfcn.h>
#include <stdio.h>
int main(int argc, char **argv) {
    void *h = dlopen(argv[1], RTLD_NOW);
    if (!h) { printf("dlopen failed: %s\n", dlerror()); return 1; }
    int (*open_)(void) = dlsym(h, "plug_open");
    double (*run)(double) = dlsym(h, "plug_run");
    void (*close_)(void) = dlsym(h, "plug_close");
    void *hid = dlsym(h, "apply");
    open_(); printf("plug_run(16) = %.1f\n", run(16.0)); close_();
    printf("apply is %s\n", hid ? "visible" : "not exported");
    return 0;
}
