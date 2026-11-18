# Chapter 3 — Zig for Systems Programming

<!-- diagrams: 7 -->

Every program in this book is written in Zig **0.17.1**. This chapter teaches the parts of the language and the toolchain that
systems work leans on, and it is written the way the rest of the book is: every claim is a program you can run. It is not a
complete Zig tutorial. It covers what a systems programmer must be exact about: sizes and layout, who owns memory, how
failure is reported, what the compiler can do for you at compile time, how Zig meets C, and how one source file becomes
programs for several systems.

**Prerequisites.** [Chapter 1](../01-what-is-systems-programming/README.md) and [Chapter 2](../02-understanding-the-operating-system-interface/README.md)
of this book; basic programming experience. From Book 1: [data structures](../../../book_001/chapters/15-data-structures/README.md) and
[dynamic memory](../../../book_001/chapters/14-dynamic-memory/README.md), which build in assembly what this chapter gets from the standard library.

**By the end of this chapter you can** read and print the layout of a type; choose an allocator and say who frees what;
write functions whose errors are part of their type; use `comptime` for tables, generic types and layout checks; export a Zig
function to C and call C from Zig; build one program for several operating systems, architectures and C-library versions; set build
options; explain what a Debug build does that a release build does not; and write tests that catch leaks.

> **Version warning, and a habit.** Zig changes between releases, and most tutorials on the web were written for older ones.
> Everything here was compiled with `zig version` = `0.17.1`. When a listing in a tutorial does not compile, read the
> standard-library source of *your* version (`zig env` prints `lib_dir`; the std source is `lib/std`), and the language reference for your
> release (<https://ziglang.org/documentation/0.17.1/>; a copy ships as `doc/langref.html` next to the compiler). Section 3.12
> lists the differences that cost me time while writing this book.

<!-- run: zig version -->
```
0.17.1
```

## 3.1 Types are sizes

Systems code cares how big a thing is and where its fields sit, because files, packets and hardware registers have fixed
layouts. In Zig a size is an ordinary compile-time value: `@sizeOf(T)`, `@alignOf(T)`, `@offsetOf(T, "field")`.

<!-- listing: src/layout.zig:1-35 -->
```zig
// 3.1: types are sizes. @sizeOf, @alignOf and @offsetOf are ordinary compile-time values, so a layout is something you can print and assert.
const std = @import("std");
const pr = @import("pr.zig");

const Auto = struct { a: u8, b: u32, c: u8 }; // Zig may reorder the fields of an ordinary struct
const Extern = extern struct { a: u8, b: u32, c: u8 }; // C layout: fields in order, C padding rules
const Packed = packed struct { a: u3, b: u5, c: u8 }; // bits, no padding, backed by an integer
const Tag = enum(u8) { red, green, blue };
const Shape = union(enum) { circle: f32, rect: struct { w: f32, h: f32 }, none };

fn show(comptime T: type) void {
    pr.print("{s:<22} size {d:>2}  align {d}\n", .{ @typeName(T), @sizeOf(T), @alignOf(T) });
}

pub fn main() void {
    show(u8);
    show(u32);
    show(u64);
    show(usize);
    show(u128);
    show(bool);
    show(void);
    show(u3); // 3 bits of information, stored in a whole byte
    show([4]u16);
    show([]const u8); // a slice: pointer and length
    show(*u8);
    show(?*u8); // an optional pointer uses address 0 for null: no extra space
    show(?u32); // an optional integer needs a flag: twice the size
    show(anyerror!u32);
    show(Tag);
    show(Shape);
    pr.print("\nAuto   size {d}, offsets a={d} b={d} c={d}\n", .{ @sizeOf(Auto), @offsetOf(Auto, "a"), @offsetOf(Auto, "b"), @offsetOf(Auto, "c") });
    pr.print("Extern size {d}, offsets a={d} b={d} c={d}\n", .{ @sizeOf(Extern), @offsetOf(Extern, "a"), @offsetOf(Extern, "b"), @offsetOf(Extern, "c") });
    pr.print("Packed size {d} bytes, {d} bits\n", .{ @sizeOf(Packed), @bitSizeOf(Packed) });
}
```

<!-- run: ./zig-out/bin/layout -->
```
u8                     size  1  align 1
u32                    size  4  align 4
u64                    size  8  align 8
usize                  size  8  align 8
u128                   size 16  align 16
bool                   size  1  align 1
void                   size  0  align 1
u3                     size  1  align 1
[4]u16                 size  8  align 2
[]const u8             size 16  align 8
*u8                    size  8  align 8
?*u8                   size  8  align 8
?u32                   size  8  align 4
anyerror!u32           size  8  align 4
layout.Tag             size  1  align 1
layout.Shape           size 12  align 4

Auto   size 8, offsets a=4 b=0 c=5
Extern size 12, offsets a=0 b=4 c=8
Packed size 2 bytes, 16 bits
```

Read the table. A `u3` occupies a whole byte, because memory is addressed in bytes. A slice is 16 bytes: a pointer and a length. An
**optional pointer** `?*u8` is 8 bytes, the size of a pointer: the null pointer *is* the "none" value, so a nullable pointer
costs nothing. An optional integer `?u32` is 8 bytes, twice the size, because it needs a flag. A `u128` has 16-byte alignment.

The three kinds of `struct` are the part to remember:

```text
   struct { a: u8, b: u32, c: u8 }          the compiler may reorder fields:  size 8
   offset:  0    1    2    3    4    5    6    7
          +----+----+----+----+----+----+----+----+
          |  b (u32)          | a  | c  |  padding |        (this is Zig 0.17.1's choice on this machine)
          +----+----+----+----+----+----+----+----+

   extern struct { a: u8, b: u32, c: u8 }   C layout, fields in order:  size 12
          +----+-----------+-------------------+----+-----------+
          | a  | padding   | b (u32, offset 4) | c  | padding   |   offsets 0, 4, 8
          +----+-----------+-------------------+----+-----------+

   packed struct { a: u3, b: u5, c: u8 }    bits, no padding, backed by an integer:  16 bits
```

An ordinary `struct` has *no guaranteed layout*: Zig may reorder its fields to save space (it did, here: `b` is at offset 0 and `a`
at 4, so the whole thing is 8 bytes). Use an **`extern struct`** when the layout must match C, a file format or a device; use
a **`packed struct`** when you need individual bits (a hardware register, a flags byte). Never write a file header as a plain
`struct`.

> **Look it up.** The language reference, "struct", "extern struct" and "packed struct", states which guarantees each
> kind has; the System V x86-64 ABI ([cached](../../../reference/manuals/vendor/x86-64-psabi-1.0.pdf)) gives the C layout rules that `extern struct` follows.

## 3.2 Explicit memory: allocators

Zig has no hidden allocation. A function that needs memory takes a `std.mem.Allocator` as a parameter; the caller chooses where
the memory comes from and is responsible for freeing it. Four allocators cover most of this book:

```text
   page_allocator     asks the kernel (mmap) for every allocation, rounded to 4096 bytes: simple, slow, no bookkeeping
   ArenaAllocator     takes blocks from a parent, hands out pieces, frees EVERYTHING at once (deinit)
   FixedBufferAllocator   pieces of a buffer you provide (stack or static): no system call, error.OutOfMemory when full
   DebugAllocator     tracks every allocation; deinit() reports leaks; double frees and use-after-free are caught
```

`alloc.zig` uses each of them in a mode of its own. Here is the part that shows the cost: how many `mmap` system calls does each
allocator make? (The Debug runtime makes 9 `mmap` calls before `main`; Chapter 1 showed why. I count what each mode adds, using
Chapter 1's `trace.sh`.)

<!-- listing: src/alloc.zig:11-34 -->
```zig
    if (std.mem.eql(u8, mode, "none")) {
        pr.print("no allocation\n", .{});
    } else if (std.mem.eql(u8, mode, "pages")) {
        // the page allocator asks the kernel (mmap) for every allocation, rounded up to whole pages
        const a = std.heap.page_allocator;
        for (0..3) |_| {
            const p = try a.alloc(u8, 100);
            defer a.free(p);
            p[0] = 1;
        }
        pr.print("3 allocations of 100 bytes from the page allocator\n", .{});
    } else if (std.mem.eql(u8, mode, "arena")) {
        // an arena takes big blocks from its parent and hands out pieces; everything is released at once
        var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
        defer arena.deinit();
        const a = arena.allocator();
        for (0..100) |_| {
            const p = try a.alloc(u8, 100);
            p[0] = 1;
        }
        pr.print("100 allocations of 100 bytes from an arena\n", .{});
    } else if (std.mem.eql(u8, mode, "fixed")) {
        // a fixed buffer on the stack: no system call at all, and it says so when it is full
        var storage: [1024]u8 = undefined;
```

<!-- run: for m in none pages arena fixed list leak; do ./zig-out/bin/alloc $m 2>/dev/null; done -->
```
no allocation
3 allocations of 100 bytes from the page allocator
100 allocations of 100 bytes from an arena
fixed buffer of 1024 bytes: 600 ok, then 600 more: error.OutOfMemory
10 squares, sum 285, capacity grew to at least 10
DebugAllocator.deinit() says: leak
```

<!-- expect: ../01-what-is-systems-programming/trace.sh calls mmap zig-out/bin/alloc none | wc -l => 9 -->
<!-- expect: ../01-what-is-systems-programming/trace.sh calls mmap zig-out/bin/alloc fixed | wc -l => 9 -->
<!-- expect: ../01-what-is-systems-programming/trace.sh calls mmap zig-out/bin/alloc pages | wc -l => 12 -->

`none` and `fixed` make 9 `mmap` calls: the runtime's own. `fixed` made none of its own, because its memory is a buffer on the stack.
The page allocator makes 12: **one per allocation** (three allocations of 100 bytes) and each is a whole page:

<!-- run: ../01-what-is-systems-programming/trace.sh calls mmap zig-out/bin/alloc pages | sed 's/^mmap([^,]*, \([0-9]*\),.*/\1/' | tail -3 -->
```
4096
4096
4096
```

An arena over the page allocator is cheaper per allocation, but it did not do what I first assumed (one big block). For 100 allocations
of 100 bytes (10,000 bytes) it made three requests, growing each time:

<!-- run: ../01-what-is-systems-programming/trace.sh calls mmap zig-out/bin/alloc arena | sed 's/^mmap([^,]*, \([0-9]*\),.*/\1/' | tail -3 -->
```
4096
8192
12288
```

4096, then 8192, then 12288 bytes: 24,576 mapped for 10,000 used, because each block is a multiple of the page size and the
arena grows geometrically. The lesson is not "arenas are wasteful"; it is *measure rather than assume*, and use the arena
for the thing it is good at: **one owner, one lifetime, one free**.

```text
   arena lifetime                                            one-by-one lifetime
   alloc a --> alloc b --> alloc c --> ... --> arena.deinit()      alloc a, alloc b, free a, alloc c, free c, free b ...
   +---------------------------------------------------+           every pointer must be freed once, on every path
   | a | b | c |            free space                 |           (forget one: a leak; free twice: corruption)
   +---------------------------------------------------+
   no per-object free; no per-object leak
```

The last mode shows the debug allocator doing its job. The program allocates 64 bytes, never frees them, and asks the allocator
whether anything leaked: it says `leak`. (It also logs the allocation's stack trace to standard error, which this book does not pin,
because it contains addresses.) `std.testing.allocator`, used in every test of this book, is this allocator with the failure wired
to the test runner: a test that leaks fails (section 3.9).

Two more habits. **Pass the allocator, do not store a global one**, so the caller can swap in an arena, a fixed buffer or the
testing allocator. And **match every `alloc` with a `free` through `defer` or `errdefer`** at the point where you allocate; Chapter 1's `defer`
and section 3.3's `errdefer` exist for that. Chapter 7 builds allocators from scratch; here we only use them.

## 3.3 Errors are values

Failure is reported through the return type. `!T` (or `ErrorSet!T`) means "a `T` or an error"; an error set lists what can go wrong;
`try` returns the error to the caller; `catch` handles it; `errdefer` runs a cleanup only when the function is leaving with an error.

<!-- listing: src/errs.zig:8-26 -->
```zig
fn parse(s: []const u8) ParseError!u8 {
    if (s.len == 0) return error.Empty;
    var v: u32 = 0;
    for (s) |c| {
        if (c < '0' or c > '9') return error.BadDigit;
        v = v * 10 + (c - '0');
        if (v > 255) return error.TooBig;
    }
    return @intCast(v);
}

var cleanups: u32 = 0;

fn pair(a: []const u8, b: []const u8) ParseError!u16 {
    const x = try parse(a); // an error here returns before the errdefer below is registered
    errdefer cleanups += 1; // runs only if a LATER statement returns an error
    const y = try parse(b);
    return @as(u16, x) * 256 + y;
}
```

<!-- run: ./zig-out/bin/errs -->
```
parse("7") = 7
parse("") failed: Empty
parse("12a") failed: BadDigit
parse("300") failed: TooBig
switch on the error: 1
errdefer ran 1 time(s) in three calls
sizes: ParseError 2 byte(s), ParseError!u8 4 bytes
```

```text
   call              step 1             step 2 (the errdefer is registered between them)     result
   +-----------------+------------------+---------------------------------------------+---------------+
   | pair("1", "x")  | parse ok         | parse fails: the errdefer RUNS              | error.BadDigit|
   | pair("z", "2")  | parse FAILS      | never reached: nothing registered, nothing to undo | error.BadDigit|
   | pair("1", "2")  | parse ok         | parse ok: the errdefer is discarded         | 258           |
   +-----------------+------------------+---------------------------------------------+---------------+
```

`errdefer ran 1 time(s)`: of the three calls only the second returned an error *after* the `errdefer` statement. This is
the pattern for functions that allocate several things in order: each step registers the undo of the previous one.

The error set is small and the compiler checks the `switch` against it: add a member to `ParseError` and every `switch (e)` that does not handle it stops compiling. The
sizes show the cost of an error union: the set is 2 bytes (one of 65 535 possible errors across the whole program), and `ParseError!u8` is 4
bytes. An error that escapes `main` ends the program:

<!-- run: ./zig-out/bin/errs fail 2>&1 | grep '^error:' -->
```
error: Demo
```
<!-- run: sh -c './zig-out/bin/errs fail >/dev/null 2>&1; echo exit=$?' -->
```
exit=1
```

An error message and exit status 1. (In a Debug build Zig also prints the *error return trace*, the path the error took; it contains
addresses, so it is not pinned.) Compare Chapter 2, where `sys.zig` turned the kernel's `-errno` into exactly such an error set.

## 3.4 Compile-time programming

`comptime` runs ordinary Zig code while compiling. The program below computes a CRC-32 table with a loop, builds a generic stack with a
function that *returns a type*, checks a file-format layout, and reflects over a struct:

<!-- listing: src/comptime_demo.zig:6-47 -->
```zig
const crc_table = blk: {
    @setEvalBranchQuota(5000); // the compiler stops runaway compile-time loops at 1000 backward branches unless told otherwise
    var t: [256]u32 = undefined;
    for (0..256) |i| {
        var c: u32 = @intCast(i);
        for (0..8) |_| c = if (c & 1 != 0) 0xEDB88320 ^ (c >> 1) else c >> 1;
        t[i] = c;
    }
    break :blk t;
};

fn crc32(data: []const u8) u32 {
    var c: u32 = 0xFFFFFFFF;
    for (data) |b| c = crc_table[(c ^ b) & 0xFF] ^ (c >> 8);
    return ~c;
}

// A function that returns a TYPE: a generic fixed-capacity stack.
fn Stack(comptime T: type, comptime N: usize) type {
    return struct {
        items: [N]T = undefined,
        len: usize = 0,
        const Self = @This();
        fn push(self: *Self, v: T) error{Full}!void {
            if (self.len == N) return error.Full;
            self.items[self.len] = v;
            self.len += 1;
        }
        fn pop(self: *Self) ?T {
            if (self.len == 0) return null;
            self.len -= 1;
            return self.items[self.len];
        }
    };
}

// A layout that a file format depends on, checked at compile time: change a field and the build stops.
const Header = extern struct { magic: u32, version: u16, flags: u16, length: u64 };
comptime {
    std.debug.assert(@sizeOf(Header) == 16);
    std.debug.assert(@offsetOf(Header, "length") == 8);
}
```

<!-- run: ./zig-out/bin/comptime_demo -->
```
crc32("123456789") = 0xCBF43926, std.hash.Crc32 says 0xCBF43926
the table is 1024 bytes of read-only data
push on a full Stack(u8, 2): error.Full
pop: 2, then 1, then null
Stack(u8, 2) is 16 bytes, Stack(u64, 8) is 72 bytes
comptime_demo.Header:
  magic    u32  offset 0
  version  u16  offset 4
  flags    u16  offset 6
  length   u64  offset 8
```

The table is 1024 bytes of constant data in the executable: no loop runs at run time. `crc32("123456789")` is the standard check value
`0xCBF43926`, and it agrees with the library's `std.hash.Crc32`. `Stack(u8, 2)` and `Stack(u64, 8)` are two distinct types made by the
same function; that is how Zig does generics, with no separate template language.

```text
   source ---> compiler: runs comptime code (tables, types, @compileError) ---> executable: only RESULTS remain
                 +--> a @compileError or a failed assert stops the build here, with your message
```

The compiler also protects you from runaway compile-time loops. When I first wrote the CRC table it stopped with this message, and the
fix (`@setEvalBranchQuota`, used in `comptime_demo.zig`) is in the note it prints:

<!-- run: zig build-obj -fno-emit-bin src/quota.zig 2>&1 | head -1 -->
```
src/quota.zig:6:9: error: evaluation exceeded 1000 backwards branches
```

And a layout assertion turns a file-format mistake into a build error instead of a corrupted file:

<!-- run: zig build-obj -fno-emit-bin src/bad_layout.zig 2>&1 | head -1 -->
```
src/bad_layout.zig:6:32: error: Header must be 16 bytes: the file format says so
```

Reflection also changed in 0.17.1: `std.meta.fields` is now a compile error ("deprecated in favor of `@typeInfo`"), and `@typeInfo(T).@"struct"` carries parallel
arrays `field_names` and `field_types`, as `describe` shows. Use `comptime` for what is known when you compile, and ordinary code for what is
known only when you run: Chapter 24 returns to both when it builds a runtime.

## 3.5 Talking to C

Zig and C share one ABI, so each can call the other without glue. C appears in this book only where it has a real job: a C-only
library, the C ABI, a shim, or a comparison. Here it has the second job: to show the ABI from both sides.

**Zig exports, C calls.** `export` gives a function a C symbol; `callconv(.c)` gives it the platform's C calling convention:

<!-- listing: src/cabi.zig:1-12 -->
```zig
// 3.5: Zig can BE the C library. `export` gives a function a C symbol; `callconv(.c)` gives it the platform's C calling
// convention. A C program can then link this code without knowing it was written in Zig.
const std = @import("std");

export fn zig_add(a: c_int, b: c_int) callconv(.c) c_int {
    return a + b;
}

/// CRC-32 (the same polynomial as Chapter 3's comptime table), over a buffer the caller owns.
export fn zig_crc32(data: [*]const u8, len: usize) callconv(.c) u32 {
    return std.hash.Crc32.hash(data[0..len]);
}
```

`build.zig` makes it a static library, and Zig's bundled C compiler builds `c/user.c`, which calls it:

<!-- listing: c/user.c:1-13 -->
```c
/* A C program that uses the Zig library. This is a genuine use of C in this book: it shows the C ABI from the C side. */
#include <stdio.h>
#include <string.h>

int zig_add(int a, int b);
unsigned int zig_crc32(const unsigned char *data, unsigned long len);

int main(void) {
    const char *s = "123456789";
    printf("zig_add(2, 3) = %d\n", zig_add(2, 3));
    printf("zig_crc32(\"%s\") = 0x%X\n", s, zig_crc32((const unsigned char *)s, strlen(s)));
    return 0;
}
```

<!-- run: ./zig-out/bin/cuser -->
```
zig_add(2, 3) = 5
zig_crc32("123456789") = 0xCBF43926
```

<!-- expect: nm -g --defined-only zig-out/lib/libzigabi.a | grep zig_ => T zig_add -->

The archive's symbol table lists `zig_add` and `zig_crc32` as ordinary global text symbols (`T zig_add` in `nm`'s notation): nothing says "Zig". **C calls from Zig.** In Zig 0.17.1 a C header
is not imported with `@cImport` (the language reference no longer mentions it); the build system translates it into a Zig module
(`b.addTranslateC`), which `useheader.zig` imports as `c`. A C function that takes a callback, `qsort`, gets a Zig function with
the C calling convention:

<!-- listing: src/useheader.zig:1-23 -->
```zig
// 3.5: calling C from Zig. `zig translate-c` (through the build system) turns shim.h into a Zig module named `c`.
const std = @import("std");
const c = @import("c");
const pr = @import("pr.zig");

extern "c" fn qsort(base: *anyopaque, n: usize, size: usize, cmp: *const fn (*const anyopaque, *const anyopaque) callconv(.c) c_int) void;

// The comparison function must have the C calling convention: it is called by C code.
fn compareInts(a: *const anyopaque, b: *const anyopaque) callconv(.c) c_int {
    const x: *const c_int = @ptrCast(@alignCast(a));
    const y: *const c_int = @ptrCast(@alignCast(b));
    return if (x.* < y.*) -1 else if (x.* > y.*) 1 else 0;
}

pub fn main() void {
    const p: c.point = .{ .x = 1, .y = 2 };
    const q: c.point = .{ .x = 3, .y = 4 };
    pr.print("c.dot(p, q) = {d}\n", .{c.dot(p, q)});
    pr.print("c.strlen(\"systems\") = {d}\n", .{c.strlen("systems")});
    var v = [_]c_int{ 5, 3, 9, 1 };
    qsort(&v, v.len, @sizeOf(c_int), compareInts);
    pr.print("qsort with a Zig comparison function: {d} {d} {d} {d}\n", .{ v[0], v[1], v[2], v[3] });
}
```

<!-- run: ./zig-out/bin/useheader -->
```
c.dot(p, q) = 11
c.strlen("systems") = 7
qsort with a Zig comparison function: 1 3 5 9
```

```text
        Zig world                    C ABI                        C world
   +----------------+      callconv(.c), c_int, [*]u8      +------------------+
   | zig_add        | <----------------------------------- | user.c: main     |
   | compareInts    | -----------------------------------> | libc: qsort      |
   +----------------+   same registers, same stack rules   +------------------+
   extern struct, c_int, [*]T, ?*T  <--->  struct, int, T *, T * (nullable)
```

Use the C types (`c_int`, `c_uint`, `usize`), `extern struct` and `[*]T` pointers at the boundary, never Zig slices or plain structs: a Zig slice is
a pointer *and* a length, which C cannot see. Book 2, Chapter 16 reads the same boundary from the outside (symbols, relocations).

## 3.6 Cross-compilation and the target

A Zig compiler is also a cross-compiler: the target is a flag, and Zig carries what it needs (the libc headers and startup code of musl
and of many glibc versions) so nothing else is installed. A target is `arch-os-abi`, for example `aarch64-linux-musl`:

```text
     x86_64    -    linux    -    gnu.2.17
     +------+       +-----+       +------------------------------+
     | arch |       | os  |       | C library (and, for gnu, a version)   gnu = glibc, dynamic
     +------+       +-----+       +------------------------------+        musl = static libc
   instruction     system-call                                             none = no libc
   set             table              aarch64-linux-musl: ARM, a static libc
                                      x86_64-windows-gnu: a Windows PE file
```

One source, built five ways. `targets.sh` compiles `layout.zig` for each and asks `file` what it got:

<!-- run: ./targets.sh -->
```
x86_64-linux-musl    ELF 64-bit LSB executable, x86-64
x86_64-linux-gnu     ELF 64-bit LSB executable, x86-64
aarch64-linux-musl   ELF 64-bit LSB executable, ARM aarch64
riscv64-linux-musl   ELF 64-bit LSB executable, UCB RISC-V, RVC
x86_64-windows-gnu   PE32+ executable for MS Windows 6.00 (console), x86-64, 7 sections
```

Nothing but the first two was run (this computer cannot execute ARM, RISC-V or Windows files; the table proves the *format*, not the behaviour). For
Linux the C library is part of the target. `-target x86_64-linux-gnu.2.17` builds against glibc 2.17's interface so the program runs on
systems that old. Zig knows which functions glibc had then. `glibcver_new.zig` calls `getrandom`, which glibc added in 2.25:

<!-- run: zig build-exe src/glibcver_new.zig -target x86_64-linux-gnu.2.17 -lc -O ReleaseSmall -femit-bin=out/g/bad 2>&1 | head -1 -->
```
error: ld.lld: undefined symbol: getrandom
```

<!-- expect: objdump -T out/g/new | grep -c GLIBC_2.25 => 1 -->

For the default glibc it links, and the executable records a dependency on `GLIBC_2.25`; it will refuse to start on a system whose C
library is older. This is the answer to the classic "built on a new machine, won't run on the old one": choose the oldest glibc you
mean to support, and let the linker tell you when you use something newer. Inside the program the target is visible as the
constants of `@import("builtin")`:

<!-- run: ./zig-out/bin/target -->
```
cpu x86_64, os linux, abi gnu
mode debug, links libc: false, pointer size 8 bytes, endian little
build option greeting = "hello", verbose = false
```

## 3.7 Build configuration: `build.zig`

The build is a Zig program too. `build.zig` declares modules, executables, libraries, tests and *steps*, and the build system runs
them in dependency order with caching. The one in this directory builds nine programs, a library, a C program and a translated header; the part
that matters is small:

```text
   build.zig  --runs-->  a graph of steps:   translate-c(shim.h) ---+
                                              compile cabi.zig -> libzigabi.a --+--> link cuser (+ user.c)
                                              compile target.zig + options -----> exe target ---> `run` step
   zig build [step] [-Dname=value] [-Dtarget=..] [-Doptimize=..]     results in zig-out/, cache in .zig-cache/
```

<!-- run: zig build -l -->
```
  install (default)            Copy build artifacts to prefix path
  uninstall                    Remove build artifacts from prefix path
  test                         Run the unit tests of every program
  run                          Run target (pass arguments after --)
```

Options are typed command-line flags: `b.option(bool, "verbose", ...)` becomes `-Dverbose`. `b.addOptions()` turns the values into a
module the program imports as `config`, so a build setting becomes a compile-time constant:

<!-- run: zig build -Dgreeting=hi -Dverbose run -->
```
cpu x86_64, os linux, abi gnu
mode debug, links libc: false, pointer size 8 bytes, endian little
build option greeting = "hi", verbose = true
```

Arguments after `--` reach a `run` step through `run.addPassthruArgs()`. (In Zig 0.17.1 `b.args`, which older tutorials use, no longer exists.)
The standard flags are worth knowing: `-Dtarget=...` and `-Doptimize=Debug|ReleaseSafe|ReleaseFast|ReleaseSmall`.

## 3.8 Debug and release builds

The four optimization modes differ in what the compiler *keeps*:

| Mode | Safety checks | Optimization | Use it for |
|---|---|---|---|
| `Debug` | on | none; debug info; fastest to compile | development and tests |
| `ReleaseSafe` | on | speed | shipping, when a crash is better than silent damage |
| `ReleaseFast` | off | speed | maximum speed; a violated rule is undefined behaviour |
| `ReleaseSmall` | off | size | small executables; same warning |

A "safety check" is a test the compiler inserts: integer overflow, out-of-bounds index, unreachable code, a null where a value
was promised. `overflow.zig` adds 1 to a `u8` it reads at run time (so the compiler cannot decide at compile time):

<!-- run: ./zig-out/bin/overflow wrap 255 -->
```
255 +% 1 = 0   (wrapping add: defined in every mode)
```
<!-- run: ./modes.sh -->
```
Debug: exit status 134
ReleaseSafe: exit status 134
ReleaseFast: built (the check is gone; the result of 255 + 1 is not defined, so it is not shown)
ReleaseSmall: built (the check is gone; the result of 255 + 1 is not defined, so it is not shown)
```

`+%` is the *wrapping* add: defined in every mode. The plain `+` is checked in Debug and ReleaseSafe: it panics, and the process
dies with status 134 (128 plus signal 6, `SIGABRT`). In ReleaseFast and ReleaseSmall the check is gone and an overflow is
undefined behaviour, which is why `modes.sh` does not print their result: whatever it printed would be an accident.

<!-- run: ./zig-out/bin/overflow trap 255 2>&1 | grep -o 'integer overflow' -->
```
integer overflow
Aborted (core dumped)
```

Two practical facts from this machine: a Debug executable is large (the Debug `hello` of Chapter 1 was 10 MB against 5 KB in
ReleaseSmall, from one run) because it carries debug information and the runtime's checks; and the Debug runtime does startup work
(Chapter 1's 12 system calls against 6). Test in Debug *and* ReleaseSafe; ship the mode whose failure behaviour you have decided on.

## 3.9 Testing

A `test "name" { ... }` block is part of the file it tests. `zig test FILE` builds and runs them; `zig build test` runs every test
that `build.zig` registers. `std.testing` has `expect`, `expectEqual`, `expectError`, `expectEqualStrings`, and an allocator that fails the test when memory
leaks. `leaky_test.zig` has one test that leaks and one that does not:

<!-- listing: src/leaky_test.zig:1-13 -->
```zig
// 3.9: std.testing.allocator is a leak detector. This test is WRONG on purpose: it never frees. `zig test` reports it as a failure.
const std = @import("std");

test "forgets to free" {
    const p = try std.testing.allocator.alloc(u8, 16);
    p[0] = 1;
}

test "frees what it allocates" {
    const p = try std.testing.allocator.alloc(u8, 16);
    defer std.testing.allocator.free(p);
    p[0] = 1;
}
```

<!-- run: zig test src/leaky_test.zig 2>&1 | grep 'leaked memory' -->
```
1 tests leaked memory.
```
<!-- run: zig test src/leaky_test.zig --test-filter 'frees what' 2>&1 | tail -1 -->
```
All 1 tests passed.
```

`--test-filter` runs only the tests whose name contains the text. Every later chapter ends `make test` with `zig build test`, so
a leak anywhere is a failure. `sys.zig` of Chapter 2 is tested this way.

## 3.10 The standard library at a glance

The standard library is organised by *what you hand it*: `std.mem` (slices and bytes), `std.fmt` (formatting and parsing), `std.hash_map`
and `std.ArrayList` (containers: in 0.17.1 they are *unmanaged*, so you pass the allocator to each call that may allocate), `std.sort`, `std.fs`
and `std.Io` (files and streams), `std.os.linux` and `std.posix` (the system), `std.heap`, `std.testing`, `std.debug`. `stdtour.zig` counts words
with a hash map and prints them sorted:

<!-- listing: src/stdtour.zig:4-27 -->
```zig

pub fn main(init: std.process.Init) !void {
    const gpa = init.gpa;
    const text = "the quick brown fox jumps over the lazy dog the end";
    var counts: std.StringHashMap(u32) = .init(gpa);
    defer counts.deinit();
    var words = std.mem.tokenizeScalar(u8, text, ' ');
    while (words.next()) |w| {
        const e = try counts.getOrPut(w);
        if (!e.found_existing) e.value_ptr.* = 0;
        e.value_ptr.* += 1;
    }
    var keys: std.ArrayList([]const u8) = .empty;
    defer keys.deinit(gpa);
    var kit = counts.keyIterator();
    while (kit.next()) |k| try keys.append(gpa, k.*);
    std.mem.sort([]const u8, keys.items, {}, struct {
        fn less(_: void, a: []const u8, b: []const u8) bool {
            return std.mem.lessThan(u8, a, b);
        }
    }.less);
    for (keys.items) |k| pr.print("{s:<6} {d}\n", .{ k, counts.get(k).? });
    pr.print("{d} distinct words\n", .{counts.count()});
}
```

<!-- run: ./zig-out/bin/stdtour -->
```
brown  1
dog    1
end    1
fox    1
jumps  1
lazy   1
over   1
quick  1
the    3
9 distinct words
```

(Hash-map iteration order is unspecified, so the program sorts the keys before printing; without that, the output could change
between versions or runs.) Prefer `std.os.linux` and `sys.zig`-style wrappers when you need the exact system call, `std.posix`
when you want portability across Unix-like systems, and `std.Io` when you want the library to decide.

## 3.11 How Zig meets the target system

Three levels sit under a Zig program, and you choose among them with build options, not with source changes:

```text
   no libc (this book's default)    Zig's start code (std/start.zig) -> main -> raw system calls
   libc linked (-lc, link_libc)     the C library's start code and loader -> main; libc services available
   freestanding (os = freestanding) no OS at all: you provide _start (Part IV of this book)
```

You can see the difference in the executables. The program that links libc (`useheader`) names its libraries and the loader; the one that does not
(`target`) needs none:

<!-- run: readelf -d zig-out/bin/useheader | grep NEEDED | sed 's/.*Shared library: //' -->
```
[libm.so.6]
[libc.so.6]
[ld-linux-x86-64.so.2]
```
<!-- expect: readelf -d zig-out/bin/target | grep -c NEEDED => 0 -->

`std.os.linux` is "the Linux system calls" (Chapter 2) and compiles only where it means something; `std.posix` is the portable layer built on it;
`std.Io` is the layer that decides for you. `link_libc` also changes which of them a call goes through. A systems programmer states the choice in `build.zig` and keeps it.

## 3.12 What changed in Zig 0.17.1 (the traps)

These were verified against 0.17.1 while writing this chapter; older tutorials will show the left-hand column.

| Older code | In 0.17.1 |
|---|---|
| `pub fn main() !void` then `std.io.getStdOut()` | `pub fn main(init: std.process.Init) !void`; `std.Io.File.stdout().writer(init.io, &buf)` then `w.interface.print(...)` and `flush()` |
| `std.ArrayList(T).init(allocator)` | `var list: std.ArrayList(T) = .empty;` and the allocator is an argument: `list.append(gpa, x)`, `list.deinit(gpa)` |
| `std.meta.fields(T)` | compile error; use `@typeInfo(T).@"struct"` and its `field_names` / `field_types` |
| `@cImport({ @cInclude(...) })` | the build system's `b.addTranslateC(...)`, imported as a module |
| `b.args` in `build.zig` | `run.addPassthruArgs()` |
| `callconv(.C)` | `callconv(.c)` |
| `std.hash.Crc32.hash(bytes)` | unchanged; `std.heap.DebugAllocator` is the leak-checking allocator |

## Guided exercises

Solutions: [`exercises/solutions/ch03/`](../../exercises/solutions/ch03/), checked by `check_ch03.py`.

1. **Predict the layout.** For `struct { a: u16, b: u8, c: u32, d: u8 }` write the size and, for the `extern` version, the offsets and the
   `packed` version's size in bytes before you print them.
2. **One arena, one free.** Build 1000 strings (`std.fmt.allocPrint`) in an arena sitting on a `DebugAllocator`; free them with one call
   and show that nothing leaked.
3. **Errors that clean up.** Write `parseHex` with its own error set (`Empty`, `BadDigit`, `TooLong`), and `parseAll` which allocates a result
   buffer and uses `errdefer` to free it on a bad word. Tests (with `std.testing.allocator`) must pass.
4. **Build-time work.** Produce a table of squares at compile time, and a generic `Matrix(T, R, C)` with `transpose`, with a compile-time check of its size.
5. **Export to C.** Write `zig_max` in Zig, build it with `zig build-obj`, link it with a C program using `gcc`.
6. **Old systems.** Show that a program calling `getrandom` links against the default glibc but not against `x86_64-linux-gnu.2.17`, and say which symbol version the first records.

## Independent challenge

Write `Ring(T, N)`, a fixed-capacity ring buffer as a generic type: `init`, `push` (error `Full` when full), `pop` (returns `?T`, oldest first), `len`,
`isFull`. It must wrap around correctly after thousands of operations and cost no allocation. The checker's tests (`challenge_ring_tests.zig`)
use exactly that API; write your own tests first. Book 1, Chapter 15's `ring` queue is the same structure in assembly.

## Documentation exercise

Find the file `lib/std/heap/PageAllocator.zig` under `zig env`'s `lib_dir`. Which system call does the page allocator use on Linux? Then
verify with a program that allocates 100 bytes and with `trace.sh`: what length does the kernel receive?

## Summary

- Sizes and layouts are compile-time values: plain `struct` is unordered, `extern struct` is C's layout, `packed struct` is bits.
- Memory has an owner and an allocator that the caller chooses: arena for one lifetime, fixed buffer for no system call, debug allocator for leaks.
- Failure is a value in the return type; `try`, `catch`, `errdefer`; an error escaping `main` is exit status 1.
- `comptime` computes tables, builds types and checks layouts before the program exists; a failed check stops the build.
- Zig and C share an ABI: `export` and `callconv(.c)` one way, translate-c the other.
- The target is a flag, including the C-library version; the build is a program; Debug checks and release does not.

## What to carry forward

You now have the language and the build tools. Chapter 4 sets up the workshop: the debugger, QEMU, inspecting executables, and a project layout for reusable
components such as `sys.zig`. From Chapter 5 on, each chapter builds a working component and tests it with `zig build test`.
