# Assembly-First Programming

A beginner-oriented introduction to programming through x86-64 Linux assembly (LLVM `llvm-mc`, Intel syntax).

- [spec.md](spec.md) — project specification
- [outline.md](outline.md) — book outline
- [decisions.md](decisions.md) — resolved open questions

## Getting it

```console
$ git clone https://github.com/BearzRobotics/assembly-first-programming.git
$ cd assembly-first-programming
```

## Layout

| Directory | Contents |
|---|---|
| `book/` | Assembled book output |
| `chapters/` | One directory per chapter: prose, examples, Makefile |
| `exercises/` | Chapter exercises |
| `debugging/` | `broken/` programs and `solutions/` (spoilers) |
| `projects/ose-character-manager/` | The evolving OSE CLI project |
| `capstones/` | Windows CLI (optional), BIOS, UEFI, Arduino, RISC-V |
| `appendices/` | Setup guide (A) and **cheat sheets**: instructions (B), registers/flags/ABI (C), system calls (D), debuggers and tools (E), ASCII and extended ASCII tables (F) |
| `reference/` | Links to official documentation |

## Toolchain

Linux x86-64 (WSL is fine): `llvm-mc` (package `llvm`), `make`, `ld`, `lldb`, `gdb`, `gcc`, `strace`, `git`, `objdump`, `readelf`, `nm`; later also `clang`, `ltrace`, `qemu-system-x86_64`. To build the book as PDF, plain text, Markdown and HTML (`make pdf`): `pdftotext` and `pdfinfo` (`poppler-utils`) and the Python packages `reportlab`, `markdown-it-py` and `pygments` (no browser needed).

Setting up Linux: Windows users use WSL; macOS and everyone else use a virtual machine (VirtualBox, or UTM on Apple Silicon). See [appendices/A-linux-wsl-setup.md](appendices/A-linux-wsl-setup.md) and Chapter 2 §2.1.

Run `make check-tools` to verify. The install commands are in [Appendix A §A.4](appendices/A-linux-wsl-setup.md).
