# Appendix B — Zig Systems Programming Reference (Zig 0.17.1)

A compact reference to the parts of Zig 0.17.1 this book uses. Official sources, in this order: the language reference and standard-library documentation of the same release, the standard-library source (`~/.zvm/0.17.1/lib/std`), and the compiler. Nothing here is copied from memory: the code is in `samples/zigref/` and runs under `zig build test`; every statement of the form "X no longer exists" is a compile attempt made by `samples/zigprobe.sh` and re-run by `make test`. The chapter that teaches the language is [Chapter 3](../chapters/03-zig-for-systems-programming/README.md); the workshop (`zig fmt`, `zig init`, cross-compiling) is [Chapter 4](../chapters/04-building-the-development-workshop/README.md). Version drift is the main danger: when a listing fails to compile, read the standard-library source of the release you have before blaming the book.

<!-- diagrams: 1 -->

## B.1 Where things live

```text
 your code ──▶ std.mem  std.fmt  std.ArrayList  std.heap  std.testing  std.Thread  std.atomic
      │                                                         (portable, allocator-aware)
      ├──────▶ std.Io      files, directories, streams, clocks: every call takes an `Io` value (init.io)
      ├──────▶ std.posix   a thin, portable POSIX layer (no fork / execve / wait / pipe in 0.17.1)
      └──────▶ std.os.linux   raw system calls: results are `usize`, a failure is a -errno in disguise
                              (`linux.errno(rc)` turns it into an `E`); `linux.syscallN(.name, ...)`
```

## B.2 Program entry and output

| Need | 0.17.1 spelling |
|---|---|
| entry point | `pub fn main(init: std.process.Init) !void` |
| I/O handle, allocators | `init.io`, `init.gpa`, `init.arena` |
| arguments | `var it = init.minimal.args.iterate(); _ = it.next();` (or `init.minimal.args.toSlice(arena)`) |
| environment | `init.environ_map.get("NAME")`; raw block for `execve`: `init.minimal.environ.block.slice` |
| buffered stdout | `var w = std.Io.File.stdout().writer(io, &buf); try w.interface.print(...); try w.interface.flush();` |
| no runtime at all | `pub export fn _start() callconv(.naked) noreturn` with `-Dtarget` `.abi = .none` (Chapters [8](../chapters/08-executable-loading/README.md), [17](../chapters/17-building-a-bootloader/README.md)) |

## B.3 The language in one file

The file below is compiled and its six tests run by `make test`: a tagged union, errors as values, `extern`/`packed` layouts with their sizes, `comptime`, allocators and a sentinel slice.

<!-- listing: samples/zigref/src/refs.zig -->
```zig
const std = @import("std");

// B.2: a tagged union and a switch over it
const Shape = union(enum) {
    circle: f64,
    rect: struct { w: f64, h: f64 },

    fn area(s: Shape) f64 {
        return switch (s) {
            .circle => |r| 3.0 * r * r,
            .rect => |r| r.w * r.h,
        };
    }
};

// B.3: errors are values
const ParseError = error{ Empty, NotANumber };

fn parse(s: []const u8) ParseError!u32 {
    if (s.len == 0) return error.Empty;
    return std.fmt.parseInt(u32, s, 10) catch error.NotANumber;
}

// B.4: layouts
const Plain = struct { a: u8, b: u32, c: u8 };
const Ext = extern struct { a: u8, b: u32, c: u8 };
const Flags = packed struct(u8) { read: bool, write: bool, exec: bool, _pad: u5 = 0 };

// B.5: comptime
fn fib(comptime n: u32) u32 {
    return if (n < 2) n else fib(n - 1) + fib(n - 2);
}

test "tagged union" {
    try std.testing.expectEqual(@as(f64, 12.0), (Shape{ .rect = .{ .w = 3, .h = 4 } }).area());
}

test "errors" {
    try std.testing.expectEqual(@as(u32, 42), try parse("42"));
    try std.testing.expectError(error.Empty, parse(""));
    try std.testing.expectError(error.NotANumber, parse("4x"));
}

test "layouts" {
    try std.testing.expectEqual(@as(usize, 8), @sizeOf(Plain));
    try std.testing.expectEqual(@as(usize, 12), @sizeOf(Ext));
    try std.testing.expectEqual(@as(usize, 4), @offsetOf(Ext, "b"));
    try std.testing.expectEqual(@as(usize, 1), @sizeOf(Flags));
    try std.testing.expectEqual(@as(u8, 0b101), @as(u8, @bitCast(Flags{ .read = true, .write = false, .exec = true })));
}

test "comptime" {
    const f10 = comptime fib(10);
    try std.testing.expectEqual(@as(u32, 55), f10);
}

test "allocators" {
    var gpa: std.heap.DebugAllocator(.{}) = .init;
    defer std.testing.expect(gpa.deinit() == .ok) catch @panic("leak");
    var list: std.ArrayList(u32) = .empty;
    defer list.deinit(gpa.allocator());
    try list.append(gpa.allocator(), 7);
    try std.testing.expectEqual(@as(usize, 1), list.items.len);

    var buf: [64]u8 = undefined;
    var fba: std.heap.FixedBufferAllocator = .init(&buf);
    _ = try fba.allocator().alloc(u8, 64);
    try std.testing.expectError(error.OutOfMemory, fba.allocator().alloc(u8, 1));
}

test "slices and sentinels" {
    const s: [:0]const u8 = "hi";
    try std.testing.expectEqual(@as(usize, 2), s.len);
    try std.testing.expectEqual(@as(u8, 0), s[s.len]);
}
```

