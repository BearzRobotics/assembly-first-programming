# Chapter 22, exercise 3 — read the resources

`python3 pe.py resources out/clicker.exe`: MENU 100, DIALOG 300, STRING block 13, RCDATA 310, VERSION 1 (all language 0x0409).

`python3 pe.py raw out/clicker.exe 10 310` (RCDATA, ID 310):

    step=1
    limit=5
    note=this block is an RCDATA resource

`python3 pe.py strings out/clicker.exe`: 201 `Clicker`, 202 `Click me`, 203 `Clicks so far: %d`, 204 `clicker 1.0, written for Chapter 21 of Reverse Engineering`.

Where the code asks for them: `WinMain` calls `LoadStringA(hInstance, 0xc9, ...)` (201, the window title); `wnd_proc` on `WM_CREATE` calls `LoadStringA(g_inst, 0xca, ...)` (202, the button's text); `show_count` asks for 0xcb (203, the label's format string, used with `wsprintfA`). ID 204 is never requested by any `LoadStringA` call: it is in the table and nowhere else (it is the banner string that the program does not use). `WinMain` also calls `FindResourceA(hInstance, 0x136, 0xa)` = RCDATA 310 and reads the digit after `limit=`.
