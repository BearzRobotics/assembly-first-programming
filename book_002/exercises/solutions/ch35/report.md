# Technical report: stockroom.exe (Chapter 35 reference report)

Analyst: the author of Book 2. Subject: `out/stockroom.exe` with its two plug-ins, built by `make` in `book_002/chapters/35-project-windows-application`.
Each finding carries a claim number (C1, C2, ...). `check_ch35.py` re-derives every claim from the files; a claim that is not checked is not in this report.

## 1. Summary
`stockroom.exe` is a 64-bit console program that keeps a small stock list. It reads an ini file and a CSV data file from the current directory, optionally a
registry value and an environment variable, and offers the commands `list`, `low`, `value`, `report` and `version`. `report` loads a plug-in DLL named in the
ini file and calls its export `Render`. One more command, `audit`, is not in the usage text: it exists only when the ini file says `audit=1`, and prints a
32-bit FNV-1a hash of the stock quantities. It starts no process, opens no network connection and writes only to the log file named by the environment.

## 2. Scope, method, what was not done
Static: `pe.py`, `llvm-readobj`/`objdump -p`, Ghidra 12.2 (headless). Dynamic: the program was run under **Wine 10.0** in a private prefix, headless, and
traced with Wine's `+relay` (`apitrace.py`). **No run happened on Windows**: every "ran" below means "ran under Wine". The debugger step (WinDbg) is not done;
a script for it is in the chapter, marked "from the documentation, not run". Source code was not used until the findings were written (the key is `samples/stockroom.c`).

## 3. Identification
C1: PE32+, machine AMD64, subsystem 3 (console), image base `0x140000000`, entry point RVA `0x1420` (the C runtime's start-up, not `main`).
C2: the file has no symbol table (`nm`: `no symbols`); the compiler's library start-up code identifies a MinGW-w64 build.

## 4. Dependencies
C3: three DLLs: `KERNEL32.dll`, `ADVAPI32.dll`, `msvcrt.dll`. Ten imported names predict the behaviour: `GetPrivateProfileStringA`, `GetPrivateProfileIntA`
(an ini file), `CreateFileA` + `ReadFile` (a data file), `WriteFile` + `GetStdHandle` (output), `GetEnvironmentVariableA` (an environment variable), `RegGetValueA`
(a registry value), `LoadLibraryA` + `GetProcAddress` (a plug-in). Nothing imports process creation (`CreateProcess`, `WinExec`, `ShellExecute`) or sockets.

## 5. Architecture
C4: Ghidra finds 163 functions, almost all C runtime. The program's own code is `main` at `0x140001509` (1984 bytes: configuration, data loading, parsing and the
five commands are inlined into it) and two helpers: `put` at `0x140001480` (53 bytes: `WriteFile` to stdout) and `putf` at `0x1400014b5` (84 bytes: formats into a 512-byte buffer, then calls `put`).
C5: the decompilation of `main` shows the five `GetPrivateProfile*` calls, `RegGetValueA(HKEY_CURRENT_USER, "Software\\Stockroom", "Currency", ...)`,
the environment variable `STOCKROOM_LOG`, the command comparison chain, the constants `0x811c9dc5` and `0x1000193` (FNV-1a), and
`LoadLibraryA` followed by `GetProcAddress(hModule, "Render")`.

## 6. Inputs
C9: `stockroom.ini` in the current directory: `[store] name`, `datafile` (default `items.csv`), `plugin` (default `report_text.dll`), `audit`; `[limits] low` (default 5).
`low` lists rows with quantity **strictly less** than the limit (limit 120: a row of 120 is not low; 121: it is). An unreadable data file: message `cannot read NAME`, exit 3.
C11: the environment variable `STOCKROOM_LOG` names a file; each run that gets past loading appends `cmd=COMMAND rows=N` and CR LF. The registry value
`HKCU\Software\Stockroom\Currency` (a string) replaces the default currency prefix `$` (with `EUR`: `total: EUR115.87`; deleted again: `$`).

C16: the program names its ini file `.\stockroom.ini`, with the leading `.\`: the documentation of `GetPrivateProfileStringA` says a name without a full path is searched in the Windows directory (quoted in `doc-answer.md`), and under Wine a bare `stockroom.ini` is indeed not found in the current directory while `.\stockroom.ini` is.

## 7. Commands (lab data: 7 good rows, one damaged line)
C6: `version` prints `stockroom 1.0 (book 2, chapter 35)`, exit 0; no argument prints the usage line, exit 2.
C7: `list` prints `Workshop North: 7 item(s)` and one line per row, prices as `$D.CC`; `low` prints `LOW sku qty`, exit 5 when it printed anything, else 0; `value` prints
`total: $115.87` (sum of quantity times price in cents: 11587); `report` prints what the plug-in renders.
C8: every other word, including `audit` while it is disabled, prints `unknown command: WORD` and exits 2.

## 8. The data file
C12: one row per line, `sku,qty,price_in_cents`. A line starting with `#` is a comment (not counted). A line is **bad** when it does not have three fields, the sku is
empty or longer than 15 characters, or the quantity or price is negative; bad lines are skipped and counted, and `skipped N bad line(s)` goes to standard error. At most 64 rows are kept;
the rest count as bad lines.

## 9. The plug-in interface
C14: `Render(const Row *rows, int n, char *out, int cap)`; `Row` is 24 bytes: `char sku[16]` at 0, `int qty` at 16, `int price` at 20 (proved with a plug-in of our own,
`probe_plugin.c`: stride 24, values at offsets 16 and 20). Both shipped plug-ins export `Render` (ordinal 1) and `Version` (ordinal 2); the program uses only `Render`.
C10: the plug-in is loaded **by the name in the ini file** with `LoadLibraryA`, so Windows' DLL search order decides which file is loaded (not tested on Windows).
A name that cannot be loaded: `cannot load plugin NAME`, exit 4. A DLL without `Render` (for instance `kernel32.dll`): `plugin has no Render`, exit 4.
`report_text.dll` prints `SKU xQTY = SUBTOTAL`; `report_csv.dll` prints a header `sku;qty;cents` and `SKU;QTY;SUBTOTAL` lines.

## 10. The hidden command
C13: `audit` works only when the ini file contains `audit=1` under `[store]`. It prints `audit: XXXXXXXX`: the 32-bit FNV-1a hash (offset basis `0x811c9dc5`, prime `0x01000193`)
of the text `sku:qty;` for every row in file order. On the lab data it is `dbf6be5c` (reproduced with a Python script). The price is not part of it: changing only a price leaves it unchanged;
changing a quantity does not. Its purpose is not stated anywhere in the program: it looks like an integrity check of the stock levels. That is an inference.

## 11. Windows API use
C15: the program's own calls in one `report` run (Wine `+relay`): `GetPrivateProfileStringA` 3 times, `GetPrivateProfileIntA` twice, `RegGetValueA` once, `CreateFileA` once (the data file) with
`ReadFile` once, `LoadLibraryA` once, `GetProcAddress` once. (The log file is opened only when `STOCKROOM_LOG` is set.)

## 12. Exit codes
0 success; 2 usage or unknown command; 3 data file unreadable; 4 plug-in problem; 5 `low` found rows (C6-C8, C9, C10).

## 13. Limits
Not tested: behaviour on real Windows (the DLL search order, the ini file's handling of Unicode, the registry on a real system); a debugger session; the effect of a data file larger than 8191 bytes
(the decompilation shows one `ReadFile` of at most 0x1fff = 8191 bytes: C5; the consequence was not run); non-ASCII sku text.
