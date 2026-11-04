# Assembly-First Programming

A beginner-oriented introduction to programming through x86-64 Linux assembly (NASM, Intel syntax).

- [spec.md](spec.md) — project specification
- [outline.md](outline.md) — book outline
- [decisions.md](decisions.md) — resolved open questions

## Layout

| Directory | Contents |
|---|---|
| `book/` | Assembled book output |
| `chapters/` | One directory per chapter: prose, examples, Makefile |
| `exercises/` | Chapter exercises |
| `debugging/` | `broken/` programs and `solutions/` (spoilers) |
| `projects/ose-character-manager/` | The evolving OSE CLI project |
| `capstones/` | Windows CLI (optional), BIOS, UEFI, Arduino, RISC-V |
| `reference/`, `appendices/` | Reference material |

## Toolchain

Linux x86-64 (WSL is fine): `nasm`, `make`, `ld`, `gdb`, `gcc`, `clang`, `objdump`, `readelf`, `nm`, `qemu-system-x86_64`. To build the PDF (`make pdf`): `google-chrome` (or Chromium), `pdftotext` (`poppler-utils`), and the Python packages `markdown-it-py` and `pygments`.

Windows users: set up WSL first; see [appendices/A-linux-wsl-setup.md](appendices/A-linux-wsl-setup.md) and Chapter 2 §2.1.

Run `make check-tools` to verify.
