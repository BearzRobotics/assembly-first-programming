# Chapter 22, exercise 5 — window class and creation

From `book_002/tools/ghidra.sh out/clicker.exe decompile WinMain`:

| Fact | Evidence | Documentation |
|---|---|---|
| window class `ClickerWindow` | `CreateWindowExA(0,"ClickerWindow",...)` | `CreateWindowEx`: `lpClassName` |
| title string ID 201 | `LoadStringA(hInstance,0xc9,local_68,0x40)` (0xc9 = 201; text `Clicker` in the string table) | `LoadString` |
| window size 260 x 140 | arguments 7 and 8: `0x104`, `0x8c` | `CreateWindowEx`: `nWidth`, `nHeight` |
| style `0xcf0000` | = `WS_OVERLAPPEDWINDOW` (`WS_OVERLAPPED` 0, `WS_CAPTION` 0xc00000, `WS_SYSMENU` 0x80000, `WS_THICKFRAME` 0x40000, `WS_MINIMIZEBOX` 0x20000, `WS_MAXIMIZEBOX` 0x10000) | `Window Styles`, `winuser.h` |
| window procedure `0x14000157b` | the constant stored at offset 8 of the `WNDCLASSEXA` (the decompiler shows `ZEXT812(0x14000157b) << 0x20`); the function at that address is `wnd_proc` | `WNDCLASSEXA` |
| `BUTTON` control style `0x50000000` | in `wnd_proc`, `CreateWindowExA(0,"BUTTON",...,0x50000000,10,10,100,0x1c,...)`: `WS_CHILD` 0x40000000 | `WS_VISIBLE` 0x10000000 |
