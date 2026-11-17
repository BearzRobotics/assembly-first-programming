/* stockroom.c - the Chapter 34 project program: a small stock-keeping tool for Windows (console subsystem).
 * ANSWER KEY: the reader gets only the stripped stockroom.exe. Written for this book; harmless.
 *   stockroom list | low | value | report | version      (and one command that the usage text does not list)
 * Inputs: stockroom.ini in the current directory, the data file named there, the environment variable STOCKROOM_LOG,
 *         the registry value HKCU\Software\Stockroom\Currency.  Plug-in: a DLL named in the ini file with the export Render.
 * Exit status: 0 ok, 2 usage / unknown command, 3 data file unreadable, 4 plug-in problem, 5 `low` found something. */
#include <windows.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef struct { char sku[16]; int qty; int price; } Row;          /* 24 bytes: price in cents */
typedef int (*RenderFn)(const Row *rows, int n, char *out, int cap);

static HANDLE g_out;
static char g_store[64], g_data[MAX_PATH], g_plugin[MAX_PATH], g_cur[8];
static int g_low, g_audit;

static void put(const char *s) { DWORD w; WriteFile(g_out, s, (DWORD)strlen(s), &w, NULL); }
static void putf(const char *fmt, ...) {
    char b[512]; va_list ap; va_start(ap, fmt); vsnprintf(b, sizeof b, fmt, ap); va_end(ap); put(b);
}

static void config(void) {
    GetPrivateProfileStringA("store", "name", "Stockroom", g_store, sizeof g_store, ".\\stockroom.ini");
    GetPrivateProfileStringA("store", "datafile", "items.csv", g_data, sizeof g_data, ".\\stockroom.ini");
    GetPrivateProfileStringA("store", "plugin", "report_text.dll", g_plugin, sizeof g_plugin, ".\\stockroom.ini");
    g_low = GetPrivateProfileIntA("limits", "low", 5, ".\\stockroom.ini");
    g_audit = GetPrivateProfileIntA("store", "audit", 0, ".\\stockroom.ini");
    strcpy(g_cur, "$");
    DWORD n = sizeof g_cur;
    RegGetValueA(HKEY_CURRENT_USER, "Software\\Stockroom", "Currency", RRF_RT_REG_SZ, NULL, g_cur, &n);
}

static void log_line(const char *cmd, int rows) {
    char path[MAX_PATH];
    if (!GetEnvironmentVariableA("STOCKROOM_LOG", path, sizeof path)) return;
    HANDLE h = CreateFileA(path, FILE_APPEND_DATA, FILE_SHARE_READ, NULL, OPEN_ALWAYS, FILE_ATTRIBUTE_NORMAL, NULL);
    if (h == INVALID_HANDLE_VALUE) return;
    char b[128]; DWORD w;
    int len = snprintf(b, sizeof b, "cmd=%s rows=%d\r\n", cmd, rows);
    WriteFile(h, b, (DWORD)len, &w, NULL);
    CloseHandle(h);
}

static int load(Row *rows, int max, int *bad) {
    HANDLE h = CreateFileA(g_data, GENERIC_READ, FILE_SHARE_READ, NULL, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, NULL);
    if (h == INVALID_HANDLE_VALUE) return -1;
    static char buf[8192]; DWORD got = 0;
    ReadFile(h, buf, sizeof buf - 1, &got, NULL);
    CloseHandle(h);
    buf[got] = 0;
    int n = 0; *bad = 0;
    for (char *line = strtok(buf, "\r\n"); line; line = strtok(NULL, "\r\n")) {
        if (line[0] == '#') continue;
        char sku[32]; int q, p;
        if (n >= max || sscanf(line, "%31[^,],%d,%d", sku, &q, &p) != 3 || strlen(sku) > 15 || q < 0 || p < 0) { (*bad)++; continue; }
        strcpy(rows[n].sku, sku); rows[n].qty = q; rows[n].price = p; n++;
    }
    return n;
}

static void money(char *b, long long cents) { sprintf(b, "%s%lld.%02lld", g_cur, cents / 100, cents % 100); }

static int audit(const Row *r, int n) {                              /* FNV-1a over "sku:qty;" for every row */
    unsigned h = 2166136261u;
    for (int i = 0; i < n; i++) {
        char t[48]; int len = sprintf(t, "%s:%d;", r[i].sku, r[i].qty);
        for (int k = 0; k < len; k++) { h ^= (unsigned char)t[k]; h *= 16777619u; }
    }
    putf("audit: %08x\n", h);
    return 0;
}

int main(int argc, char **argv) {
    g_out = GetStdHandle(STD_OUTPUT_HANDLE);
    if (argc < 2) { put("usage: stockroom list|low|value|report|version\n"); return 2; }
    const char *cmd = argv[1];
    if (!strcmp(cmd, "version")) { put("stockroom 1.0 (book 2, chapter 34)\n"); return 0; }
    config();
    int known = !strcmp(cmd, "list") || !strcmp(cmd, "low") || !strcmp(cmd, "value") || !strcmp(cmd, "report") || (g_audit && !strcmp(cmd, "audit"));
    if (!known) { putf("unknown command: %s\n", cmd); return 2; }
    static Row rows[64]; int bad;
    int n = load(rows, 64, &bad);
    if (n < 0) { putf("cannot read %s\n", g_data); return 3; }
    if (bad) { char m[64]; DWORD w; int len = sprintf(m, "skipped %d bad line(s)\n", bad); WriteFile(GetStdHandle(STD_ERROR_HANDLE), m, len, &w, NULL); }
    log_line(cmd, n);
    char m[32];
    if (!strcmp(cmd, "list")) {
        putf("%s: %d item(s)\n", g_store, n);
        for (int i = 0; i < n; i++) { money(m, rows[i].price); putf("%-10s %4d  %s\n", rows[i].sku, rows[i].qty, m); }
        return 0;
    }
    if (!strcmp(cmd, "low")) {
        int found = 0;
        for (int i = 0; i < n; i++) if (rows[i].qty < g_low) { putf("LOW %s %d\n", rows[i].sku, rows[i].qty); found++; }
        return found ? 5 : 0;
    }
    if (!strcmp(cmd, "value")) {
        long long t = 0;
        for (int i = 0; i < n; i++) t += (long long)rows[i].qty * rows[i].price;
        money(m, t); putf("total: %s\n", m);
        return 0;
    }
    if (!strcmp(cmd, "audit")) return audit(rows, n);
    HMODULE dll = LoadLibraryA(g_plugin);                            /* report */
    if (!dll) { putf("cannot load plugin %s\n", g_plugin); return 4; }
    RenderFn render = (RenderFn)GetProcAddress(dll, "Render");
    if (!render) { put("plugin has no Render\n"); return 4; }
    static char out[4096];
    render(rows, n, out, sizeof out);
    put(out);
    return 0;
}
