# Appendix N — Cross-Compilation Reference

Building a program for a machine other than the one you are sitting at: how Zig names targets, what changes between them, and how to check what you built when you cannot run it. Official sources: the Zig language reference and `zig targets` for the installed release (0.17.1), `zig build -h` for a project's own options, the Linux and C library manuals for each target. Everything below was built by `make test` on one x86-64 Linux machine; the programs are **inspected, not run**: this machine has no `qemu-aarch64`, `qemu-riscv64` or other user-mode emulator and no foreign hardware, and the Windows image is not run either. Chapters that *do* run foreign code do it under system emulation: [Chapter 20](../chapters/20-embedded-systems/README.md) (RISC-V under `qemu-system-riscv64`, AVR under `simavr`; Cortex-M3 and riscv32 built only), [Chapter 17](../chapters/17-building-a-bootloader/README.md) (x86 freestanding). The workshop chapter that introduces target options is [Chapter 4](../chapters/04-building-the-development-workshop/README.md); the language side is [Appendix B](B-zig-systems-programming-reference.md); C and ABI differences are [Appendix G](G-c-abi-and-interoperability-reference.md).

<!-- diagrams: 1 -->

## N.1 A target is four things

```text
  +----------+-----------+---------------------+------------------------------------------+
  | cpu arch |    OS     |  C library / ABI    | optional: CPU model and feature set      |
  +----------+-----------+---------------------+------------------------------------------+
  | x86_64   | linux     | musl (or gnu)       | -mcpu=..., .cpu_features_sub = ...       |
  | aarch64  | linux     | musl                |                                          |
  | x86_64   | windows   | gnu or msvc         |                                          |
  | wasm32   | wasi      |                     |                                          |
  | x86_64   | uefi      | msvc                |                                          |
  | x86      | freestanding (no OS) | none     | .os_tag = .freestanding, .abi = .none    |
  +----------+-----------+---------------------+------------------------------------------+
  command line : zig build-exe src.zig -target aarch64-linux-musl -O ReleaseSmall
  build.zig    : b.standardTargetOptions(.{})  then  zig build -Dtarget=aarch64-linux-musl
                 b.resolveTargetQuery(.{ .cpu_arch = .x86, .os_tag = .freestanding, ... })
```

Linking statically against **musl** (`-linux-musl`) needs no cross sysroot, which is why a single `zig build-exe` produces a runnable-elsewhere binary; `-linux-gnu` needs glibc of the target and Zig supplies the headers and stubs (the first build of a glibc target can take minutes: the chapters notice this).

## N.2 One source, six targets (built, inspected)

`samples/hello_cross.zig` is a 7-line program; each line below is `file`'s description of the result of `zig build-exe -target T -O ReleaseSmall`:

<!-- run: samples/crossinfo.sh -->
```text
x86_64-linux-musl      ELF 64-bit LSB executable, x86-64
aarch64-linux-musl     ELF 64-bit LSB executable, ARM aarch64
riscv64-linux-musl     ELF 64-bit LSB executable, UCB RISC-V
arm-linux-musleabihf   ELF 32-bit LSB executable, ARM
x86_64-windows         PE32+ executable for MS Windows 6.00 (console), x86-64
wasm32-wasi            WebAssembly (wasm) binary module version 0x1 (MVP)
```

Zig can also drive C: `zig cc` is a C compiler for the same targets. The `layout.c` program of [Appendix G](G-c-abi-and-interoperability-reference.md) built for aarch64 and for Windows:

<!-- run: sh -c 'file -b samples/out/layout-a64 | cut -d, -f1-2; file -b samples/out/layout-win.exe | cut -d, -f1-2' -->
```text
ELF 64-bit LSB executable, ARM aarch64
PE32+ executable for MS Windows 6.00 (console), x86-64
```

## N.3 What changes between targets

| Thing | Differs how | Where it bites |
|---|---|---|
| system call numbers and calling convention | per architecture and per OS | raw `std.os.linux` code is per-arch: guard with `builtin.cpu.arch` ([Appendix C](C-linux-system-call-reference.md)) |
| `long`, pointer size, `char` signedness | per ABI | `extern struct` layouts: use fixed-width types |
| endianness | big-endian targets exist | network and file formats: always read with explicit `.little`/`.big` (`std.mem.readInt`) |
| page size, alignment | 4 KiB / 16 KiB / 64 KiB | never hard-code; `std.heap.pageSize()` |
| executable format | ELF, PE/COFF, Mach-O, wasm | the file's header says which ([Appendix F](F-elf-reference.md); PE in Book 2's [Appendix G](../../book_002/appendices/G-pe-coff-reference.md)) |
| available hardware instructions | CPU features | `-mcpu`, `.cpu_features_add/sub`: freestanding x86 code removes SSE ([Appendix H](H-x86-64-architecture-reference.md)); RISC-V removes `f`/`d` |

## N.4 Checking what you cannot run

1. `file BINARY` and `readelf -h` / `llvm-readobj --file-headers`: architecture, class, endianness, entry.
2. `readelf -d`: `NEEDED` libraries (a static musl program has none), interpreter path.
3. `llvm-objdump -d` (it disassembles every architecture Zig and LLVM target; GNU `objdump` only the host's unless a cross build exists).
4. Run under **system emulation** when a board model exists (`qemu-system-riscv64 -machine virt`, Appendix K), or under `simavr` for AVR, and say in the text what was not run. A cross-built binary that was never executed has been shown to *link*, not to *work*.

## N.5 Known limits met while writing this book

The AVR target's bundled compiler runtime failed to build with Zig 0.17.1 (`exe.bundle_compiler_rt = false` is the workaround), and an `addrspace(.flash)` constant did not turn into `lpm` there; `zig objcopy --strip-debug` on an ELF was "unimplemented"; Debug builds of freestanding x86 code want SSE (use ReleaseSafe or higher). These are facts about this release, recorded in `book_003/notes/zig-0.17.1-facts.md`; re-test them before relying on them in another.
