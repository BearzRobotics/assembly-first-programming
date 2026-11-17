# Zig 0.17.1 facts found while writing Book 3 (working notes; source for the Zig reference appendix)

### 01-what-is-systems-programming
- `pub fn main(init: std.process.Init) !void`: `init.io`, `init.gpa`, `init.arena`, `init.environ_map`, `init.minimal.args`; arguments: `std.process.Args.Iterator.init(init.minimal.args)`, `it.next()`.
- Output: `var w = std.Io.File.stdout().writer(init.io, &buf); w.interface.print(...); w.interface.flush()`.
- `build.zig`: `b.createModule(.{ .root_source_file = b.path(..), .target, .optimize, .link_libc })`, `b.addExecutable(.{ .name, .root_module })`, `b.addTest(.{ .root_module })`.
- `std.os.linux`: raw calls return `usize`; `linux.errno(rc)`; `linux.open` on x86-64 is system call 2 (`open`), not `openat`; `linux.O` is a packed struct (`.{ .ACCMODE = .RDONLY }`).
- Inline assembly: `asm volatile ("syscall" : [ret] "={rax}" (-> usize) : [n] "{rax}" (1), ... : .{ .rcx = true, .r11 = true, .memory = true })`.
- `std.c._errno().*` is libc's `errno` (needs `link_libc`).

### 02-understanding-the-operating-system-interface
- `std.fmt.bufPrintZ` does not exist: format `"...\x00"` with `bufPrint` and `@ptrCast(p.ptr)`.
- `linux.winsize` is not pub: use `std.posix.winsize`; `linux.T.IOCGWINSZ`; `linux.F.GETPIPE_SZ`; `linux.W.IFSIGNALED`, `W.TERMSIG`, `W.EXITSTATUS`.
- `pub const std_options: std.Options = .{ .enable_segfault_handler = false };` turns off the Debug SIGSEGV stack-trace handler.
- Reading a null address needs `*allowzero volatile u8`; the checked `@ptrFromInt(0)` of a plain pointer is a compile or safety error.
- Environment: `init.environ_map.get(name)`, `.count()`.

### 03-zig-for-systems-programming
- `std.ArrayList(T)` is unmanaged: `var l: std.ArrayList(T) = .empty; try l.append(gpa, x); l.deinit(gpa);` (`std.array_list.Managed` is deprecated).
- `std.meta.fields` is a `@compileError("deprecated in favor of @typeInfo")`: `const info = @typeInfo(T).@"struct"; inline for (info.field_names, info.field_types) |n, t| ...`.
- `@setEvalBranchQuota(N)`: compile-time loops stop at 1000 backward branches (`error: evaluation exceeded 1000 backwards branches`).
- C headers: `b.addTranslateC(.{ .root_source_file = b.path("c/x.h"), .target, .optimize, .link_libc = true })`, then `mod.addImport("c", tc.createModule())`. `@cImport` is not in the 0.17.1 language reference.
- `b.args` is gone: `run.addPassthruArgs()`. `std.Build.Step.Run`; `b.addOptions()` + `mod.addOptions("config", options)`; `b.addLibrary(.{ .name, .linkage = .static, .root_module })`.
- Allocators: `std.heap.DebugAllocator(.{}) = .init` (its `deinit()` returns `.ok` or `.leak`), `std.heap.ArenaAllocator = .init(child)`, `std.heap.FixedBufferAllocator = .init(&buf)`; also present: `SmpAllocator`, `SafeAllocator`, `BufferFirstAllocator`, `BrkAllocator`.
- `export fn f(..) callconv(.c) ..`; `callconv(.c)` is lower case. A mixed `zig build-exe x.c y.zig -lc` fails on a TLS assert: build the Zig file with `zig build-obj` and link with `gcc`.
- Debug executables are about 10 MB; `-O ReleaseSmall` about 5 KB (no libc).

### 04-building-the-development-workshop
- `b.addFmt(.{ .paths = &.{ b.path("src"), b.path("build.zig") }, .check = true })` (paths are `LazyPath`, not strings); `lib.getEmittedDocs()` + `b.addInstallDirectory(.{ .source_dir, .install_dir = .prefix, .install_subdir = "docs" })` writes `index.html`, `main.js`, `main.wasm`.
- `zig init` writes `build.zig`, `build.zig.zon` (with `.minimum_zig_version = "0.17.1"` and a fingerprint), `src/main.zig`, `src/root.zig`.
- `zig fmt --check` rejects unformatted code; run `zig fmt` on pasted files.
- QEMU + GDB: do NOT `set architecture i8086` (the 'g' packet is 64-bit); in real mode `$cs`=0xf000 and `$rip`=0xfff0 at reset.

