# Exercise 3 — what happens to `threadlocal` without a runtime?

```console
$ gdb -batch -ex run -ex 'x/i $pc' -ex 'p/x $fs_base' zig-out/bin/rt_tls_off
Program received signal SIGSEGV, Segmentation fault.
=> 0x...:	mov    ...,DWORD PTR fs:0xfffffffffffffff0      (an access relative to the thread pointer)
$1 = 0x0
```

The failing instruction addresses memory through the `%fs` segment: on x86-64 Linux the thread-local variables of the main executable live at *negative* offsets from the thread pointer, the base of the FS segment (`fs_base`). The kernel starts a process with `fs_base = 0`, so `fs:-16` is the address `0xfffffffffffffff0` and the access faults (the shell reports it as status 139 = 128 + 11, SIGSEGV).

`rt_tls`, the same program with `rt.exportStart`'s `tls = true`, calls `std.os.linux.tls.initStatic(phdrs)` before `main`: it reads the `PT_TLS` program header (found through the auxiliary vector's `AT_PHDR`), builds the block (a copy of the initial data, the thread control block that holds the thread pointer, and Zig's own bookkeeping) in a static buffer and sets `fs_base` with `arch_prctl(ARCH_SET_FS, ...)`. At exit `fs_base` is non-zero (the checker confirms it).

Note the variable in `rt_tls.zig` is declared `align(16)`. Without that, Zig 0.17.1's `initStatic` computed the thread-control-block offset from the `PT_TLS` alignment (4 for a `u32`), put an 8-byte-aligned structure at offset 4, and the safe build stopped with `runtime panic: incorrect alignment` inside `prepareArea`; ordinary Zig programs do not hit this because their other thread-local variables (in the standard library) are bigger and more strictly aligned. Found by running it under gdb with a breakpoint on the panic handler.
