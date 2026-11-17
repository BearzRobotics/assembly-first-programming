# Chapter 20, documentation exercise

1. "Dynamic-link library search order": for a bare name with "safe DLL search mode" on: the application directory (and the loaded-DLL list and known DLLs first), the system directory, the 16-bit system directory, the Windows directory, the current directory, then the directories in `PATH`. `SetDllDirectory("")` removes the current directory from the standard search, and `LoadLibraryEx` with `LOAD_LIBRARY_SEARCH_*` flags restricts it. Section 20.7's experiment confirms the current directory is searched (on Wine and on Windows 11).
2. `CreateFile` with `CREATE_ALWAYS`: creates a new file, or if it exists overwrites it, and sets the last error to `ERROR_ALREADY_EXISTS` (183) *even though the call succeeds*. (From the documentation; a test line is easy to add to `apisurvey`.)
3. `REG_SZ` = 1, `REG_DWORD` = 4 (`winnt.h`): matches `type 1 = REG_SZ` and `type 4 = REG_DWORD` in the output.
