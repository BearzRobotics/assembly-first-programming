# Exercise 6: one source, several machines

`zig cc -target riscv64-linux-musl h.c` gives an ELF whose header says `Machine: RISC-V`; `-target aarch64-linux-musl` gives `AArch64`; `-target x86_64-windows-gnu` gives a PE file (`file`: `PE32+ executable ... x86-64`, and `llvm-readobj --file-headers` says `Machine: IMAGE_FILE_MACHINE_AMD64`). None of the three runs on this machine; only the `x86_64-linux-musl` result was run. The checker reads the headers with `readelf -h` and `llvm-readobj`.
