# Decisions

Resolutions of the open items in spec.md §13. Items marked **deferred** get decided when the relevant chapter is written.

| # | Topic | Decision |
|---|---|---|
| 1 | Format | Markdown source; PDF built by `make pdf` (`tools/build_pdf.py`: markdown-it-py + pygments, printed by headless Chrome). pandoc/LaTeX was the first plan, but those packages were not installable without administrator rights; the Chrome pipeline needs no extra installs here and can be swapped for pandoc later. Voice: neutral textbook, friendly tone. |
| 2 | Chapter count | Keep 26 chapters; the count can be explained in the intro if needed. |
| 3 | OSE rules | Simplified rules, labeled as simplified; original character data; no copied tables or text. Check OSE licensing before publishing. |
| 4 | Save format | INI-style text file (`[section]`, `key=value`). Binary formats are contrasted briefly in Chapter 16. |
| 5 | Toolchain baseline | Ubuntu 26.04 (author's environment, GCC 15.2, Clang 21.1). CI strategy deferred. |
| 6 | BIOS stretch | Deferred. |
| 7 | Compilers | Show both GCC and Clang in Chapter 20. Both accept `-masm=intel`, so AT&T is taught for reading only; readers can ask either compiler for Intel output. |
| 8 | AVR tooling | Deferred. |
| 9 | RISC-V details | Deferred. |
| 10 | Windows tooling | Deferred. |
| 11 | Solutions | Same repository, clearly marked as spoilers. |
| UEFI | Build method | Deferred to Chapter 23. |
| Tools | Install command | Core: `llvm make binutils lldb gdb gcc strace git`. Optional/later: `clang`, `ltrace`, `qemu-system-x86`, and the PDF-build packages. One command and a table are in Appendix A §A.4; `make check-tools` groups them. `strace` is used from Chapter 2; `ltrace` from Chapter 20. |
| Env. | Non-Windows readers | Virtual machine: VirtualBox on x86-64 hosts (Intel Mac, etc.); on Apple Silicon/ARM, UTM (QEMU) emulating a full x86-64 PC. VirtualBox cannot run x86 guests on Apple Silicon (its manual says so). QEMU *user-mode* emulation is deliberately not recommended: readers should work in a complete x86-64 Linux environment. |
| Languages | Transfer sections | Compare with C, Rust, Zig, and Python. Every claim is verified by running code kept in `reference/language-checks/` (R13); results and tool versions in `results.txt`. Tested: GCC 15.2, rustc 1.99.1 (edition 2024), Zig 0.17.0, Python 3.14.4. Go, Java, and JavaScript are not mentioned because they are not installed and so cannot be verified. |
| OSE licensing | Simplified rules, original data | The book copies no OSE text or tables. Publisher's page (read 2026-11-04): OSE Third-Party License for publishers; the Open Game License route for material from pre-2026 printings; a new third-party license for the 2026 edition; a Creative Commons SRD planned for early 2027. If real OSE content is ever reproduced, use the license for that printing and add its notices. Chapter 1 links the publisher's page. |
| Voice | First person | The author's first-person "I" is kept (author's decision). Statements such as "I tested" are verification claims: re-run `make test` and `make check-links` while reading through before publishing. |
| Ch. 20 | C environment on Windows | Suggest MSYS2 (UCRT64 default; CLANG64 for LLVM) or LLVM/Clang from official releases; cite their official docs. Not required for the core curriculum. |
| Assembler | Toolchain | **llvm-mc replaces NASM** (author decision, 2026-11-06). Intel syntax via `.intel_syntax noprefix`; objects with `llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g`; linking with GNU `ld` (lld optional); inspection with `llvm-objdump`/`llvm-objcopy`/`llvm-nm`/`llvm-readelf` alongside binutils. Reason: one LLVM build with all backends targets x86, ARM, RISC-V, AVR; GCC/`as` need a build per target. NASM is acknowledged in Chapter 1 and converted in Appendix B §B.10-B.11. Verified that `.code16` + `-triple=i686-none-elf` + `ld -m elf_i386 -Ttext=0x7c00 --oformat binary` produces a correct 512-byte boot sector (Chapter 22). All 150 sources were converted with a script and checked against NASM builds: identical program output and all test suites pass. |
| Debugger | LLDB first | **LLDB is the primary debugger, GDB the alternative** (author decision). Known quirks: `breakpoint set -n _start` skips the first instruction and a breakpoint at the exact entry address is not hit; use `process launch --stop-at-entry`. |
| Windows | Chapter 20 | LLVM from the official release tarball plus Visual Studio's Windows SDK and C/C++ headers/runtime (needed for C anyway). |
| Ch. 16 | Save format | INI-style text, version 1: `format=1`, optional `current=N`, then one `[character]` section per character with 12 keys (name, class, level, xp, hp, hp_max, str, int, wis, dex, con, cha). Strict reader (unknown, repeated, or missing keys and out-of-range values are errors with a line number); the writer always emits one canonical order. The specification is the comment at the top of `ch16-persistence/persist.inc` and a table in the chapter. Text over binary: 518 bytes for the four starting characters against 208 binary, accepted for readability, portability, and good error messages. |
| Ch. 16 | Safe save and load | Save = write `path.tmp`, `fsync`, `close`, `rename` over `path` (the old file is never damaged by a failed save). The directory is **not** fsynced; the chapter says so. Load = read the whole file (max 1 MiB), parse into a second vec, replace the party only if the whole file is valid, and clear the undo stack. Errors go to standard error in the standalone programs; `errno_name` is a table of the common errors. |