### 05-processes-and-threads
- `std.os.linux.*` syscalls return `usize`; `linux.errno(rc)` gives the `E`. `std.posix` in 0.17.1 has no `fork`/`execve`/`wait`/`pipe`; it does have `sigaction` (returns void), `kill`, `getppid`, `memfd_create`, `mmap` (slice API), `sigaltstack`, `prctl`.
- `std.Io.Mutex` and `Condition` exist but every call takes an `Io`; the chapter builds its own from `linux.futex_4arg(ptr, .{ .cmd = .WAIT, .private = true }, expected, null)` and `futex_3arg(..., .WAKE ...)`.
- Builtins are new: `@Int(.signed, bits)`, `@backingInt`, `@fromBackingInt`, `@splat` for arrays; `std.fmt.bufPrintSentinel(buf, fmt, args, 0)` replaces `bufPrintZ`; `gpa.dupeSentinel(u8, s, 0)` replaces `dupeZ`; `std.fmt.allocPrintSentinel`; `out.splatByteAll(' ', n)`; `std.ArrayList(T)` is the unmanaged one: `.empty`, `append(gpa, x)`, `deinit(gpa)`.
- `main(init: std.process.Init)`: `init.io`, `init.gpa`, `init.environ_map` (`.get`, `.keys()`, `.values()`), `init.minimal.args.iterate()`; buffered stdout: `std.Io.File.stdout().writer(io, &buf)` then `&w.interface`; flush before `exit_group`.
- Two executables that import the same file must share it through a module (`createModule` + `.imports`), not by relative `@import` from both roots.
- `std.Thread.spawn(.{}, fn, .{args})`, `.join()`; `std.atomic.Value(T)`: `.init`, `.load`, `.fetchAdd`, `.swap`, `.cmpxchgStrong`, `.raw`.
- `linux.Sigaction{ .handler = .{ .handler = f }, .mask = linux.sigemptyset(), .flags = 0 }`; `linux.sigaction` asserts the signal is not KILL/STOP (raw `linux.syscall4(.rt_sigaction, ...)` returns `EINVAL`).

### 06-virtual-memory
- `b.standardOptimizeOption(.{ .preferred_optimize_mode = .safe })` only applies with `-Drelease`; for a default of `.safe` write `b.option(std.builtin.Optimize, "optimize", "...") orelse .safe`. The enum values are lowercase: `.debug .safe .fast .small`.
- `linux.mmap(null, len, prot, flags, fd, off)` takes packed structs: `.{ .READ = true, .WRITE = true }` and `.{ .TYPE = .PRIVATE, .ANONYMOUS = true }` (`MAP_TYPE` is `.SHARED`, `.PRIVATE`...); `.NORESERVE` is a field. `linux.siginfo_t.fields.sigfault.addr` is the fault address. `linux.stack_t{ .sp, .size, .flags }`; `sigaltstack` through `linux.syscall2(.sigaltstack, ...)`.
- `@typeInfo(T).@"enum"` has no `.fields` here (use `std.enums.values(T)`); `[_]T{0} ** n` needs `@splat`: `var a: [n]usize = @splat(0)`.
- Zig's start-up code installs SIGSEGV/SIGBUS handlers in safe builds (message + trace + abort): a child that wants the kernel's raw signal must `sigaction(.SEGV/.BUS, default)` first.
- `linux.ftruncate(fd, off_t)` wants `i64`; `linux.statx(fd, "", AT.EMPTY_PATH, .{ .SIZE = true }, &st)`; `std.heap.pageSize()` for the page size.

