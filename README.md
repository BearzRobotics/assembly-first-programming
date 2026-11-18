# Assembly-First Programming

A beginner-oriented introduction to programming through x86-64 Linux assembly (LLVM `llvm-mc`, Intel syntax).

- [spec.md](book_001/spec.md) — project specification
- [outlines/](outlines/) — the outlines of the series: [Book 1, this book](outlines/book_001.md), [Book 2, Reverse Engineering](outlines/book_002.md), [Book 3, Systems Programming](outlines/book_003.md)
- [decisions.md](book_001/decisions.md) — resolved open questions

## The series

This repository holds three books. **Book 1, *Assembly-First Programming*,** (31 chapters) lives in `book_001/`. **Book 2, *Reverse Engineering*,** (36 chapters, with Windows chapters run on a real Windows 11 machine) teaches how to investigate programs that already exist: Ghidra, Linux first, then a native Windows part; it lives in `book_002/`. **Book 3, *Systems Programming*,** (36 chapters) builds the software beneath the software, with Zig 0.17.1 as the main language and assembly only where the hardware requires it; it lives in `book_003/`. All three are written; each is a draft that the tests keep honest. The outlines are in [outlines/](outlines/). The Linux and WSL setup of Book 1's Appendix A applies to all three books and is included in each.

Build one book or all of them (each produces a PDF, a plain-text file, one Markdown file and one HTML page in `build/`):

```console
$ make book1      # build/assembly-first-programming.*
$ make book2      # build/reverse-engineering.*
$ make book3      # build/systems-programming.*  (skipped until it has chapters)
$ make books      # all of them
```

## Getting it

```console
$ git clone https://github.com/BearzRobotics/assembly-first-programming.git
$ cd assembly-first-programming
```

## What is in the book

Five parts, 27 chapters so far (the outline plans 31, with four more capstones): first contact with the machine (1-4); learning to program (5-11); building abstractions, which includes records, algorithms, dynamic memory, the data structures (stack, queue, dynamic array, list), **data-oriented design**, and then the **common data structures** (hash tables, trees and heaps, allocators, sorting and bitsets) and files (12-21); seeing and fixing what happens: debugging, documentation, linking, C FFI, finishing the project (22-26); and beyond Linux (27 and the capstones). The running project is a tabletop role-playing character manager; each chapter's *OSE milestone* adds one thing to it, and `projects/ose-character-manager/README.md` lists the stages. `projects/ose-character-manager/example-dod/` is a worked solution to the book's end-of-project challenge.

## Layout

| Directory | Contents |
|---|---|
| `build/` | Assembled book output (`make books`; not committed) |
| `book_002/`, `book_003/` | Book 2 (*Reverse Engineering*) and Book 3 (*Systems Programming*): their own `chapters/`, `appendices/`, `exercises/solutions/` |
| `outlines/` | The outline of each book |
| `tools/` | The build (`build_pdf.py`), the test runner and the prose checker, shared by all three books |
| `book_001/chapters/` | One directory per chapter: prose, examples, Makefile (the capstones, BIOS, UEFI, Arduino and RISC-V, are chapters 27 to 30; the optional Windows project is the end of chapter 25) |
| `book_001/exercises/` | Chapter exercises |
| `book_001/debugging/` | `broken/` programs and `solutions/` (spoilers) |
| `book_001/projects/ose-character-manager/` | The evolving OSE CLI project |
| `book_001/appendices/` | Setup guide (A) and **cheat sheets**: instructions (B), registers/flags/ABI (C), system calls (D), debuggers and tools (E), ASCII and extended ASCII tables (F) |
| `reference/` | Links to official documentation |

## Toolchain

Linux x86-64 (WSL is fine): `llvm-mc` (package `llvm`), `make`, `ld`, `lldb`, `gdb`, `gcc`, `strace`, `git`, `objdump`, `readelf`, `nm`; later also `clang`, `ltrace`, `qemu-system-x86_64`. To build the book as PDF, plain text, Markdown and HTML (`make pdf`): `pdftotext` and `pdfinfo` (`poppler-utils`) and the Python packages `reportlab`, `markdown-it-py` and `pygments` (no browser needed).

Setting up Linux: Windows users use WSL; macOS and everyone else use a virtual machine (VirtualBox, or UTM on Apple Silicon). See [appendices/A-linux-wsl-setup.md](book_001/appendices/A-linux-wsl-setup.md) and Chapter 2 §2.1.

## Testing

Everything in the book is tested, including the prose:

```console
$ tools/run_tests.sh                    # every chapter's, stage's and solution's `make test`, then the prose and exercise checks
$ make -C book_001/chapters/16-data-oriented-design test    # one chapter: programs, models, fuzz tests, controls, prose
$ python3 -I tools/check_prose.py book_001/chapters/17-hash-tables   # only the prose: do the listings, outputs and numbers match the code?
$ python3 -I tools/check_prose.py --only-exercises          # does every exercise have a solution in the repository?
```

Chapter 22's core-file test needs `core_pattern` to be a plain file name (on Ubuntu, `sudo sysctl kernel.core_pattern=core` or stop `apport`). The book times its experiments inside the programs, so it does not need `perf`. The test suite is slow on a busy machine (the audit's fuzz step has a 30-second limit per input).

Run `make check-tools` to verify. The install commands are in [Appendix A §A.4](book_001/appendices/A-linux-wsl-setup.md).
