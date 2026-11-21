# Chapter 22, exercise 1 — the console program's contract

All runs are **under Wine 10.0** (`WINEDEBUG=-all wine out/greeter.exe ...`), the decompilation is Ghidra 12.2's (`book_002/tools/ghidra.sh out/greeter.exe decompile main`).

| Invocation | Output | Exit status |
|---|---|---|
| (nothing) | `hello, world` | 5 |
| `Ada` | `hello, Ada` | 3 |
| `--version` | `greeter 1.0 (chapter 22)` | 0 |
| `GREETER_NAME=Zed`, no argument | `hello, Zed` | 3 |
| `GREETER_NAME=Zed Ada` | `hello, Ada` (the argument wins) | 3 |

The status is `strlen(name)`; `--version` is tested with `strcmp(argv[1], "--version")` before anything else and returns early (no log line).

APIs: `GetStdHandle(0xfffffff5)` (the 32-bit value of -11 = `STD_OUTPUT_HANDLE`), `WriteFile` (through the program's `put` helper), `GetEnvironmentVariableA("GREETER_NAME", buf, 0x40)` (used only when there is no argument; accepted when the result is 1 to 63), `lstrcpynA`, `lstrcatA`, `CreateFileA`, `CloseHandle`.

`CreateFileA("greeter.log", 4, 1, NULL, 4, 0x80, NULL)`: desired access `4` = `FILE_APPEND_DATA`; share mode `1` = `FILE_SHARE_READ`; creation disposition `4` = `OPEN_ALWAYS` (open it, or create it if missing); flags and attributes `0x80` = `FILE_ATTRIBUTE_NORMAL`. Source: the documentation of `CreateFileA` and `winnt.h`/`fileapi.h`. The log gets the same line the console gets, ending in `0d 0a`.

The same table on Windows 11 (`windows/greeter.txt`, `windows/greeter.log.txt`): identical output and exit statuses; the log holds `hello, world`, `hello, Ada`, `hello, Zed`, each ending in `0d 0a`.
