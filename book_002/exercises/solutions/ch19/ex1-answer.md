# Chapter 19, exercise 1: what is it?

| file | machine | format | subsystem | kind | image base |
|---|---|---|---|---|---|
| `symdemo.exe` | x64 | PE32+ | console | EXE | 0x140000000 |
| `hello_mingw.exe` | x64 | PE32+ | console | EXE | 0x140000000 |
| `mystery18.exe` | x64 | PE32+ | windows (GUI) | EXE | 0x400000 |

Evidence: `python3 -I pe_info.py --headers FILE` and `llvm-objdump -p FILE` (fields `Magic`, `Subsystem`, `ImageBase`) agree; `file FILE` shows the subsystem in brackets. The image base 0x400000 of `mystery18.exe` is not the 64-bit default; the linker was asked for it (`/base`).
