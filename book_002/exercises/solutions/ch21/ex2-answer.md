# Chapter 21, exercise 2 — map the commands

`python3 pe.py menu out/clicker.exe`:

| Menu item | ID | Handler in `wnd_proc` (WM_COMMAND, `0x111`) |
|---|---|---|
| File > Click (Ctrl+K) | 101 | decompiler case 0 (`(wParam - 0x65) & 0xffff == 0`): `g_clicks++` up to the limit, update the label |
| File > Reset | 102 | case 1: `g_clicks = 0`, update the label |
| File > Exit | 104 | case 3: `DestroyWindow(hwnd)` |
| Help > About clicker | 103 | case 2: `DialogBoxParamA(inst, 0x12c, hwnd, about_proc, 0)` |
| (the button, not in the menu) | 110 | case 9: the same handler as Click |

IDs 101 and 110 share a handler (cases 0 and 9 fall into the same code). The *Exit* item calls `DestroyWindow`, and Windows then sends `WM_DESTROY` (`0x2`) to the same window procedure, which calls `PostQuitMessage(g_clicks)`: the next message handled is `WM_DESTROY`, which makes `GetMessageA` return 0.