<!-- run: zig test samples/zigref/src/refs.zig 2>&1 | tail -1 -->
```text
All 6 tests passed.
```

## B.4 Things that were removed or renamed (compile attempts)

Old tutorials still show the left column. Each row is one `samples/zigprobe.sh` run on the installed compiler.

<!-- run: sh -c './samples/zigprobe.sh array-repeat "var a = [_]u8{0} ** 4; _ = &a;"; ./samples/zigprobe.sh bufPrintZ "var b: [8]u8 = undefined; _ = std.fmt.bufPrintZ(&b, \"x\", .{}) catch {};"; ./samples/zigprobe.sh meta-fields "_ = std.meta.fields(struct { a: u8 });"; ./samples/zigprobe.sh at-cImport "_ = @cImport({});"; ./samples/zigprobe.sh at-fence "@fence(.seq_cst);"; ./samples/zigprobe.sh posix-fork "_ = std.posix.fork() catch {};"; ./samples/zigprobe.sh arraylist-managed "var l = std.ArrayList(u8).init(std.heap.page_allocator); _ = &l;"; ./samples/zigprobe.sh callconv-C "const f = struct { fn f() callconv(.C) void {} }.f; _ = &f;"; ./samples/zigprobe.sh dupeZ "var a = std.heap.page_allocator; _ = a.dupeZ(u8, \"x\") catch {};"' -->
```text
array-repeat: rejected: error: binary operator '*' has whitespace on one side, but not the other
bufPrintZ: rejected: error: root source file struct 'fmt' has no member named 'bufPrintZ'
meta-fields: rejected: error: deprecated in favor of @typeInfo
at-cImport: rejected: error: invalid builtin function: '@cImport'
at-fence: rejected: error: invalid builtin function: '@fence'
posix-fork: rejected: error: root source file struct 'posix' has no member named 'fork'
arraylist-managed: rejected: error: struct 'array_list.Aligned(u8,null)' has no member named 'init'
callconv-C: rejected: error: union 'lang.CallingConvention' has no member named 'C'
dupeZ: rejected: error: no field or member function named 'dupeZ' in 'mem.Allocator'
```

| Old habit | Use instead in 0.17.1 |
|---|---|
| `[_]u8{0} ** n` | `var a: [n]u8 = @splat(0)` (or `std.mem.zeroes`) |
| `std.fmt.bufPrintZ` | `std.fmt.bufPrintSentinel(buf, fmt, args, 0)` (deprecated in favour of `std.mem.printSentinel`) |
| `std.meta.fields(T)` | `@typeInfo(T).@"struct"` and its `field_names`, `field_types` |
| `@cImport` | `b.addTranslateC(.{ ... })` in `build.zig`, then `mod.addImport("c", tc.createModule())` |
| `@fence` | an empty `asm volatile ("" ::: .{ .memory = true })` for a compiler barrier; `std.atomic` for hardware ordering |
| `std.posix.fork` | `std.os.linux.fork()` (the child may use only system calls) |
| `std.ArrayList(T).init(a)` | `var l: std.ArrayList(T) = .empty;` and pass the allocator to every call |
| `callconv(.C)` | `callconv(.c)` |
| `allocator.dupeZ` | `allocator.dupeSentinel(u8, s, 0)` |

