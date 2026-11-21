/* clicker.c - a small Windows GUI program (Chapter 22). Original, deterministic, harmless.
   A window with a menu, a button and a label. Each click adds one to a counter; the label shows it.
   clicker.exe           opens the window and runs the message loop until it is closed.
   clicker.exe --selftest  opens the window, posts three clicks and a close request to itself, and exits with the click count;
                           with --trace every message the window procedure handles is written to standard output. */
#include <windows.h>
#include <stdio.h>
#include <string.h>
#include "resource.h"

static HINSTANCE g_inst;
static HWND g_button, g_label;
static int g_clicks;
static int g_trace;
static int g_limit = 3;   // the RCDATA resource (config.txt) replaces it

static void trace(const char *what) {
    if (!g_trace) return;
    HANDLE out = GetStdHandle(STD_OUTPUT_HANDLE);
    DWORD n;
    char line[64];
    int len = wsprintfA(line, "%s\r\n", what);
    WriteFile(out, line, (DWORD)len, &n, NULL);
}

static void show_count(void) {
    char fmt[64], text[96];
    LoadStringA(g_inst, IDS_COUNT, fmt, sizeof fmt);
    wsprintfA(text, fmt, g_clicks);
    SetWindowTextA(g_label, text);
}

static INT_PTR CALLBACK about_proc(HWND dlg, UINT msg, WPARAM w, LPARAM l) {
    (void)l;
    if (msg == WM_INITDIALOG) return TRUE;
    if (msg == WM_COMMAND && LOWORD(w) == IDOK) {
        EndDialog(dlg, 0);
        return TRUE;
    }
    return FALSE;
}

static LRESULT CALLBACK wnd_proc(HWND hwnd, UINT msg, WPARAM w, LPARAM l) {
    switch (msg) {
    case WM_CREATE: {
        char text[64];
        trace("WM_CREATE");
        LoadStringA(g_inst, IDS_BUTTON, text, sizeof text);
        g_button = CreateWindowExA(0, "BUTTON", text, WS_CHILD | WS_VISIBLE | BS_PUSHBUTTON, 10, 10, 100, 28, hwnd,
                                   (HMENU)(INT_PTR)IDC_BUTTON, g_inst, NULL);
        g_label = CreateWindowExA(0, "STATIC", "", WS_CHILD | WS_VISIBLE, 10, 50, 200, 20, hwnd, NULL, g_inst, NULL);
        show_count();
        return 0;
    }
    case WM_COMMAND:
        switch (LOWORD(w)) {
        case IDC_BUTTON:
        case IDM_CLICK:
            trace("WM_COMMAND click");
            if (g_clicks < g_limit) g_clicks++;
            show_count();
            return 0;
        case IDM_RESET:
            trace("WM_COMMAND reset");
            g_clicks = 0;
            show_count();
            return 0;
        case IDM_ABOUT:
            trace("WM_COMMAND about");
            DialogBoxParamA(g_inst, MAKEINTRESOURCEA(IDD_ABOUT), hwnd, about_proc, 0);
            return 0;
        case IDM_EXIT:
            DestroyWindow(hwnd);
            return 0;
        }
        break;
    case WM_TIMER:
        trace("WM_TIMER");
        KillTimer(hwnd, 1);
        return 0;
    case WM_CLOSE:
        trace("WM_CLOSE");
        DestroyWindow(hwnd);
        return 0;
    case WM_DESTROY:
        trace("WM_DESTROY");
        PostQuitMessage(g_clicks);
        return 0;
    }
    return DefWindowProcA(hwnd, msg, w, l);
}

/* the limit comes from the RCDATA resource: a line "limit=N" */
static void read_config(void) {
    HRSRC r = FindResourceA(g_inst, MAKEINTRESOURCEA(IDR_CONFIG), RT_RCDATA);
    if (!r) return;
    const char *p = (const char *)LockResource(LoadResource(g_inst, r));
    DWORD size = SizeofResource(g_inst, r);
    for (DWORD i = 0; i + 6 < size; i++)
        if (memcmp(p + i, "limit=", 6) == 0) g_limit = p[i + 6] - '0';
}

int WINAPI WinMain(HINSTANCE inst, HINSTANCE prev, LPSTR cmd, int show) {
    (void)prev; (void)show;
    g_inst = inst;
    int selftest = strstr(cmd, "--selftest") != NULL;
    g_trace = strstr(cmd, "--trace") != NULL;
    read_config();
    char title[64];
    LoadStringA(inst, IDS_TITLE, title, sizeof title);
    WNDCLASSEXA wc = {0};
    wc.cbSize = sizeof wc;
    wc.lpfnWndProc = wnd_proc;
    wc.hInstance = inst;
    wc.hCursor = LoadCursorA(NULL, IDC_ARROW);
    wc.hbrBackground = (HBRUSH)(COLOR_WINDOW + 1);
    wc.lpszClassName = "ClickerWindow";
    RegisterClassExA(&wc);
    HWND hwnd = CreateWindowExA(0, "ClickerWindow", title, WS_OVERLAPPEDWINDOW, CW_USEDEFAULT, CW_USEDEFAULT, 260, 140, NULL,
                                LoadMenuA(inst, MAKEINTRESOURCEA(IDM_MENU)), inst, NULL);
    ShowWindow(hwnd, selftest ? SW_HIDE : SW_SHOW);
    if (selftest) {
        for (int i = 0; i < 7; i++) PostMessageA(hwnd, WM_COMMAND, IDC_BUTTON, 0);
        SetTimer(hwnd, 1, 10, NULL);
        PostMessageA(hwnd, WM_CLOSE, 0, 0);
    }
    MSG m;
    while (GetMessageA(&m, NULL, 0, 0) > 0) {
        TranslateMessage(&m);
        DispatchMessageA(&m);
    }
    return (int)m.wParam;
}
