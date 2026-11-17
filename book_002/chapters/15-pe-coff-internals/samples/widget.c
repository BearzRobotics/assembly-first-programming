/* widget.dll: a small DLL. Chapter 15's lab.
   Exports (see widget.def): widget_add, widget_name (by name), widget_secret (by ordinal only), widget_sleep (a forwarder to KERNEL32.Sleep). */
#include <windows.h>

static const char *names[] = {"anvil", "bellows", "chisel"};   /* pointers in data: they need base relocations */
static int loaded;

int widget_add(int a, int b) { return a + b; }

const char *widget_name(int i) { return names[i % 3]; }

int widget_secret(void) { return 42; }          /* exported by ordinal only: no name in the export table */

BOOL WINAPI DllMain(HINSTANCE h, DWORD reason, LPVOID reserved) {
    (void)h; (void)reserved;
    if (reason == DLL_PROCESS_ATTACH) loaded = 1;
    if (reason == DLL_PROCESS_DETACH) loaded = 0;
    return TRUE;
}
