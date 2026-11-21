/* probe.exe: loader facts, run on Windows. Usage: probe.exe  (in the directory holding widget.dll, mystery.dll, pedemo.exe)
   Prints only what the Windows loader decided: where the images went, what GetProcAddress returns for a forwarder, what the IAT holds. */
#include <stdio.h>
#include <string.h>
#include <windows.h>

/* the preferred base is read from the FILE: after relocation the loader rewrites ImageBase in the mapped headers */
static unsigned long long preferred(const char *file) {
    unsigned char h[1024];
    FILE *f = fopen(file, "rb");
    if (!f || fread(h, 1, sizeof h, f) != sizeof h) return 0;
    fclose(f);
    IMAGE_NT_HEADERS64 *nt = (IMAGE_NT_HEADERS64 *)(h + ((IMAGE_DOS_HEADER *)h)->e_lfanew);
    return nt->OptionalHeader.ImageBase;
}
static const char *owner(void *addr, char *buf, size_t n) {
    HMODULE m = NULL;
    buf[0] = 0;
    if (GetModuleHandleExA(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT, (LPCSTR)addr, &m)) {
        char full[MAX_PATH];
        GetModuleFileNameA(m, full, sizeof full);
        const char *base = strrchr(full, '\\');
        snprintf(buf, n, "%s", base ? base + 1 : full);
    }
    return buf;
}

int main(void) {
    char who[MAX_PATH], who2[MAX_PATH];
    /* mystery_key.dll has the same preferred base as mystery.dll: the second one has to be moved */
    const char *names[] = {"widget.dll", "mystery.dll", "mystery_key.dll", "pedemo.exe"};
    for (int i = 0; i < 4; i++) {
        HMODULE m = LoadLibraryA(names[i]);
        if (!m) { printf("%s: LoadLibrary failed (%lu)\n", names[i], GetLastError()); continue; }
        IMAGE_NT_HEADERS64 *nt = (IMAGE_NT_HEADERS64 *)((char *)m + ((IMAGE_DOS_HEADER *)m)->e_lfanew);
        printf("MOVED %s dynamicbase=%d moved=%s\n", names[i], !!(nt->OptionalHeader.DllCharacteristics & IMAGE_DLLCHARACTERISTICS_DYNAMIC_BASE),
               (unsigned long long)(size_t)m == preferred(names[i]) ? "no" : "yes");
        fprintf(stderr, "BASE %s preferred=0x%llx loaded=0x%llx\n", names[i], preferred(names[i]), (unsigned long long)(size_t)m);
    }
    HMODULE w = GetModuleHandleA("widget.dll"), k = GetModuleHandleA("kernel32.dll");
    void *fwd = (void *)GetProcAddress(w, "widget_sleep"), *sleep = (void *)GetProcAddress(k, "Sleep");
    printf("FORWARD widget_sleep -> %s ; kernel32!Sleep -> %s ; same address: %s\n", owner(fwd, who, sizeof who), owner(sleep, who2, sizeof who2),
           fwd == sleep ? "yes" : "no");
    int (*secret)(void) = (int (*)(void))GetProcAddress(w, MAKEINTRESOURCEA(7));
    printf("ORDINAL 7 = %d ; by name: %s\n", secret(), GetProcAddress(w, "widget_secret") ? "found" : "not found");
    return 0;
}
