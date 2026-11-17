# Chapter 34, exercise 1 — identify the program and its dependencies (milestone M1)

Commands (in `book_002/chapters/34-project-windows-application`): `file out/stockroom.exe`, `python3 pe.py headers out/stockroom.exe`, `python3 pe.py imports out/stockroom.exe`, `x86_64-w64-mingw32-nm out/stockroom.exe`.

- PE32+ (`file`: `PE32+ executable for MS Windows 5.02 (console), x86-64 (stripped to external PDB), 9 sections`), machine AMD64, subsystem 3 (console), image base `0x140000000`, entry point `0x140001420` (the C runtime's `mainCRTStartup`, not the program's `main`).
- Built by MinGW-w64 (the C runtime start-up code and the `.pdata` / `.xdata` / `.rdata` layout say so; an `__mingw_invalidParameterHandler` is in the unstripped build); stripped: `nm` says `no symbols`.
- Dependencies (import table): `KERNEL32.dll`, `ADVAPI32.dll`, `msvcrt.dll`. Named imports that matter: `GetPrivateProfileStringA`, `GetPrivateProfileIntA`, `CreateFileA`, `ReadFile`, `WriteFile`, `GetEnvironmentVariableA`, `LoadLibraryA`, `GetProcAddress`, `GetStdHandle` from KERNEL32; `RegGetValueA` from ADVAPI32. These nine names already predict the program: an ini file, a data file read with `ReadFile`, an environment variable, a registry value, and a plug-in loaded by name.
- Nothing of this was run on Windows: `pe.py` and `llvm-readobj` read the file, Ghidra 12.2 read it, and the program ran under Wine 10.0. Checked by `check_ch34.py` (claims C1-C3).
