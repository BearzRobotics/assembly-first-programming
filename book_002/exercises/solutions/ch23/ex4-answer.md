# Chapter 23, exercise 4 — find the seam

Ghidra (`book_002/tools/ghidra.sh out/windows/wcount-clang.exe functions`) lists the program's own functions: `count_text` (120 bytes), `main` (366), `plat_read_file` (230), `plat_name` (8), `plat_binary_stdout` (42). Scanning each for calls through the import table (`llvm-objdump`, `__imp_` slots) and, on Linux, calls through the PLT:

| Function | Linux build calls | Windows build calls |
|---|---|---|
| `count_text` | nothing | nothing |
| `plat_name` | nothing (returns a string constant) | nothing |
| `plat_read_file` | `open@plt`, `read@plt`, `close@plt` | `CreateFileA`, `ReadFile` (and `CloseHandle`, through a thunk/register) |
| `plat_binary_stdout` | nothing (a no-op) | `_setmode`, `_fileno`, `__acrt_iob_func` (C runtime) |
| `main` | `printf`, `fprintf`, `fwrite`, `strcmp` (libc) | the C runtime's `printf`, `strcmp`, ... (some through registers) |

The platform layer that touches the *operating system* is `plat_read_file`; `plat_binary_stdout` is the platform layer's contact with the *C runtime*; `main` and `count_text` are portable: `main` calls only the language library, and `count_text` calls nothing at all. In a stripped build the same method applies: sort the functions by whether they call system imports (`CreateFileA`, `ReadFile`) or libc wrappers of system calls (`open`, `read`).