The ones that still work are as informative:

<!-- run: sh -c './samples/zigprobe.sh splat "var a: [4]u8 = @splat(0); _ = &a;"; ./samples/zigprobe.sh linux-fork "_ = std.os.linux.fork();"; ./samples/zigprobe.sh arraylist-empty "var l: std.ArrayList(u8) = .empty; _ = &l;"; ./samples/zigprobe.sh callconv-c "const f = struct { fn f() callconv(.c) void {} }.f; _ = &f;"; ./samples/zigprobe.sh dupeSentinel "var a = std.heap.page_allocator; _ = a.dupeSentinel(u8, \"x\", 0) catch {};"' -->
```text
splat: accepted
linux-fork: accepted
arraylist-empty: accepted
callconv-c: accepted
dupeSentinel: accepted
```

## B.5 Types and layout

| Construct | Layout guarantee | Use |
|---|---|---|
| `struct` | none: the compiler may reorder fields | ordinary data |
| `extern struct` | the C layout of the target | C ABI, file and wire formats ([Appendix G](G-c-abi-and-interoperability-reference.md)) |
| `packed struct(uN)` | bit-exact, first field in the lowest bits | registers, flags, descriptors ([Appendix H](H-x86-64-architecture-reference.md)) |
| `enum(uN)` / `union(enum)` | integer tag of the stated size / tagged union | opcodes, messages |
| `[:0]const u8` | slice with a zero sentinel | C strings (`s[s.len] == 0`) |

## B.6 Allocators, errors, comptime

- Allocators are values passed in (`std.mem.Allocator`): `std.heap.DebugAllocator(.{})` (its `deinit()` returns `.ok` or `.leak`), `ArenaAllocator`, `FixedBufferAllocator`, `std.heap.page_allocator`, `smp_allocator`, and `std.testing.allocator` in tests. Writing your own: [Chapter 7](../chapters/07-memory-allocators/README.md) (the `VTable` has `alloc`, `resize`, `remap`, `free`, each with an `std.mem.Alignment`).
- Errors are values: `error{...}!T`, `try`, `catch`, `errdefer`; a recursive function cannot use an inferred error set (write `anyerror!void`).
- `comptime` runs ordinary code at compile time (`@setEvalBranchQuota(n)` raises the 1000-branch limit); `inline for` unrolls over comptime-known sequences; `@typeInfo` replaces most reflection helpers.
- Tests are `test "name" { ... }` blocks, run by `zig test file.zig` or `zig build test`; a file's tests run only if the root file references it (`test { _ = @import("other.zig"); }`).

## B.7 The build system in one file

<!-- listing: samples/zigref/build.zig -->
```zig
const std = @import("std");

pub fn build(b: *std.Build) void {
    const mod = b.createModule(.{
        .root_source_file = b.path("src/refs.zig"),
        .target = b.standardTargetOptions(.{}),
        .optimize = b.standardOptimizeOption(.{}),
    });
    const tests = b.addTest(.{ .root_module = mod });
    b.step("test", "Run the reference examples").dependOn(&b.addRunArtifact(tests).step);
}
```

| Call | Meaning |
|---|---|
| `b.createModule(.{ .root_source_file, .target, .optimize, .link_libc, .single_threaded })` | a compilation unit; share code between executables as a module with `.imports`, never by relative `@import` from two roots |
| `b.addExecutable(.{ .name, .root_module })`, `b.addLibrary(.{ .linkage = .dynamic/.static, ... })`, `b.addTest(.{ .root_module })` | artifacts |
| `b.addTranslateC`, `b.addOptions()` + `mod.addOptions("config", opts)` | C headers; build-time options as a module |
| `exe.setLinkerScript(path)`, `exe.entry = .{ .symbol_name = "reset" }`, `exe.bundle_compiler_rt = false` | freestanding and embedded builds ([Chapters 17–20](../chapters/17-building-a-bootloader/README.md)) |
| `run.addPassthruArgs()` | forwards `zig build run -- args` (there is no `b.args` any more) |
| `b.standardTargetOptions(.{})`, `-Dtarget=`, `-Doptimize=` | cross-compilation ([Appendix N](N-cross-compilation-reference.md)) |

Optimization modes are `.debug`, `.safe` (ReleaseSafe), `.fast`, `.small`. The working notes with every 0.17.1 surprise met while writing the chapters are `book_003/notes/zig-0.17.1-facts.md` in the repository.
