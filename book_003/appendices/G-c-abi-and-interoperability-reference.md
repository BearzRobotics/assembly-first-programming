# Appendix G — C ABI and Interoperability Reference

How Zig, C and assembly meet: the System V AMD64 calling convention in one page, the layout rules `extern struct` follows, what a C-only library needs from the build, and what is different on other targets. Official sources: the *System V ABI, AMD64 supplement* ([x86-64-psabi-1.0.pdf](../../reference/manuals/vendor/x86-64-psabi-1.0.pdf), chapter 3), the Arm *Procedure Call Standard* ([aapcs64.rst](../../reference/manuals/arm/aapcs64.rst)), the RISC-V calling convention ([riscv-cc.adoc](../../reference/manuals/riscv/riscv-cc.adoc)), the Microsoft x64 convention ([x64-calling-convention.md](../../reference/manuals/microsoft/x64-calling-convention.md)), and the Zig language reference (`callconv`, `extern`, `export`). Book 1's [Chapter 9](../../book_001/chapters/09-functions/README.md) and [Chapter 25](../../book_001/chapters/25-c-ffi/README.md) teach the assembly side; the Zig side is [Chapter 3](../chapters/03-zig-for-systems-programming/README.md), and a library with an ABI of its own is built in [Chapter 9](../chapters/09-dynamic-linking-and-runtime/README.md) and Project 6.

<!-- diagrams: 1 -->

## G.1 System V AMD64 in one page

```text
 +------------------------+---------------------------------------------------------------+
 | integer/pointer args   | rdi  rsi  rdx  rcx  r8  r9 ; then the stack (8-byte slots)    |
 | float/double args      | xmm0 .. xmm7 ; for varargs al = number of vector registers    |
 | result                 | rax (rdx:rax for 128 bits), xmm0 (xmm1:xmm0)                  |
 | callee-saved           | rbx  rbp  r12  r13  r14  r15  (and rsp)                       |
 | caller-saved           | all the others: rax rcx rdx rsi rdi r8-r11, every xmm         |
 | stack at the call      | rsp is a multiple of 16 before `call` pushes the return addr  |
 | red zone               | 128 bytes below rsp for leaf code; kernels: -mno-red-zone     |
 +------------------------+---------------------------------------------------------------+
```

Structs up to 16 bytes travel in registers by class (INTEGER or SSE per eightbyte); larger ones are copied to the stack or returned through a hidden pointer. These rules are *from the ABI document*; the call below is the check that Zig's `callconv(.c)` and gcc agree on the registers for a real call.

## G.2 Zig calls C, C calls Zig (tested)

<!-- listing: samples/cabi_lib.zig -->
```zig
// A Zig function exported with the C calling convention, called from C (cabi_main.c).
export fn zig_add(a: i32, b: i32) callconv(.c) i32 {
    return a + b;
}
export fn zig_sum(p: [*]const u32, n: usize) callconv(.c) u64 {
    var s: u64 = 0;
    for (p[0..n]) |x| s += x;
    return s;
}
```

<!-- listing: samples/cabi_main.c -->
```c
#include <stdio.h>
#include <stdint.h>
#include <stddef.h>
int zig_add(int, int);
uint64_t zig_sum(const uint32_t *, size_t);
int main(void) {
    uint32_t v[4] = {1, 2, 3, 4000000000u};
    printf("zig_add(2, 3) = %d\nzig_sum = %llu\n", zig_add(2, 3), (unsigned long long)zig_sum(v, 4));
    return 0;
}
```

<!-- run: samples/out/cabi -->
```text
zig_add(2, 3) = 5
zig_sum = 4000000006
```

`export` makes a symbol visible to the linker; `callconv(.c)` selects the C convention (lower case in 0.17.1). A Zig function without it uses Zig's own convention, which is free to change (a slice, for example, travels in two registers). The object file exports exactly the two names:

<!-- run: nm samples/out/cabi_lib.o | awk '$2 == "T" {print $3}' -->
```text
zig_add
zig_sum
```

Mixing in one command (`zig build-exe x.c y.zig -lc`) failed on this release with a thread-local-storage assertion; build the Zig file as an object with `zig build-obj` and link with `gcc`, or use `addTranslateC` and `addCSourceFile` in `build.zig` ([Appendix B](B-zig-systems-programming-reference.md)).

## G.3 `extern struct` is C's layout

The same record declared in C and in Zig; size, alignment and every offset agree:

<!-- run: sh -c 'samples/out/layout-c; samples/out/layout-zig' -->
```text
C   sizeof=24 align=8 tag=0 len=4 flags=8 id=16
Zig sizeof=24 align=8 tag=0 len=4 flags=8 id=16
```

The padding after `tag` (3 bytes), after `flags` (6 bytes) and the 8-byte alignment of the whole struct are what the ABI says for `uint8_t, uint32_t, uint16_t, uint64_t`. A plain Zig `struct` has *no* such guarantee. Use `extern struct` for anything that crosses a language, process or file boundary, and `packed struct` when you need bit positions (not byte positions) to be exact.

## G.4 Rules of the road

| Topic | Rule |
|---|---|
| ownership | say who frees: the side that allocated, through the same allocator; never `free` a Zig allocation from C |
| errors | C reports by return value and `errno`; export `Error!T` as an `int` code plus out-parameters |
| strings | `[*:0]const u8` for C strings; length-prefixed slices (`ptr`, `len`) for everything else |
| callbacks | `*const fn (...) callconv(.c) void` plus a `void *` user-data pointer |
| unwinding | a Zig error or panic must not cross a C frame |
| `long` | 64 bits on Linux x86-64, 32 bits on 64-bit Windows: use fixed-width types in an ABI (the difference is demonstrated in Book 2, [Chapter 22](../../book_002/chapters/22-comparing-linux-and-windows-builds/README.md)) |
| other targets | register sets differ ([aapcs64.rst](../../reference/manuals/arm/aapcs64.rst), [riscv-cc.adoc](../../reference/manuals/riscv/riscv-cc.adoc)); `extern struct` follows the *target's* C rules |
