# language-checks: the evidence behind every "Transfer" section

Each chapter ends with a **Transfer** section: how its idea looks in C, Rust, Zig, Python, and other languages. The rule for the book is that **every claim there is backed by source that was built and run**. This directory holds those sources.

- `make` reruns every check and prints the output. `make ch07` runs one chapter's checks.
- `make results` saves the output, with the tool versions, in [`results.txt`](results.txt). That file is the record the chapters quote from.
- `make clean` removes the `out/` build directory (the Rust `rand` build is large).

Files are named `chNN_what.ext`, where `NN` is the chapter whose Transfer section uses them.

## Tested with

GCC 15.2.0, rustc 1.99.1 (edition 2024) and cargo 1.99.1, Zig 0.17.0, Python 3.14.4, glibc 2.43, strace 6.19, on Ubuntu 26.04 under WSL 2. The Rust `rand` crate check needs network access to crates.io and was built with `rand` 0.10.3. **Language tools change quickly** (Rust and Zig especially): if a check fails on your versions, read the error first; often it is a renamed function.

## What is checked

| Chapter | Claim checked | Files |
|---|---|---|
| 1 | an interpreter is itself a machine-code program | (a `file` command) |
| 2 | `print` in Python, C, Rust, and Zig ends in a `write`-family system call | `ch02_hello.*` |
| 3 | signed/unsigned `char`; overflow in C, Python, Rust, Zig | `ch03_*` |
| 4 | integer division by zero in each language | `ch04_divzero.*` |
| 5 | comparing a signed with an unsigned value | `ch05_compare*.*` |
| 6 | loops at the machine level; a Python bytecode loop | `ch06_*` |
| 7 | `a[i]`, bounds checks, Python list sizes | `ch07_*` |
| 8 | the length of a UTF-8 string in each language | `ch08_len.*` |
| 9 | tail calls, stack traces, stack overflow | `ch09_*` |
| 10 | `gets`, `scanf`, parsing numbers, reading a line | `ch10_*` |
| 11 | seeded generators in each language | `ch11_*` (and the `ch11_rust_rand` Cargo project) |
| 12 | struct layout in Rust, Zig, and Python | `ch12_*` |
| 13 | library `sort`/`binary search` in C, Rust, Python, Zig, with comparisons counted | `ch13_sortsearch.*` |
| 14 | which system call each allocator makes; use after free; how `Vec`, lists, `ArrayList` grow | `ch14_*` |
| 20 | object files, linking, and calling across languages | `chapters/20-linking/languages/` (its own Makefile) |

## Adding a check

When a new chapter's Transfer section says something about another language, add a small source file here named for the chapter, add it to the Makefile, run `make results`, and quote the result. If a claim cannot be checked on the machines available (for example, a language that is not installed), leave the claim out of the book.
