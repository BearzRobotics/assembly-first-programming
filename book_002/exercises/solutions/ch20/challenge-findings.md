# Chapter 20, independent challenge: `unknown20.exe`

| Interface | Finding | Evidence |
|---|---|---|
| Environment | `UNKNOWN20_LEVEL` (an integer, default 1); `UNKNOWN20_HOLD` (milliseconds to sleep while holding the event) | `apitrace.py --strings` (`GetEnvironmentVariableA`) |
| Named object | an event `Local\book2-unknown20`; if it already exists (another copy running in the same session) the program prints `another copy is running` and exits 3 | `CreateEventW` string; two copies started together |
| Registry | reads `HKCU\Software\BookTwo\Unknown`, value `Mode` (REG_SZ; default `quiet`); `verbose` makes it print `unknown20: level N` | `RegOpenKeyExA` string, runs with the value present and absent |
| File | creates (truncates) `C:\ch20-unknown.txt` with `level=N mode=M` | `CreateFileW` string |
| DLL | loads `plug2.dll` (by bare name) only when level >= 2 | `loadtrace.py` with `UNKNOWN20_LEVEL=2` |
| Exit status | the level (1 by default), or 3 when another copy holds the event | runs |

`Local\` names are per logon session: two copies in different sessions would not see each other (the two copies in the checker run under one virtual display, in one Wine session). `check_ch20.py` exercises every row.
