# Chapter 21 — Investigating Windows Applications

<!-- diagrams: 5 -->

**Prerequisites:** Chapter 15 (PE/COFF internals) and Chapters 18 to 20 (the Windows environment and tools, debugging Windows programs, Windows APIs and runtime behavior) come first in the book; this chapter repeats what it uses of them. From Part II you need [Chapter 7](../07-static-analysis/README.md) (static analysis), [Chapter 8](../08-dynamic-analysis-with-gdb/README.md) (dynamic analysis) and [Chapter 10](../10-recovering-functions-and-interfaces/README.md) (recovering functions and interfaces).

**By the end of this chapter you can:**
- Tell a console program from a GUI program from its headers, its imports and its entry code.
- Find the window procedure of a GUI program, and read the message loop, the class registration and the window creation.
- List the resources inside an executable (menus, dialogs, string tables, version information, raw data) and say how the code reaches them.
- Separate a program's static dependencies (the import table) from the ones it loads at run time.
- Follow a call from a program into the Windows libraries and say what you have and have not seen.

## 21.0 What was run, and what was not

Every program in this chapter was **cross-built on Linux** with MinGW-w64, and **run twice**: under **Wine** on the author's Linux machine, and on a real **Windows 11 23H2** (version 10.0.22631.6199) virtual machine that the author could reach over `ssh` for this chapter. The Wine runs are in the blocks you can re-run with `make test`; the Windows runs are **transcripts recorded on the virtual machine** and kept in [`windows/`](windows/): [`vm_record.py`](vm_record.py) re-records them when the three environment variables it names point at such a machine, and without them `make test` checks the recorded files. I label each result: *run on Windows 11 23H2 (10.0.22631)*, or *under Wine 10.0* (a compatibility layer, with its own implementation of the Windows interfaces), or **written from documentation, not run**. The Sysinternals tools were installed on the virtual machine later: `winget`'s download of the suite failed its hash check (and I did not override that), so I fetched the official `SysinternalsSuite.zip` from `download.sysinternals.com` directly, checked that its Authenticode signatures are valid, and unpacked it into `C:\Tools\Sysinternals` (the zip's SHA-256 was `E7F49D1F4477E416B3051636DC44929B20AE025B46A1EE4CD8C1F1E869AF6AE6` on 2026-11-17; Sysinternals updates its tools in place, so a download on another day hashes differently). Three of them were run on this chapter's programs and are marked *run on Windows 11 (10.0.22631)* in section 21.9: Process Monitor, `strings.exe` and Sigcheck; [`vm_sysinternals.py`](vm_sysinternals.py) re-records their transcripts in [`windows/sysint/`](windows/sysint/). Process Explorer is a graphical tool and was **written from documentation, not run**. Not available on the machine: the Ghidra GUI; the Ghidra work in this chapter is headless, on Linux, on the same PE files.

<!-- expect: x86_64-w64-mingw32-gcc --version | head -1 => 13-win32 -->
<!-- expect: wine --version => wine-10.0 -->

<!-- run: cat windows/ver.txt -->
```text
Microsoft Windows [Version 10.0.22631.6199]
```

The compiler is **x86_64-w64-mingw32-gcc 13-win32** (the Ubuntu MinGW-w64 packages) with its `windres` resource compiler; the Wine runs use **wine-10.0**. Install them with the packages in [Appendix A](../../../book_001/appendices/A-linux-wsl-setup.md) and [Appendix B](../../appendices/B-ghidra-installation-and-workflow.md)'s list (`mingw-w64`, `wine64`). `make` builds everything into `out/`. The Windows chapters of this book are about **reading** programs, and a cross-built program is a fine thing to read: the PE format, the imports and the code are the same whoever built them. A program cross-built on Linux ran unchanged on Windows 11 in every case below.

Because the samples are ours, the source is the answer key. As in the earlier chapters it is withheld from the text until it is useful.

## 21.1 Two console programs and a GUI program

| Program | What it is | Built with |
|---|---|---|
| `out/greeter.exe` | A console program that prints a greeting and appends it to a log | `gcc -O1` |
| `out/clicker.exe` | A GUI program: a window, a menu, a button and a label, with resources | `gcc -O1 -mwindows` and `windres` |
| `out/host.exe`, `plugin.dll`, `helper.dll` | A program that loads a plugin by name at run time | `gcc -O1`, `-shared` |
| `out/badge.exe` | The chapter's challenge (stripped) | `gcc -O1 -s` |

[`pe.py`](pe.py) is a small PE reader that I wrote for this chapter (standard library only) and use the way Book 2 used `readelf` on Linux. It prints the headers, the import and export tables and the resources. It reads the structures from the Microsoft PE specification and I checked its numbers against `llvm-readobj` (Exercise 6).

## 21.2 Console applications

Start where you would start with any unknown file: what is it?

<!-- run: file out/greeter.exe out/clicker.exe -->
```text
out/greeter.exe: PE32+ executable for MS Windows 5.02 (console), x86-64, 18 sections
out/clicker.exe: PE32+ executable for MS Windows 5.02 (GUI), x86-64, 19 sections
```

The two differ in one word, `console` and `GUI`, and that word is a field of the PE header, the **subsystem**:

<!-- run: python3 pe.py headers out/greeter.exe | head -6 -->
```text
machine     0x8664 (x86-64)
format      PE32+
subsystem   3 (console)
image base  0x140000000
entry rva   0x1420
dll         no
```
<!-- run: python3 pe.py headers out/clicker.exe | head -6 -->
```text
machine     0x8664 (x86-64)
format      PE32+
subsystem   2 (GUI)
image base  0x140000000
entry rva   0x13f0
dll         no
```

Subsystem 3 means console: when Windows starts it from a console it shares that console, and standard output is the console's. Subsystem 2 means GUI: no console is created, and the program is expected to create windows. The entry point (`entry rva`) is not `main`. It belongs to the C runtime that the compiler linked in, `mainCRTStartup` for the console program and `WinMainCRTStartup` for the GUI program, and the runtime calls `main` or `WinMain` after it has prepared the command line and the environment. This is the same structure as `_start` calling `__libc_start_main` on Linux ([Chapter 4](../04-reading-disassembly/README.md), `findmain.py`), and Ghidra, which found `main` here by name only because MinGW leaves the symbol table in, may not find it in a stripped program.

What does the console program ask the system for? Its import table lists every function it takes from a DLL:

<!-- run: python3 pe.py imports out/greeter.exe | grep -v '^    [A-Za-z_]*Critical\|^    __\|^    _' -->
```text
KERNEL32.dll (17)
    CloseHandle
    CreateFileA
    GetEnvironmentVariableA
    GetLastError
    GetStdHandle
    SetUnhandledExceptionFilter
    Sleep
    TlsGetValue
    VirtualProtect
    VirtualQuery
    WriteFile
    lstrcatA
    lstrcpynA
msvcrt.dll (24)
    abort
    atexit
    calloc
    exit
    fprintf
    free
    malloc
    memcpy
    signal
    strcmp
    strlen
    strncmp
    vfprintf
```

`KERNEL32.dll` is the library of the basic services, and `msvcrt.dll` is the Microsoft C runtime that MinGW links against (the compiler's own startup code and `strlen`/`strcmp` live there). Read the `KERNEL32` names as a list of what the program does: `GetStdHandle` and `WriteFile` (it writes to its standard output), `GetEnvironmentVariableA` (it reads an environment variable), `CreateFileA` and `CloseHandle` (it makes a file), `lstrcpynA` and `lstrcatA` (it handles strings). The import table says *what* a program can do, though not *when*, or in what order; that is for the decompiler.

Run it:

<!-- run: cd out && WINEDEBUG=-all wine greeter.exe; echo "exit $?" -->
```text
hello, world
exit 5
```
<!-- run: cd out && rm -f greeter.log && GREETER_NAME=Ada WINEDEBUG=-all wine greeter.exe; echo "exit $?"; od -c greeter.log -->
```text
hello, Ada
exit 3
0000000   h   e   l   l   o   ,       A   d   a  \r  \n
0000014
```

The same program on Windows 11 (*run on Windows 11 23H2 (10.0.22631)*; `exit=` is cmd's `%errorlevel%`), with the bytes of the log it wrote:

<!-- run: cat windows/greeter.txt -->
```text
hello, world
exit=5
hello, Ada
exit=3
greeter 1.0 (chapter 21)
exit=0
hello, Zed
exit=3
```
<!-- run: cat windows/greeter.log.txt -->
```text
68 65 6c 6c 6f 2c 20 77 6f 72 6c 64 0d 0a 68 65 6c 6c 6f 2c 20 41 64 61 0d 0a 68 65 6c 6c 6f 2c 20 5a 65 64 0d 0a
```

Three facts from these runs, the same on Wine and on Windows: the program prints `hello, world` when it is given nothing; the exit status is the length of the name (5 for `world`, 3 for `Ada`: found in the decompilation as the value returned from `main`); and the log lines end in `\r\n`, the two bytes `0d 0a`, because the program wrote them itself (a Windows text file's line ending); the three greetings of the transcript are in the log in the order they were written (`hello, world`, `hello, Ada`, `hello, Zed`), and `--version` wrote none. The next chapter shows what the C library does with a lone `\n`.

Ghidra's view of `main` shows the parts of the story: `GetStdHandle(0xfffffff5)`, and the constant `0xfffffff5` is the 32-bit value of `-11`, which the documentation of `GetStdHandle` names `STD_OUTPUT_HANDLE`. A constant is rarely named in a decompilation; the documentation of the function that receives it is the dictionary.

<!-- expect: ../../tools/ghidra.sh out/greeter.exe decompile main => GetStdHandle(0xfffffff5) -->

## 21.3 GUI applications and the message loop

The GUI program imports from three libraries instead of two. Its `USER32.dll` list (the window manager) is the interesting one:

<!-- run: python3 pe.py imports out/clicker.exe | sed -n '/^USER32/,/^$/p' -->
```text
USER32.dll (19)
    CreateWindowExA
    DefWindowProcA
    DestroyWindow
    DialogBoxParamA
    DispatchMessageA
    EndDialog
    GetMessageA
    KillTimer
    LoadCursorA
    LoadMenuA
    LoadStringA
    PostMessageA
    PostQuitMessage
    RegisterClassExA
    SetTimer
    SetWindowTextA
    ShowWindow
    TranslateMessage
    wsprintfA
```

There are 63 imported functions in all, and 19 of them are `USER32`. Read the list in three groups, which is how every Windows GUI program is written:

1. **Make the window class and the window:** `RegisterClassExA`, `CreateWindowExA`, `ShowWindow`, `LoadMenuA`, `LoadCursorA`.
2. **Run the message loop:** `GetMessageA`, `TranslateMessage`, `DispatchMessageA`.
3. **Respond to messages, inside the window procedure:** `DefWindowProcA`, `PostQuitMessage`, `DestroyWindow`, `SetWindowTextA`, `SetTimer`, `KillTimer`, `DialogBoxParamA`, `EndDialog`, `LoadStringA`.

<!-- expect: python3 pe.py imports out/clicker.exe | grep -c '^    ' => 63 -->

The structure those three groups imply is the same in nearly every Win32 program ever written:

```text
        WinMain
           │
           ├─ RegisterClassExA(&wc)       wc.lpfnWndProc = the window procedure (a function pointer)
           ├─ CreateWindowExA(...)        asks the system to create the window of that class
           ├─ ShowWindow(...)
           │
           └─ loop:  GetMessageA(&msg, ...)  ── blocks until a message arrives; 0 for WM_QUIT
                       │
                       ├─ TranslateMessage(&msg)   turns key presses into character messages
                       └─ DispatchMessageA(&msg)   calls  wc.lpfnWndProc(hwnd, msg, wParam, lParam)
                                                              │
                                      (the system calls it, from inside DispatchMessage)
                                                              ▼
                           switch (msg) { case WM_CREATE: ... case WM_COMMAND: ... default: DefWindowProc }
```

The program does not call its window procedure. It *registers* it, and the system calls it. That is the whole reverse-engineering problem of an event-driven program: the code that does the work is reached through a pointer that is stored in a structure, never through a direct call, so a call graph built from `call` instructions finds the loop and misses the behaviour ([Chapter 12](../12-control-flow-and-program-state/README.md) met the same thing with callbacks in curl).

## 21.4 Finding the window procedure

Ghidra found the procedure by name here, because MinGW leaves the names in. That is not what you will have, so find it the way the structure says. The Win32 structure that holds the pointer is `WNDCLASSEXA` (80 bytes: `cbSize` 4, `style` 4, `lpfnWndProc` 8, `cbClsExtra` 4, `cbWndExtra` 4, `hInstance` 8, `hIcon` 8, `hCursor` 8, `hbrBackground` 8, `lpszMenuName` 8, `lpszClassName` 8, `hIconSm` 8: from the documentation of `WNDCLASSEXA`, and consistent with the `cbSize = 0x50` in the decompilation). The function pointer is at offset 8, and the decompiler of `WinMain` shows it as a constant stored into a struct it has not understood:

```text
    local_b8.cbSize = 0x50;
    local_b8._4_12_ = ZEXT812(0x14000157b) << 0x20;
```

(That is Ghidra 12.2's output for `WinMain` of this build; I quote two lines and do not pin the rest.) `0x14000157b` is a code address, and the function list says which function lives there:

<!-- run: ../../tools/ghidra.sh out/clicker.exe functions | grep -i '^14000157b\|^1400017eb' -->
```text
14000157b   624 wnd_proc
1400017eb  1010 WinMain
```

<!-- expect: ../../tools/ghidra.sh out/clicker.exe decompile WinMain => 0x14000157b -->

So `0x14000157b` is `wnd_proc`, and `0x1400017eb` is `WinMain`. In a stripped program the sequence is: find the call to `RegisterClassExA` (from the import), look at the 80-byte structure that is its argument, take the pointer at offset 8, make it a function. Then change `local_b8` to a `WNDCLASSEXA` in Ghidra (it has the type in its Windows data types), and the mess becomes `local_b8.lpfnWndProc = wnd_proc;`.

The same call gives the class name (`ClickerWindow`, the pointer at offset 64, which the decompiler displays as the two numbers `0x400050b2` and `1`: a 64-bit address `0x1400050b2` broken in two), and `CreateWindowExA` gives the window's creation arguments:

```text
    hWnd = CreateWindowExA(0,"ClickerWindow",local_68,0xcf0000,-0x80000000,-0x80000000,0x104,0x8c,
                           (HWND)0x0,pHVar8,hInstance,(LPVOID)0x0);
```

Reading constants is routine: `0xcf0000` is `WS_OVERLAPPEDWINDOW` (the usual window with a title bar, border, system menu and the minimize and maximize buttons), `-0x80000000` is `CW_USEDEFAULT` for the position, `0x104` and `0x8c` are the size 260 by 140, and `pHVar8` is the menu handle. All of those names are in `winuser.h` and in the `CreateWindowExA` page of the documentation; the program does not contain them.

## 21.5 Reading the window procedure

The window procedure is a `switch` on its second argument, the message number. Ghidra's decompilation of `wnd_proc` has this shape:

<!-- expect: ../../tools/ghidra.sh out/clicker.exe decompile wnd_proc => param_2 == 0x111 -->
<!-- expect: ../../tools/ghidra.sh out/clicker.exe decompile wnd_proc => DialogBoxParamA -->

```text
    if (param_2 == 0x10)  { trace(); DestroyWindow(param_1); return 0; }
    if (param_2 == 1)     { trace(); LoadStringA(...); CreateWindowExA(0,"BUTTON",...); ... }
    if (param_2 == 2)     { trace(); PostQuitMessage(g_clicks); return 0; }
    if (param_2 == 0x111) { switch ((int)param_3 - 0x65U & 0xffff) { case 0: case 9: ... } }
    if (param_2 == 0x113) { trace(); KillTimer(param_1,1); return 0; }
    return DefWindowProcA(param_1,param_2,param_3,param_4);
```

(Lines shortened from the real output; `trace()` is the program's own logging helper.) The numbers are message codes. The table you will use most:

| Code | Name | When the system sends it (from the documentation) | In this program |
|---|---|---|---|
| `0x0001` | `WM_CREATE` | the window is being created | makes the button and the label |
| `0x0002` | `WM_DESTROY` | the window is being destroyed | `PostQuitMessage(g_clicks)` |
| `0x0010` | `WM_CLOSE` | the user asked to close the window | `DestroyWindow` |
| `0x0111` | `WM_COMMAND` | a menu item or a control was used | the click, reset, about and exit commands |
| `0x0113` | `WM_TIMER` | a timer set by `SetTimer` fired | `KillTimer` |

For `WM_COMMAND` the low 16 bits of the third argument (`wParam`) are the command **ID**, which is a number chosen by the programmer and the same number that the menu resource uses. The decompiler's `(int)param_3 - 0x65U & 0xffff` is the compiler's way of testing `LOWORD(w)` against a range that starts at `0x65` = 101: the cases 0 and 9 are the commands 101 (the menu item *Click*) and 110 (the button), which share a handler, and cases 1, 2 and 3 are 102, 103 and 104. Their meaning is in the menu resource (section 21.6).

`PostQuitMessage(g_clicks)` is the reason `GetMessageA` returns 0 and the loop ends, and the value becomes the program's exit status: `return (int)m.wParam` in `WinMain`. The program is observable from the outside, and that is how this chapter checks what it says. With `--selftest` the program posts seven button clicks and a close request to itself; with `--trace` it writes each message it handles. Under Wine:

<!-- run: cd out && WINEDEBUG=-all wine clicker.exe --selftest --trace | tr -d '\r' | sort | uniq -c -->
```text
      1 WM_CLOSE
      7 WM_COMMAND click
      1 WM_CREATE
      1 WM_DESTROY
```
<!-- run: cd out && WINEDEBUG=-all wine clicker.exe --selftest; echo "exit $?" -->
```text
exit 5
```

The same two runs on Windows 11 (*run on Windows 11 23H2 (10.0.22631)*; the first `exit=` line is the traced run, the last one the run without `--trace`):

<!-- run: cat windows/clicker.txt -->
```text
exit=5
WM_CREATE
WM_COMMAND click
WM_COMMAND click
WM_COMMAND click
WM_COMMAND click
WM_COMMAND click
WM_COMMAND click
WM_COMMAND click
WM_CLOSE
WM_DESTROY
exit=5
```

Seven `WM_COMMAND click` messages, one `WM_CLOSE`, one `WM_CREATE`, one `WM_DESTROY`, in the same order on Wine and on Windows; there is no `WM_TIMER`, although the program started a timer before it closed. That surprised me. It is documented: `WM_TIMER` is a low-priority message, generated only when the queue has nothing else, and the `WM_CLOSE` that the program posted to itself was already waiting. (The program ran on Windows with no desktop session of my own: the window was created hidden by `SW_HIDE` and its messages were processed all the same.)

And the exit status is 5, not 7. The program counts clicks up to a limit. Where does the limit come from?

## 21.6 Resources and embedded data

The code of `clicker.exe` has `g_limit = 3` as a default, yet the answer is 5. The decompilation of `WinMain` explains it: it calls `FindResourceA(hInstance, 0x136, 0xa)`, looks for `"limit="` in what it finds, and stores the digit in `DAT_140004000`, the global that holds the limit. `0xa` is the resource type `RT_RCDATA` (raw data) and `0x136` is 310, the resource's ID. The data is *inside the executable*, in the `.rsrc` section:

<!-- run: python3 pe.py resources out/clicker.exe -->
```text
MENU       100      lang 0x0409  138 bytes
DIALOG     300      lang 0x0409  194 bytes
STRING     13       lang 0x0409  212 bytes
RCDATA     310      lang 0x0409  53 bytes
VERSION    1        lang 0x0409  560 bytes
```

Five resources: a menu (ID 100), a dialog (300), a string table (block 13), raw data (310) and version information (1). The resource section is a three-level tree, `type → name or ID → language`, whose leaves point at the data:

```text
    .rsrc  (the resource directory, data directory entry 2 of the PE header)
      │
      ├─ type 4  MENU ───────── 100 ─── lang 0x0409 ─► 138 bytes   the File and Help menus
      ├─ type 5  DIALOG ─────── 300 ─── lang 0x0409 ─► 194 bytes   "About clicker"
      ├─ type 6  STRING ──────── 13 ─── lang 0x0409 ─► 212 bytes   16 strings: IDs 192 to 207
      ├─ type 10 RCDATA ─────── 310 ─── lang 0x0409 ─►  53 bytes   "step=1 limit=5 note=..."
      └─ type 16 VERSION ──────── 1 ─── lang 0x0409 ─► 560 bytes   company, product, file version
```

Two details you will meet in every program. First, **string tables are stored in blocks of 16**, and the name of the block is not the string's ID: ID *n* is in block `n/16 + 1` (integer division), at position `n mod 16`. The program asks for IDs 201 to 204, so all four live in block 13 (`201 / 16 + 1 = 13`), and `pe.py strings` decodes them:

<!-- run: python3 pe.py strings out/clicker.exe -->
```text
201: Clicker
202: Click me
203: Clicks so far: %d
204: clicker 1.0, written for Chapter 21 of Reverse Engineering
```

The decompiler shows `LoadStringA(g_inst, 0xca, ...)` for the button's text, with no text at all, and the table above tells you that 0xca = 202 is "Click me". An important routine of your work is to put such a table next to the decompilation and write the strings into the comments. Second, string table entries are **UTF-16** (two bytes per character) with a length in front, so the default `strings` command, which looks for runs of one-byte characters, finds none of them; `strings -el` (16-bit little-endian) does, and so does `pe.py wide`.

The raw data resource is whatever the author put in it. Here it is a three-line configuration file, which is what the first lines of `WinMain` read. Its bytes are at the resource's RVA, so a hex dump of that range is the file. `pe.py raw FILE 10 310` writes it out; you can also read it in Ghidra, which understands the resource directory and shows it in the *Program Trees*/*Data Type Manager* views ([written from the documentation, not run in the GUI](../05-working-in-ghidra/README.md)). The **menu** is readable with `pe.py menu`, which decodes the classic menu template:

<!-- run: python3 pe.py menu out/clicker.exe -->
```text
File
    Click  Ctrl+K   id 101
    Reset   id 102
    -----   id 0
    Exit   id 104
Help
    About clicker   id 103
```

The **version information** is a nested structure whose strings, again in UTF-16, give the file's claimed company and product; as with every string in a program, it is what the author wrote, not a fact about the program. The **dialog** resource is a binary template that the system reads when the program calls `DialogBoxParamA`, and the menu above is the one that `LoadMenuA` reads: they hold the text of each item and the command IDs. The numbers you saw in the window procedure (101 to 104) are the IDs in this menu.

## 21.7 Dialogs, controls and the other half of the event loop

`DialogBoxParamA(g_inst, 0x12c, hwnd, about_proc, 0)` shows a dialog from resource 300 (0x12c) and runs *its own* message loop inside the call, until `EndDialog`, with `about_proc` as its procedure. This is the other common structure to recognise: **a modal dialog is a nested loop**, so a call that looks like it does nothing is a function that returns only when the user has pressed OK. The dialog procedure returns a boolean ("I handled the message") instead of an `LRESULT`, and handles `WM_INITDIALOG` and `WM_COMMAND` with `IDOK` (value 1).

The controls inside the main window are windows too. `CreateWindowExA(0, "BUTTON", text, 0x50000000, 10, 10, 100, 28, hwnd, 0x6e, ...)` creates a child window of the predefined class `BUTTON`. The style `0x50000000` is `WS_CHILD | WS_VISIBLE`, and the ninth argument, `0x6e` = 110, is not a menu: for a child window, that parameter is the control's **ID**, the one that arrives in `wParam` of `WM_COMMAND` when the button is clicked. Predefined class names (`BUTTON`, `STATIC`, `EDIT`, `LISTBOX`, `COMBOBOX`, `SysListView32`) tell you at once what a window is. The window procedure of a button is not in the program: it is in `USER32.dll`.

## 21.8 Common application patterns

A table to keep next to the import list. It is **written from the documentation of the functions, not run**, and it states what an API is *usually* for: a hypothesis for you to check in the code, never a conclusion.

| If the imports contain | The program probably | Check |
|---|---|---|
| `RegisterClassEx`, `CreateWindowEx`, `GetMessage`, `DispatchMessage` | has a window and a message loop | find the window procedure (21.4) |
| `DialogBoxParam`, `CreateDialogParam` | shows dialogs from resources | list the resource's dialog templates |
| `FindResource`, `LoadResource`, `LockResource`, `LoadString` | reads data embedded in itself | `pe.py resources` |
| `CreateFile`, `ReadFile`, `WriteFile`, `FindFirstFile` | reads and writes files | the path and the open flags |
| `RegOpenKeyEx`, `RegQueryValueEx`, `RegSetValueEx` | keeps settings in the registry | the key names (Chapter 20) |
| `LoadLibrary`, `GetProcAddress` | loads code at run time | section 21.9 |
| `CreateProcess`, `ShellExecute` | starts other programs | the command line it builds |
| `socket`, `connect`, `WSAStartup`, `InternetOpen` | uses the network | Chapter 24 |
| `SetTimer`, `CreateThread`, `WaitForSingleObject` | has timed or concurrent behaviour | the thread function and the handles |

## 21.9 Identifying dependencies

A program has two kinds of dependency. A **static** dependency is in the import table, and the loader resolves it before the first instruction of the program runs: if the DLL is missing the program does not start. A **dynamic** dependency is a name that the program passes to `LoadLibrary` at run time, and it is found only by reading the code or the strings. The sample shows both:

<!-- run: python3 pe.py imports out/host.exe | grep -v '^    ' | sort -->
```text
KERNEL32.dll (16)
msvcrt.dll (32)
```
<!-- run: python3 pe.py imports out/plugin.dll | grep -v '^    ' | sort -->
```text
helper.dll (1)
KERNEL32.dll (9)
msvcrt.dll (14)
```
<!-- run: python3 pe.py exports out/plugin.dll -->
```text
plugin.dll
    plugin_name  ordinal 1  rva 0x1310
    plugin_run  ordinal 2  rva 0x1318
```

`host.exe` imports only `KERNEL32` and `msvcrt`, which Windows provides. It does not import `plugin.dll`. But `host.exe` does contain the strings that give it away:

<!-- run: strings -a out/host.exe | grep 'plugin' -->
```text
plugin.dll
plugin_name
plugin_run
%s is not a plugin
plugin %s: run(2, 3) = %d
```

`plugin.dll` has a static dependency of its own on `helper.dll`, which is why the chain exists only after `host.exe` has loaded the plugin:

```text
       host.exe ──static──►  KERNEL32.dll, msvcrt.dll          (system libraries)
          │
          └─ LoadLibraryA("plugin.dll")  ◄── name from argv[1], default "plugin.dll"  (dynamic)
                    │
                    ├─static──► helper.dll   helper_scale
                    └─ exports  plugin_name, plugin_run ──► GetProcAddress(mod, "plugin_run")
```

Run it on Windows 11, with the plugin in place and with `helper.dll` renamed (*run on Windows 11 23H2 (10.0.22631)*):

<!-- run: cat windows/host.txt -->
```text
plugin adder: run(2, 3) = 53
exit=0
cannot load plugin.dll
exit=2
```

The second run is the answer to a question the import table raises: the plugin file is there, but one of *its* static dependencies is not, so `LoadLibraryA` fails and `host.exe` reports `cannot load plugin.dll` (exit status 2). Under Wine the run behaves the same way (Exercise 4). To see **which modules the process loaded, and in what order**, I ran it under the console debugger of WinDbg (`cdb -G -g host.exe`, which runs the program to its end and prints a `ModLoad` line for each module; the addresses differ at every run, so the transcript keeps the names):

<!-- run: cat windows/modload.txt -->
```text
host.exe
ntdll.dll
KERNEL32.DLL
KERNELBASE.dll
msvcrt.dll
plugin.dll
helper.dll
```

`host.exe` first, then the three system libraries that every process here gets (`ntdll.dll`, `KERNEL32.DLL`, `KERNELBASE.dll`), `msvcrt.dll` because `host.exe` imports it, and then, loaded by the `LoadLibraryA` call, `plugin.dll` and after it `helper.dll`, the plugin's own static dependency. (An `apphelp.dll`, the application-compatibility shim library, appeared in an earlier run between `KERNELBASE.dll` and `msvcrt.dll`: it is a Windows decision that I did not control, so do not build on its presence.) Wine reports the opposite order if you ask it with `WINEDEBUG=+loaddll` (`helper.dll` before `plugin.dll`), because its trace line is printed when a module's load completes, and the plugin completes after its dependency: a difference between two *traces*, not between the programs. The tool matters: always say which tool's ordering you are quoting.

<!-- run: cd out && WINEDEBUG=+loaddll wine host.exe 2>&1 | grep ' Loaded ' | grep -o '\(plugin\|helper\)\.dll' -->
```text
helper.dll
plugin.dll
```

**Watching it happen: Process Monitor, `strings.exe` and Sigcheck (run on Windows 11 23H2, 10.0.22631).** The debugger told me the order of the modules. Process Monitor (Sysinternals; `procmon /Quiet /Minimized /BackingFile pm.pml` records, `procmon /Terminate` stops it, `procmon /OpenLog pm.pml /SaveAs pm.csv` turns the log into CSV) tells me what the process *asked the system for*, with a result for each request. The transcripts below are that CSV filtered to one process at a time (time stamps, process ids and addresses are left out). First `greeter.exe Ada`: its image list is itself, `ntdll.dll`, `kernel32.dll`, `KernelBase.dll` and `msvcrt.dll`, and the log file is opened, written with **12 bytes** (`hello, Ada` and CR LF) and closed, as `windows/greeter.log.txt` showed from the other side:

<!-- run: cat windows/sysint/procmon-greeter.txt -->
```text
# greeter.exe Ada   (Process Monitor, the events of this process: starts, images, the log file, exit)
Process Start       greeter.exe Ada
Load Image          greeter.exe
Load Image          ntdll.dll
Load Image          kernel32.dll
Load Image          KernelBase.dll
Load Image          msvcrt.dll
CreateFile          .\greeter.log  SUCCESS
WriteFile           .\greeter.log  SUCCESS  Length: 12
CloseFile           .\greeter.log  SUCCESS
Process Exit        Exit Status: 3
```

Then `host.exe`, in place and with `helper.dll` renamed. The missing static dependency is searched for **after** `plugin.dll` has been mapped, in the application's directory, then in `C:\Windows\System32` and the other system directories (a second pass repeats the search); each miss is a `NAME NOT FOUND`, and the process ends with status 2, which is the same fact as `cannot load plugin.dll` above. (After these the real trace continued through the directories of this machine's `PATH`; they are left out because they belong to the machine.)

<!-- run: cat windows/sysint/procmon-host.txt -->
```text
# host.exe   (everything in place)
Process Start       host.exe
Load Image          host.exe
Load Image          ntdll.dll
Load Image          kernel32.dll
Load Image          KernelBase.dll
Load Image          msvcrt.dll
CreateFile          .\plugin.dll  SUCCESS
Load Image          plugin.dll
CreateFile          .\helper.dll  SUCCESS
Load Image          helper.dll
Process Exit        Exit Status: 0
# host.exe   (helper.dll renamed: the static dependency of plugin.dll is gone)
Process Start       host.exe
Load Image          host.exe
Load Image          ntdll.dll
Load Image          kernel32.dll
Load Image          KernelBase.dll
Load Image          msvcrt.dll
CreateFile          .\plugin.dll  SUCCESS
Load Image          plugin.dll
CreateFile          .\helper.dll  NAME NOT FOUND
CreateFile          C:\Windows\System32\helper.dll  NAME NOT FOUND
CreateFile          C:\Windows\System\helper.dll  NAME NOT FOUND
CreateFile          C:\Windows\helper.dll  NAME NOT FOUND
CreateFile          .\helper.dll  NAME NOT FOUND
CreateFile          C:\Windows\System32\helper.dll  NAME NOT FOUND
CreateFile          C:\Windows\helper.dll  NAME NOT FOUND
Process Exit        Exit Status: 2
```

`strings.exe` (Sysinternals) differs from the Linux `strings` in one useful way: it prints **both** one-byte and UTF-16 strings by default. It finds the plugin's name and its export names as above, and it prints `Click me`, which is a UTF-16 string-table entry of `clicker.exe` that `strings -a` does not show:

<!-- run: cat windows/sysint/strings.txt -->
```text
# strings64 -n 6 host.exe | findstr plugin
plugin.dll
plugin_name
plugin_run
%s is not a plugin
plugin %s: run(2, 3) = %d
# strings64 -n 5 clicker.exe | findstr /c:"Click me"   (the string table is UTF-16: strings.exe prints it)
Click me
```

Sigcheck says who signed a file. The programs of this book are not signed, a Microsoft DLL and a Sysinternals tool are, and `Verified: Signed` here means that the Authenticode signature checks out against the file, not that the file is harmless:

<!-- run: cat windows/sysint/sigcheck.txt -->
```text
# sigcheck64 greeter.exe
Verified: Unsigned
Publisher: n/a
Company: n/a
Description: n/a
MachineType: 64-bit
# sigcheck64 kernel32.dll
Verified: Signed
Publisher: Microsoft Windows
Company: Microsoft Corporation
Description: Windows NT BASE API Client DLL
MachineType: 64-bit
# sigcheck64 Procmon64.exe
Verified: Signed
Publisher: Microsoft Corporation
Company: Sysinternals - www.sysinternals.com
Description: Process Monitor
MachineType: 64-bit
```

The DLL search order in general (the documentation of `LoadLibrary` lists it, the application's directory first) is **written from documentation, not run**, apart from the lines above; the way planting a DLL works is that a name without a path is searched for in those places in that order. A reverse engineer who sees `LoadLibraryA` with a name that comes from outside the program writes that down.

## 21.10 Following execution through Windows libraries

A call to `WriteFile` leaves the program and enters `KERNEL32.dll`. Where does it go? I copied `kernel32.dll`, `kernelbase.dll` and `ntdll.dll` **from the Windows 11 machine** into a temporary directory (they are Microsoft's files and are not kept in the repository) and read them with `pe.py` and `llvm-objdump` (*run on Windows 11 23H2 (10.0.22631): the files; read on Linux*). The export tables first:

<!-- run: cat windows/exports.txt -->
```text
kernel32.dll
    CreateFileA  ordinal 211  rva 0x205f0
    ExitProcess  ordinal 377  rva 0x17fc0
    HeapAlloc  ordinal 877  forwarded to NTDLL.RtlAllocateHeap
    WriteFile  ordinal 1612  rva 0x20a90
kernelbase.dll
    CreateFileA  ordinal 203  rva 0x29e00
    ExitProcess  ordinal 368  forwarded to NTDLL.RtlExitUserProcess
    HeapAlloc  ordinal 890  forwarded to NTDLL.RtlAllocateHeap
    WriteFile  ordinal 1943  rva 0x2bae0
```

On this Windows, `kernel32!HeapAlloc` and `kernelbase!HeapAlloc` are **forwarders**: the export entry is not code but the string `NTDLL.RtlAllocateHeap`, and the loader resolves the name to that function in `ntdll.dll` directly; `kernelbase!ExitProcess` forwards to `NTDLL.RtlExitUserProcess`. `WriteFile` is real code in both libraries. In `KERNEL32.dll` the whole function is one instruction:

<!-- run: cat windows/kernel32-writefile.txt -->
```text
jmp	qword ptr [rip + 0x63b92] #
```

A jump through the DLL's own import table slot: `kernel32!WriteFile` is a **thin wrapper** that passes control to `kernelbase!WriteFile`, which holds the real code (it validates the arguments, prepares an I/O status block and calls into `ntdll.dll`). Wine's `kernel32.dll`, which I looked at before I had the Windows machine, has the same structure: its `WriteFile` is `jmp [IAT slot]` too, and its `HeapAlloc` is a forwarder to `NTDLL.RtlAllocateHeap`.

<!-- run: python3 pe.py exports /usr/lib/x86_64-linux-gnu/wine/x86_64-windows/kernel32.dll | grep -w 'WriteFile\|HeapAlloc' -->
```text
    HeapAlloc  ordinal 695  forwarded to NTDLL.RtlAllocateHeap
    WriteFile  ordinal 1293  rva 0x107d8
```

The bottom layer is `ntdll.dll`, whose exported `Nt` functions are the system calls themselves:

<!-- run: cat windows/ntdll-stubs.txt -->
```text
NtWriteFile:
    mov	r10, rcx
    mov	eax, 0x8
    test	byte ptr [0x7ffe0308], 0x1
    jne	<ZwWriteFile+0x15>
    syscall
    ret
    int	0x2e
    ret
NtCreateFile:
    mov	r10, rcx
    mov	eax, 0x55
    test	byte ptr [0x7ffe0308], 0x1
    jne	<ZwCreateFile+0x15>
    syscall
    ret
    int	0x2e
    ret
NtClose:
    mov	r10, rcx
    mov	eax, 0xf
    test	byte ptr [0x7ffe0308], 0x1
    jne	<ZwClose+0x15>
    syscall
    ret
    int	0x2e
    ret
```

Each is a stub of a few instructions: `mov r10, rcx` (the `syscall` instruction overwrites `rcx`, so the first argument moves to `r10`), `mov eax, N` (the system call **number**), a test of a flag in the shared data page at `0x7ffe0308` (it chooses between `syscall` and the legacy `int 0x2e` entry), and `ret`. On this Windows build `NtWriteFile` is system call `0x8`, `NtCreateFile` `0x55` and `NtClose` `0xf`: **the numbers of build 10.0.22631.6199 and no other**. Microsoft's documentation says the numbers change between Windows versions (I could only look at one version), and for that reason programs call `ntdll`, never the numbers.

```text
    greeter.exe        call [__imp_WriteFile]                 an import: the loader filled this slot
         │
         ▼
    KERNEL32.dll       WriteFile:  jmp [__imp_WriteFile]      one jump (checked above, on Windows)
         │
         ▼
    KERNELBASE.dll     WriteFile:  the real function: validates arguments, builds an I/O status block
         │
         ▼
    ntdll.dll          NtWriteFile:  mov r10, rcx / mov eax, 0x8 / syscall      (this Windows build)
         │
         ▼
    the kernel
```

Why the layering matters to you: if you are asked "what does this program do when it writes?", a breakpoint on `WriteFile` (kernel32) and one on `NtWriteFile` (ntdll) see the same call at different levels of detail, and tools that watch the lowest level (system-call monitors) see activity that the program's own import table never named. [Chapter 22](../22-comparing-linux-and-windows-builds/README.md) puts the Windows layering next to the Linux one.

## 21.11 Guided exercises

Build first: `make`. `check_ch21.py` in `exercises/solutions/ch21/` re-derives every answer.

1. **The console program's contract.** With `greeter.exe`, find out what it does for each of: no arguments, one argument, `--version`, the environment variable `GREETER_NAME` set, and both set. List the Windows APIs behind each behaviour and the flags passed to the call that creates `greeter.log` (read them in the decompilation and look the constants up in the documentation of `CreateFileA`).
2. **Map the commands.** For every menu item of `clicker.exe` (from the menu resource), find the handler in the window procedure. Which IDs share a handler? Which message does the *Exit* item cause the program to handle next?
3. **Read the resources.** List the resources of `clicker.exe`; recover the text of the RCDATA resource and the four strings of the string table, and say which strings the code asks for and where (which function, what ID).
4. **The dependency chain.** Draw the import graph of `host.exe` and `plugin.dll` (static and dynamic). What would happen if `helper.dll` were missing from the directory? (Try it under Wine and report what you see; the Windows transcript is in `windows/host.txt` once you have an answer.)
5. **Window class and creation.** From the decompilation of `WinMain` recover the window class name, the title string's ID, the window's size, and the style of the `BUTTON` control. Give the Windows documentation page or header you used for each constant.
6. **Check the reader.** `pe.py` prints the import table. Compare it with `llvm-readobj --coff-imports` for every program of the chapter: same DLLs and same function counts? What does each tool print that the other does not?

## 21.12 Independent challenge

`out/badge.exe` is a stripped console program. Without the source (`samples/badge.c` is the answer key), find out what it does for no argument, a name, `--list`, and any other argument. Then find **every command-line option the program accepts**, including any that its usage message does not mention, and what each does, including the exit status. Write the result as an investigation report ([Chapter 5](../05-working-in-ghidra/README.md)): what you saw, what you inferred, how you checked it, and what you did not test. The Windows transcript `windows/badge.txt` shows the same behaviour on Windows 11, but do not read it before you have your own result. Hints, in the order you should need them: try the ordinary string search first and note what it finds; the option strings are not where `strings` looks; the messages are not in the code at all.

## 21.13 Documentation exercise

The loop in `WinMain` is `while (GetMessageA(...) > 0)`. In Microsoft's documentation of `GetMessage`, find (a) the three kinds of return value and what each means, (b) why the documentation warns against writing `while (GetMessage(...))`, and (c) what `PostQuitMessage` has to do with the return value. Then verify in the disassembly of `WinMain` which comparison the compiler produced for `> 0` (a signed or an unsigned jump), and say what would happen on error if the loop were written the way the documentation warns against.

## 21.14 Summary

- The PE header's **subsystem** says console or GUI; the entry point belongs to the C runtime, and `main` or `WinMain` is found by following it.
- The **import table** is a list of what a program can do, grouped by DLL: `USER32` means windows, `KERNEL32` means files and processes, and so on. A table of API families is a hypothesis generator.
- A GUI program is a **message loop** plus a **window procedure** reached only through a pointer stored in a `WNDCLASSEX` at the class registration. Find the pointer, name the function, read the `switch` on the message.
- Constants in a decompilation are named in the documentation of the function that receives them; keep `winuser.h` and the function pages open.
- **Resources** hold menus, dialogs, strings, version information and raw data; IDs tie the code to them; strings are UTF-16 and live in blocks of 16.
- **Static and dynamic dependencies** differ: the import table lists the first, the strings and the `LoadLibrary` calls reveal the second.
- Running under Wine is a compatibility-layer result. Say so.

## 21.15 What to carry forward

- [Chapter 22](../22-comparing-linux-and-windows-builds/README.md) builds one program for both platforms and compares the binaries.
- `pe.py` is a reusable reader; the exercises compare it with `llvm-readobj`.
- Chapter 23 (file formats) will use the resource section as an example of a nested format, and Chapter 26 has samples whose imports are deliberately hidden (dynamic resolution).