### 07-memory-allocators
- `std.mem.Allocator.VTable` has `alloc`, `resize`, `remap`, `free`, each taking an `Alignment` (`std.mem.Alignment`, an enum: `.fromByteUnits(n)`, `.toByteUnits()`, `.of(T)`; there are no enum literals like `.@"64"`) and a `ret_addr`.
- `Allocator.alignedAlloc` needs a comptime alignment; for a runtime alignment call `allocator.rawAlloc(len, alignment, 0)` / `rawFree` / `rawResize` / `rawRemap`.
- `std.Io.Mutex` needs an `Io` instance to lock; for a lock inside an allocator use `std.atomic.Value(u32)` with `cmpxchgWeak` and `std.atomic.spinLoopHint()`. `std.heap.FixedBufferAllocator.threadSafeAllocator` exists.
- `std.process.Init` gives `init.io`, `init.gpa`, `init.arena` and `init.minimal.args.toSlice(arena)`; time is `std.Io.Clock.awake.now(io).nanoseconds` (an `i96`).
- `std.Thread.spawn(.{}, fn, args)` and `join()` are unchanged; `std.testing.allocator`, `std.heap.page_allocator`, `smp_allocator`, `ArenaAllocator`, `DebugAllocator(.{})` (with `.init` and `deinit()` returning `.ok`/`.leak`) exist.
- `[_]usize{0} ** 256` is a syntax error ("whitespace on one side"): use `var a: [256]usize = @splat(0)`.
- `zig run --dep NAME -Mroot=FILE -MNAME=PATH` runs a file with a module dependency (used by the solutions). A file cannot `@import` a path outside its module root.

### 08-executable-loading
- Guests with no runtime: `pub export fn _start() callconv(.naked) noreturn { asm volatile (\\ xorl ..., \\ callq %[entry:P] : : [entry] "X" (&entry)); }` where `entry` is `fn (...) callconv(.c) noreturn`; build with `.os_tag = .linux, .abi = .none`, `exe.image_base = 0x400000; exe.pie = false;`. A root file without `main` is fine when it exports `_start`.
- `std.os.linux`: `open(path, .{ .ACCMODE = .RDONLY }, 0)`, `pread`, `lseek(fd, 0, SEEK.END)`, `mmap(addr, len, PROT{...}, MAP{ .TYPE = .PRIVATE, .ANONYMOUS, .FIXED_NOREPLACE, .STACK }, fd, off)` returning `usize` (check with `errno(rc)`), `mprotect`, `sigaction(@enumFromInt(n), act, oldact)` with `Sigaction.handler.handler` (SIG.DFL is `@ptrFromInt(0)`), `getauxval(type)` (works in a normal Zig exe), `write(fd, ptr, len)` takes a pointer, not a slice.
- `init.minimal.environ.block.slice` is `[:null]const ?[*:0]const u8` (the raw environment); `init.minimal.args.toSlice(arena)` gives `[]const [:0]const u8`.
- `eload.pie = true` gives a PIE host; `exe.strip = false` is the default for Debug but not for ReleaseSmall: set `.strip = false` on the module when you want `nm`.
- `std.mem.bytesAsSlice(Phdr, bytes)` panics with "incorrect alignment" on an unaligned `[]u8`: copy with `bytesToValue` instead.
- Struct field named `align` is a keyword clash: write `@"align"`.

### 09-dynamic-linking-and-runtime
- Shared library: `b.addLibrary(.{ .name, .linkage = .dynamic, .version = .{ .major, .minor, .patch }, .root_module })` produces `libNAME.so.M.m.p` plus the `libNAME.so.M` and `libNAME.so` links and records the soname `libNAME.so.M`; install into a custom directory with `b.addInstallArtifact(lib, .{ .dest_dir = .{ .override = .{ .custom = "v1" } } })`.
- `module.linkLibrary(lib)` adds the build-cache directory to the executable's RUNPATH; `module.addObjectFile(lib.getEmittedBin())` does not. `module.addRPathSpecial("$ORIGIN/../v1")` adds a RUNPATH entry. `exe.link_z_lazy = true` (a field of `Step.Compile`) links with `-z lazy`; the default is not lazy.
- A Zig executable with `link_libc = true` records `NEEDED libm.so.6, libc.so.6, ld-linux-x86-64.so.2` and, in a Debug build, imports about 100 libc functions (98 `JUMP_SLOT`s).
- `std.DynLib.open/lookup/close` exist; there is no `DynLib.getError`: call `std.c.dlerror()`. `std.c.dl_iterate_phdr` exists, `dladdr` does not: declare `extern "c" fn dladdr(...)` yourself. `std.c.dl_phdr_info` has `.addr`, `.phdr`, `.phnum`; `Phdr.type` compares with `.DYNAMIC`, `.LOAD`.
- Constructors/destructors: `export const f: *const fn () callconv(.c) void linksection(".init_array") = &ctor;` (and `.fini_array`).
- A struct of the same name with different fields per build option: `pub const Config = if (options.abi == 1) extern struct {...} else extern struct {...};` with `b.addOptions()` and `mod.addOptions("options", opts)`.
- `std.mem.Allocator.dupeSentinel(u8, s, 0)` (no `dupeZ`); `std.Io.Writer.fixed(buf)` with `.end` for the length written; `@ptrCast(@alignCast(&buf))` on an under-aligned array panics: declare `var cfgbuf: [16]u8 align(8)`.

