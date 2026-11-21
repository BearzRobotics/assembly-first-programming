# Chapter 19, independent challenge: `mystery18.exe`

- **Machine, subsystem:** x64, PE32+, `windows (GUI)`, an EXE.
- **Imports:** `KERNEL32.dll`: `ExitProcess`, `GetTickCount`; `USER32.dll`: `MessageBoxA`. So it shows a message box, reads a millisecond tick counter and exits.
- **DllCharacteristics 0x8000:** only `TERMINAL_SERVER_AWARE`. No `DYNAMIC_BASE`, `HIGH_ENTROPY_VA` or `NX_COMPAT`; with the fixed image base 0x400000 that means the linker was told not to relocate or mark data non-executable. Built on purpose that way, or by an old or unusual toolchain.
- **PDB name as recorded:** `C:\build\vault\release\mystery18.pdb`. From it: a Windows build machine (a drive letter and backslashes), a build directory `C:\build`, a project called `vault` and a `release` configuration. (In this sample the path was set by `/pdbaltpath`; in your own work the linker writes the path it used, so a path like `C:\Users\<name>\...` can even leak a user name.)
- **Symbol-server key:** `mystery18.pdb/<GUID without dashes>1/mystery18.pdb` (age 1; the GUID is printed by `pe_info.py --debug`).
- **A matching PDB beside it?** Yes: `out/mystery18.pdb` has the same GUID and age (`guidmatch.py` prints `match`). The *recorded* path points to a directory that does not exist here, so a debugger would find the PDB beside the executable, not at the recorded path.

Answer key: `samples/mystery18.c`. `check_ch19.py` re-derives every item.
