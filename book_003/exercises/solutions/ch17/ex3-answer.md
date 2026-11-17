# Exercise 3 — a `verbose` flag

`ex3_kernel.zig` asks `cmdline.get(info.commandLine(), "verbose") != null` and prints each `MemEntry` only then.
Build and run (from the chapter directory):

```
zig build -Dkernel=../../exercises/solutions/ch17/ex3_kernel.zig --prefix out/ex3
python3 mkdisk.py out/ex3.img out/stage1.bin out/entry.bin zig-out/bin/loader.bin out/ex3/bin/kernel.disk x
python3 -I qemu_boot.py out/ex3.img --cmdline verbose     # seven table lines, then "(verbose=true)"
python3 -I qemu_boot.py out/ex3.img --cmdline quiet       # one line: "7 entries, 65023 KiB usable (verbose=false)"
```

`-Dkernel` replaces only the kernel source; the loader is the same binary, so only the second `zig build` step recompiles.
`check_ch17.py` builds it and checks both outputs.
