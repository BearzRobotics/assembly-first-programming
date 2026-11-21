# Chapter 13, exercise 4 - the ladder

`load_first_line` (`0x401452`) acquires two resources in order: a `FILE` (`fopen`, kept in `rbp`) and a 256-byte buffer (`malloc`, `rbx`). The cleanup chain is `4014c1` (`free(buf)`), `4014c9` (`fclose(f)`), `4014d1` (return `r12d`).

| failure | resources held | enters the chain at | returns |
|---|---|---|---|
| `fopen` returns null | none | `4014d1` (just return) via `401500` | -1 |
| `malloc` returns null | the file | `4014c9` (`fclose`) via `4014f8` | -1 |
| `fgets` returns null (an empty file) | file, buffer | `4014c1` (`free`, then `fclose`) via `4014f0` | -2 |
| the line does not fit (`strlen >= cap`) | file, buffer | `4014c1` | -3 (`r12d` was set to -3 before the test) |
| success (`strcpy`) | file, buffer | `4014c1` via `4014dd` after `r12d = 0` | 0 |

Verified by calling the function from gdb with four inputs: a missing file (-1), an empty file (-2), a two-line file with a 4-byte buffer (-3), the same file with a 32-byte buffer (0). The `malloc` failure is not reachable without making `malloc` fail, so its row comes from the code only.
