# Chapter 23, exercise 3 — missing and unreadable

| Input | Linux build | Windows build (under Wine 10.0) |
|---|---|---|
| `nosuch` (does not exist) | `wcount: cannot read nosuch`, exit 1; `strace`: `openat(AT_FDCWD, "nosuch", O_RDONLY) = -1 ENOENT` | the same message, exit 1 |
| `samples` (a directory) | the same message, exit 1; `strace`: `openat(...) = 3`, then `read(3, ..., 65536) = -1 EISDIR`: the **open succeeds** and the **read fails** | the same message, exit 1 |

What each layer does: the platform layer returns -1 in every failing case (`open`/`read` returning negative on Linux; `CreateFileA` returning `INVALID_HANDLE_VALUE`, or `ReadFile` returning 0, on Windows) and the **shared core** reports it: `wcount: cannot read PATH` on standard error and exit status 1. The two platform layers hide the different failure modes (`errno` values on Linux, `GetLastError` codes on Windows) behind one convention, and the core cannot tell which call failed. On the directory: the Linux open succeeds and the read fails (`EISDIR`); On Windows it is the **open** that fails: `windows/createfile.txt` (a PowerShell script calling `CreateFileA` directly, run on Windows 11 23H2, build 10.0.22631.6199) shows `nosuch`: `INVALID_HANDLE_VALUE`, `GetLastError` = 2 (`ERROR_FILE_NOT_FOUND`); `samples` (a directory): `INVALID_HANDLE_VALUE`, error 5 (`ERROR_ACCESS_DENIED`); and the same directory with `FILE_FLAG_BACKUP_SEMANTICS` (0x02000000) returns a handle. The messages and exit statuses of the Windows build on the real machine are in `windows/errors.txt`: the same two lines and exit 1 each.
