# Chapter 24, exercise 5 - `strip`

On this machine (`greeter` = `main.o` + `greet.o`, linked by `ld`):

| | `greeter` | stripped copy |
|---|---|---|
| file size | 8,960 bytes | 8,504 bytes (about 5% smaller) |
| `nm` | `_start`, `print_greeting`, `greeting_count`, ... | `nm: g2: no symbols` |
| runs? | prints the greeting twice, exit 2 | **identical**: prints the greeting twice, exit 2 |

`strip` deletes `.symtab`, `.strtab` and (with `-g`) the debug sections. None of that is needed to run: the kernel reads
the *program headers*, not the symbols. It is needed to **debug and to read** the file: after stripping you cannot
`break print_greeting` or see names in `objdump -d`. The savings are small here because the program is tiny; they are
large for a C++ program with full debug information. `check_ch24.py` re-measures this and checks the three claims
(smaller, no symbols, same behavior).
