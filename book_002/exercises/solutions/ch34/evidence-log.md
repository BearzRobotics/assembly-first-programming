# Evidence log for the reference report (Chapter 34)

| # | Date-free record: command (run in book_002/chapters/34-project-windows-application) | What it showed | Claim |
|---|---|---|---|
| E1 | `file out/stockroom.exe` | PE32+, console, x86-64 | C1 |
| E2 | `python3 pe.py headers out/stockroom.exe` | image base 0x140000000, entry rva 0x1420, subsystem 3 | C1 |
| E3 | `x86_64-w64-mingw32-nm out/stockroom.exe` | `no symbols` | C2 |
| E4 | `python3 pe.py imports out/stockroom.exe` | KERNEL32, ADVAPI32, msvcrt; the ten names | C3 |
| E5 | `../../tools/ghidra.sh out/stockroom.exe functions` | 163 functions; main 0x140001509 (1984) | C4 |
| E6 | `../../tools/ghidra.sh out/stockroom.exe decompile 0x140001509` | ini keys, registry, LoadLibraryA, FNV constants | C5 |
| E7 | `cd out/lab && ../../winerun.sh stockroom.exe list` (and low, value, report, version) | the command table | C6, C7 |
| E8 | the same with other words, an ini without audit | `unknown command` | C8 |
| E9 | edited ini (low=120, 121; datafile; plugin) | threshold, exit 3, exit 4 | C9, C10 |
| E10 | `STOCKROOM_LOG=run.log ...`; `winerun.sh reg add HKCU\Software\Stockroom ...` | log lines; currency prefix | C11 |
| E11 | data files with damaged lines, 70 rows | skip rules, 64-row limit | C12 |
| E12 | `audit=1` ini; Python FNV-1a re-computation | `audit: dbf6be5c` | C13 |
| E13 | our plug-in `probe_plugin.c` | 24-byte rows, qty at 16, price at 20 | C14 |
| E14 | `python3 apitrace.py --only ... stockroom.exe report` | call counts | C15 |

Environment of every run: Ubuntu, Wine 10.0 (private prefix, headless), MinGW-w64 GCC 13-win32, Ghidra 12.2. Nothing on Windows.