### 10-files-and-filesystems
- Array repetition `**` no longer exists (`[_]u8{0} ** n` is an error "binary operator '*' has whitespace on one side"): use `@splat(0)` (`var b: [n]u8 = @splat(0)`).
- `@typeInfo(ErrorSetType).error_set.error_names` is an optional slice of names (`.?`); `linux.E` enum members have no `E` prefix (`.NOENT`, not `.ENOENT`); `linux.errno(rc)` turns a raw return into `E`.
- `std.os.linux` has no `umask` wrapper: `linux.syscall1(.umask, mask)`. Raw wrappers return `usize` (negative errno in disguise); `linux.O` is a packed struct (`.{ .ACCMODE = .RDONLY, .CREAT = true }`); `linux.STATX` is a packed struct of bools; `linux.Statx` has `rdev_major`, `dev_major` etc.
- `pub fn main(init: std.process.Init) !void` gives `init.io`, `init.arena`, `init.gpa`, `init.minimal.args.toSlice(arena)`; stdout is `std.Io.File.stdout().writer(io, &buf)` and its `.interface` is a `*std.Io.Writer` (`print`, `writeAll`, `flush`).
- `std.ArrayList(T)` is unmanaged (`.empty`, `append(gpa, x)`, `toOwnedSlice(gpa)`); `std.mem.Allocator` has no `dupeZ`: `dupeSentinel(u8, s, 0)`; `std.fmt.allocPrintSentinel(gpa, fmt, args, 0)`; `std.mem.trimEnd`.
- A recursive function with an inferred error set (`!void`) gives "dependency loop with length 2": declare `anyerror!void`.
- `@min(a, b)` narrows its result type to the smaller range (`@min(u64, 8)` is a `u4`): give the destination a type (`const n: u64 = @min(...)`).
- `for (xs) |x| if (cond) y = x;` is rejected ("invalid left-hand side to assignment"): use braces.
- `std.hash.Crc32.hash(bytes)` is the IEEE CRC-32 (same as zlib's `crc32`).
- `arena.alignedAlloc(u8, .fromByteUnits(4096), n)` for an aligned buffer.

### 11-storage-and-block-devices
- `std.os.linux.IoUring.init(entries, flags)`; `ring.read(user_data, fd, .{ .buffer = buf }, offset)` already takes a submission entry: do NOT call `get_sqe()` first (the blank entry is a NOP that completes with result 0); `submit_and_wait(n)`, `copy_cqe()` and the completion's `res` (bytes or -errno).
- `std.Random.DefaultPrng.init(seed)`, `.random().bytes(&buf)`.
- `std.mem.readInt(T, slice[a..][0..N], .little)`, `writeInt` with the same shape; slices-of-arrays `x[off..][0..n]` give array pointers.
- `std.hash.Crc32.hash` equals the CRC-32 that GPT uses (zlib/IEEE).
- ioctl numbers for block devices: `BLKGETSIZE64 = 0x80081272`, `BLKSSZGET = 0x1268`, `BLKPBSZGET = 0x127b`.
- Modules can import across chapter directories: `b.createModule(.{ .root_source_file = b.path("../10-files-and-filesystems/src/sys.zig") })`.

### 12-device-interfaces
- `linux.faccessat(dirfd, path_ptr, mode, flags)` returns `usize`; `linux.getrandom(buf, len, flags)`; `linux.nanosleep(&ts, null)` with `linux.timespec{ .sec, .nsec }`; `linux.clock_gettime(.REALTIME, &ts)`.
- ioctl request numbers are written out as constants (`TIOCGPTN = 0x80045430`, `TIOCSPTLCK = 0x40045431`, `TCGETS = 0x5401`, `TIOCGWINSZ = 0x5413`, `TIOCSWINSZ = 0x5414`, `FIONREAD = 0x541b`); `struct termios` of `TCGETS` is 36 bytes on x86-64 Linux with `c_lflag` at offset 12.
- `std.StringHashMap(void)`, `keyIterator()`; `{?d}` formats an optional integer.

### 13-networking
- `pub fn main(init: std.process.Init) !void`; arguments: `var it = init.minimal.args.iterate(); _ = it.next();`; environment block for `execve`: `init.minimal.environ.block.slice.ptr`; `init.minimal.environ.getPosix("PATH")`.
- `std.os.linux` calls return `usize` (a result or -errno): use `linux.errno(rc)`; `linux.sockaddr.in` = `{family, port, addr: u32, zero}`; `epoll_event` = `{events, data: .{ .u64 = x }}`; `linux.poll` takes `[*]pollfd`; flags are packed structs (`linux.O{ .NONBLOCK = true }`).
- `[_]T{.{}} ** n` in a declaration is rejected ("binary operator '*' has whitespace on one side"): use `@splat(.{})`.
- `std.fmt.bufPrint` works; `bufPrintZ` is gone; `bufPrintSentinel` is deprecated in favour of `std.mem.printSentinel`.
- `build.zig`: `b.createModule(.{ .root_source_file, .target, .optimize })`, `b.addExecutable(.{ .name, .root_module })`, `b.addTest(.{ .root_module })`; modules can import files outside their directory only as separate modules (`mod.addImport("net", other)`), which is how `exercises/solutions/ch13/build.zig` reuses the chapter's `net.zig`.
- A test that imports another file runs its tests only if the root file mentions it: `test { _ = @import("frame.zig"); }`.
- `@backingInt(enum)`/`@fromBackingInt` exist; `i2` and similar names are primitive types (a variable named `i2` does not compile).

### 14-interprocess-communication
- `linux.fork()` works; the child must use only system calls (the std runtime is not reset). `linux.wait4(pid, *i32, flags, null)`; `linux.W.IFEXITED/EXITSTATUS/IFSIGNALED/TERMSIG` take `u32`.
- No wrappers (use `linux.syscallN(.name, ...)`): `mq_*`, `rt_sigqueueinfo`, `umask`; CMSG macros do not exist: build `linux.cmsghdr` by hand (len 20 = 16-byte header + 4, padded to 24; `linux.msghdr`/`msghdr_const`; iovec is `std.posix.iovec`/`iovec_const` with fields `base`, `len`).
- Futex: `linux.futex_4arg(addr, .{ .cmd = .WAIT, .private = false }, expected, null)` and `futex_3arg(addr, .{ .cmd = .WAKE, .private = false }, 1)`; use `private = false` across processes that map the page at different addresses.
- `mmap(null, len, .{ .READ = true, .WRITE = true }, .{ .TYPE = .SHARED }, fd, 0)` returns a `usize` address; `linux.MFD.CLOEXEC`; `linux.memfd_create(name, flags)`; `linux.EFD.SEMAPHORE|NONBLOCK|CLOEXEC`; `linux.SFD`; `linux.signalfd_siginfo` has `signo`, `pid`, `int`, `status`.
- `linux.Sigaction{ .handler = .{ .handler = fn }, .mask, .flags }`, handler type `fn (linux.SIG) callconv(.c) void`; `linux.SIG.IGN`/`DFL`; `linux.sigaddset(&set, .USR1)`; a real-time signal: `@as(linux.SIG, @enumFromInt(40))`; `linux.SA.RESTART`.
- `std.fmt.bufPrintZ` is gone; `std.mem.printSentinel` replaces `bufPrintSentinel`.

### 15-services-and-process-supervision
- `linux.pidfd_open(pid, 0)`, `linux.pidfd_send_signal(fd, .TERM, null, 0)`, `linux.setpgid`, `linux.setsid`, `linux.chdir`, `linux.getcwd`, `linux.access`, `linux.fcntl(fd, linux.F.GETFL/SETFL, ...)` exist; `linux.umask` does not (`linux.syscall1(.umask, mask)`).
- `std.ArrayList(T)` is the unmanaged form: `var l: std.ArrayList(T) = .empty; try l.append(a, x); l.toOwnedSlice(a)`.
- `std.mem.sort(T, slice, context, lessThan)`; `std.mem.tokenizeAny/tokenizeScalar/splitScalar`; `std.mem.printSentinel`; `std.heap.ArenaAllocator` from `init.arena.allocator()`.
- `inline for` with `@field(spec, name)` works for setting struct fields by comptime name.

### 16-understanding-the-boot-process
- `pub fn main(init: std.process.Init) !void`; arguments `init.minimal.args.iterate()`; files `std.Io.Dir.cwd().openFile(io, path, .{})`, `file.readPositionalAll(io, buf, off)`; stdout `std.Io.File.stdout().writer(io, &buf)` then `.interface.print/flush`.
- UEFI entry: `pub fn main() uefi.Status` (target `.{ .cpu_arch = .x86_64, .os_tag = .uefi, .abi = .msvc }`, output `bootx64.efi` + `.pdb`); `uefi.system_table.con_out.?.outputString(utf16 ptr)`; `runtime_services.resetSystem(.shutdown, .success, null)` ends QEMU.
- Static Linux program with no libc: target `.{ .cpu_arch = .x86_64, .os_tag = .linux, .abi = .none }`, `pub fn main() noreturn`, `std.os.linux.{write,mkdir,mount,open,read,reboot,getpid}` (raw syscalls: results are `usize`, cast with `@as(isize, @bitCast(rc))` to test for errors). 4.9 KB with ReleaseSmall + strip.
- `[_]u8{0} ** n` does not parse (`binary operator '*' has whitespace on one side`): use `@splat(0)`.

### 17-building-a-bootloader
- Freestanding target: `b.resolveTargetQuery(.{ .cpu_arch = .x86_64, .os_tag = .freestanding, .abi = .none, .cpu_features_sub = featureSet(&.{ .mmx, .sse, .sse2, .avx, .avx2 }), .cpu_features_add = featureSet(&.{.soft_float}) })`; module options `.red_zone = false`, `.code_model = .kernel`, `.single_threaded = true`, `.unwind_tables = .none`; `exe.setLinkerScript(b.path(..))`, `exe.entry = .disabled`; `exe.addObjCopy(.{ .format = .binary })` then `b.addInstallFileWithDir(copy.getOutput(), .bin, "name")`.
- Debug mode freestanding without SSE: "failed to select fpext f128 f64" / "emit MIR failed" (ubsan runtime wants SSE): use ReleaseSafe.
- Panic handler: `pub const panic = std.debug.FullPanic(fn (msg: []const u8, ret_addr: ?usize) noreturn)`.
- `std.elf.Elf64.Ehdr` / `Elf64.Phdr` (nested spelling; `ident` is a struct with `.magic`, `.class`), `elf.MAGIC`; `std.fmt.bufPrint`; inline asm: `asm volatile ("outb %[v], %[p]" : : [v] "{al}" (value), [p] "{dx}" (port))` and `: [r] "={al}" (-> u8)`.
- `linksection(".text._start")` goes between the parameter list and `callconv`; `export fn` for entry points; `extern var __bss_start: u8` reads a linker-script symbol.
- UEFI: see Chapter 16's notes; `bs.getMemoryMapInfo()`, `bs.allocatePool(.loader_data, n)`, `bs.getMemoryMap(@alignCast(buf))` -> `MemoryMapSlice` with `.iterator()`; `d.type == .conventional_memory`.
- `-Dname` options: `b.option([]const u8, "kernel", ...)`; extra `zig build -Dkernel=PATH --prefix DIR` is how the exercises build other kernels (their sources can only import modules by name: bootinfo, serial, cmdline).

### 18-interrupts-and-exceptions
- `callconv(.naked)` bodies are only `asm volatile (...)` (a comptime-built string, `std.fmt.comptimePrint` and `++` allowed); the function pointer type is `*const fn () callconv(.naked) void`; `export fn` makes the symbol global for `jmp isr_common` / `call dispatch`.
- Clobbers are a struct: `: .{ .rax = true, .rcx = true, .memory = true }`; operand constraints `"=m"`, `"r"`, `"{al}"`.
- `packed struct(u128)` / `packed struct(u80)` (a `TablePointer` for lgdt/lidt): fields from bit 0; a `u80` packed struct is 10 bytes of data.
- `@call(.never_inline, f, .{})`: `export fn` does not stop inlining in ReleaseSafe.
- `b.addOptions()` + `options.createModule()` + `module.addImport("config", ...)` passes build options to freestanding code; `b.option(bool, ...)` gives `-Dforget_addrsp`.
- gdb: Zig globals are named `idt.table`, `gdt.table` (minimal symbols: use the address from `nm`); frames through naked stubs do not unwind (`bt 2`).

### 19-communicating-with-hardware
- `pub fn main(init: std.process.Init) !void`: `init.io`, `init.arena`; stdout: `std.Io.File.stdout().writer(io, &buf)` then `w.interface.print(..)` and `.flush()`.
- Files/dirs take `io`: `std.Io.Dir.openDirAbsolute(io, path, .{ .iterate = true })`, `dir.iterate()` then `it.next(io)`, `std.Io.Dir.openFileAbsolute(io, path, .{})`, `f.readPositionalAll(io, &buf, 0)`, `f.close(io)`. `std.ArrayList(T) = .empty`, `list.append(allocator, x)`.
- Raw syscalls: `std.os.linux.syscall3(.ioperm, ..)`, `linux.errno(r)`, `linux.open(path, .{ .ACCMODE = .RDONLY }, 0)`.
- Build: `b.createModule(.{ .root_source_file, .target, .optimize, .single_threaded })`, `b.addExecutable(.{ .name, .root_module })`, `exe.setLinkerScript(path)`, `b.resolveTargetQuery(.{ .cpu_arch = .x86, .os_tag = .freestanding, .abi = .none, .cpu_features_sub = std.Target.x86.featureSet(&.{ .mmx, .sse, .sse2, .avx, .avx2 }), .cpu_features_add = std.Target.x86.featureSet(&.{.soft_float}) })`. A build list used with `inline for` must be comptime-known (a name chosen by `if (std.mem.eql(..))` on a loop variable is not: put the choices in the tuple).
- Inline asm: clobbers are a struct, `asm volatile ("" ::: .{ .memory = true })`; register constraints `"{al}"`, `"{dx}"`, `"={eax}"`; `callconv(.c)` for exported entry functions. `align(4) linksection(".multiboot")` (this order). A symbol referenced from `comptime asm` must be `export`ed (`export var kernel_stack`).
- No `@fence` in 0.17.1; `std.atomic` has `Value(T)` and `spinLoopHint`; a compiler barrier is the empty asm above.
- `**` array repetition with a literal on the left was rejected here ("binary operator '*' has whitespace on one side"): use `@splat(x)` or `std.mem.zeroes`.
- `zig test file.zig` prints `All N tests passed.`; `zig build test` is cached (a second run prints nothing).
- `strip` defaults to true for ReleaseSmall freestanding builds here (`llvm-nm`: no symbols): set `.strip = false` on the module for symbols.

### 20-embedded-systems
- Build options: `const opts = b.addOptions(); opts.addOption(bool, "clear_bss", true); mod.addOptions("config", opts);` then `@import("config")` in the module.
- `exe.entry = .{ .symbol_name = "reset" }` for a program whose entry is not `_start` (otherwise lld warns "cannot find entry symbol _start" and Zig fails the build on the warning).
- `exe.bundle_compiler_rt = false` for AVR: with it on, "sub-compilation of compiler_rt failed ... address space 'flash' cannot cast into address space 'generic'".
- RISC-V: `std.Target.riscv.featureSet(&.{ .f, .d })` in `cpu_features_sub` removes floating point; `.code_model = .medium` was needed for `la sp, __stack_top` at 0x80000000.
- Thumb: `.cpu_arch = .thumb, .cpu_model = .{ .explicit = &std.Target.arm.cpu.cortex_m3 }, .abi = .eabi`. A vector table: `export const vectors: [2]*const anyopaque linksection(".vectors") = .{ &__stack_top, @ptrCast(&reset) };` (the Thumb bit comes out right).
- A volatile pointer to a `var` the compiler can see (`const seen: *volatile [16]u32 = &table`) stops it folding away a loop over a never-written table.
- `std.heap.FixedBufferAllocator.init(&buf)`; `.end_index` is public.
- `[16]u32` zero init: `std.mem.zeroes([16]u32)` (the `**` form was rejected).
