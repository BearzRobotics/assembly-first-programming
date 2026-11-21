/* mystery.dll: Chapter 16's independent challenge. The reader gets out/mystery.dll (stripped) and works out its structure from
   the file alone: exports, forwarders, imports, sections, resources, load flags. This source and out/mystery_key.dll are the key. */
#include <windows.h>

__attribute__((section(".cfg"))) const char cfg[] = "endpoint=10.0.0.7:9000;retry=3";

static void pop(void) { MessageBoxA(NULL, "hello", "mystery", MB_OK); }

int mx_init(void) { return 1; }
int mx_run(int x) { return x * 7 + 1; }
int mx_hidden(void) { return 1234; }               /* exported by ordinal 20 only */

BOOL WINAPI DllMain(HINSTANCE h, DWORD reason, LPVOID reserved) {
    (void)h; (void)reserved;
    if (reason == 0x99) pop();                     /* never happens: the loader only passes 0 to 3 */
    return TRUE;
}
