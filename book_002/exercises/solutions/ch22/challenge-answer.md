# Chapter 22, independent challenge — `badge.exe`

**Findings** (static, then confirmed under Wine 10.0).

- `file`: PE32+ console x86-64, stripped to an external PDB (no symbols); `pe.py imports` shows `KERNEL32` (GetCommandLineW, GetModuleHandleA, GetStdHandle, WideCharToMultiByte, WriteFile), `USER32` (LoadStringA), `SHELL32` (`CommandLineToArgvW`) and `msvcrt`: the program parses its command line as UTF-16 and prints with `WriteFile`.
- `strings -a badge.exe` finds neither `--list` nor `--night`. `strings -a -el badge.exe` (16-bit little-endian) finds both, and the messages as well: the options are wide-character strings in `.rdata`, compared with `wcscmp`; the messages are in the **string table** (`pe.py strings badge.exe`): 1 `usage: badge NAME | badge --list`, 2 `welcome, %s`, 3 `badge list: (none yet)`, 7 `night shift: doors lock at 22:00`, 8 `unknown option`. IDs 4 to 6 do not exist; 7 is the odd one: the usage message does not mention it.
- Behaviour (run): no argument -> message 1, status 1; `Ada` -> `welcome, Ada`, 0; `--list` -> message 3, 0; **`--night` -> message 7, status 42**; any other argument starting with `--` -> message 8, status 2.

So the hidden option is `--night`: it prints `night shift: doors lock at 22:00` and exits with 42. Not tested: arguments in non-ASCII (the program converts with `WideCharToMultiByte(CP_ACP)`), and behaviour on Windows itself.

On Windows 11 23H2 (`windows/badge.txt`) the five runs give the same messages and exit statuses (1, 0, 0, 42, 2).
