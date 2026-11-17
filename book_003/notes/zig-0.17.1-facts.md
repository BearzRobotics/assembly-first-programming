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


## Wave 2 (chapters 21-36)

### 21-command-line-utilities
- `std.ascii.findIgnoreCase(haystack, needle)` (there is no `indexOfIgnoreCase`); `std.ascii.eqlIgnoreCase`, `toUpper/toLower`, `isWhitespace`, `isHex`.
- Zig's start-up code installs a do-nothing **handler** for SIGPIPE (not SIG_IGN: `strace -e trace=rt_sigaction` shows `sa_handler=0x...`), so a `write` to a closed pipe fails with `EPIPE`; a handler is reset to default by `execve`, but code that keeps running (a forked child, the program itself) must call `sigaction(.PIPE, SIG_DFL)` to die by the signal. Both Chapter 21 (`sys.defaultSigpipe`) and Chapter 22 (`childSetup`) do.
- `[_]bool{false} ** 256` does not parse any more: `var a: [256]bool = @splat(false)`.
- `std.mem.Allocator.dupeSentinel(u8, s, 0)` (no `dupeZ`); `std.ArrayList(T)` is unmanaged (`.empty`, `append(gpa, x)`); `std.mem.sort` is stable, `std.sort.pdq` is not.
- `@FieldType(T, "name")` gives a field's type; `std.process.Init` gives `init.minimal.args.toSlice(arena)` (`[]const [:0]const u8`, and slicing `[1..]` keeps the sentinel) and `init.minimal.environ.block.slice`.
- `linux.statx(AT.FDCWD, path, flags, .{ .SIZE = true, .TYPE = true }, &st)`; `st.mode`, `st.size`.

### 22-shells-and-command-interpreters
- `linux.fork()` is the `fork` system call on x86-64 (not `clone`): an `strace -e trace=fork` filter, not `clone`, shows it.
- `linux.wait4(pid, &status, flags, null)` with `linux.W.NOHANG`, `.UNTRACED`; `linux.W.IFSTOPPED/STOPSIG/IFSIGNALED/TERMSIG`; `linux.ioctl(fd, 0x5410 /*TIOCSPGRP*/, @intFromPtr(&pgid))`; `linux.setpgid`, `linux.dup2`, `linux.fcntl(fd, linux.F.DUPFD_CLOEXEC, 10)`, `linux.pipe2(&fds, .{ .CLOEXEC = true })`, `linux.getdents64`.
- `linux.execve(path, @ptrCast(argv.ptr), @ptrCast(envp.ptr))` takes `[*:null]const ?[*:0]const u8` for both; a sentinel-terminated slice from `ArrayList.toOwnedSliceSentinel(a, null)` works for the environment; `std.fmt.allocPrintSentinel(a, fmt, args, 0)`.
- `linux.sigaction(sig, &act, null)` with `act.handler = .{ .handler = linux.SIG.IGN }` / `SIG.DFL`; `linux.SIG` is an enum: `@enumFromInt(15)`.
- A struct field named after a type (`i2`) clashes: `error: name shadows primitive 'i2'`.

### 23-system-libraries-apis-and-abis
- Version script: `lib.version_script = b.path("maps/x.map");` (a field of `Step.Compile`); it is applied by Zig's linker (lld). `b.addLibrary(.{ .name, .linkage = .dynamic, .version = .{ .major, .minor, .patch }, .root_module })` writes `libNAME.so.M.m.p`, the soname `libNAME.so.M` and the two symbolic links.
- Conditional exports: `comptime { if (cond) @export(&fn, .{ .name = "name" }); }`; a non-`export` function never reaches `.dynsym`. `std.c.malloc` / `std.c.free` exist with `link_libc = true`; `callconv(.c)` function pointer types (`*const fn (usize) callconv(.c) ?*anyopaque`) describe C callbacks.
- A Debug build of a library adds dozens of `__ubsan_handle_*` exports (as in Chapter 9): build libraries with `.optimize = .ReleaseSmall`.
- `b.addLibrary(.{ .linkage = .static })` gives an `ar` archive with ONE member named by a build-cache path (`.zig-cache/o/<hash>/tab_zcu.o`): filter with `sed 's#.*/##'` before pinning it.
- Without `build.zig`: `zig build-lib -dynamic -OReleaseSmall -lc -fsoname=libtab.so.1 --version-script MAP --dep options -Mroot=tab.zig -Moptions=opts.zig --name tab -femit-bin=OUT` where `opts.zig` is a plain file (`pub const rev: u32 = 13;`); `zig build-obj ... -fPIC -lc` gives an object that GNU `ld -shared --version-script` can link.
- `zig translate-c -lc header.h` prints the Zig declarations (`pub extern fn tab_open(opts: [*c]const tab_options, out: [*c]?*tab_t) c_int;`, an `opaque` for an incomplete struct); `b.addTranslateC(.{ .root_source_file, .target, .optimize, .link_libc })` then `module.addImport("c", tc.createModule())`.
- A consumer module can link a library built in the same `build.zig` with `module.addObjectFile(lib.getEmittedBin())` plus `module.addRPathSpecial("$ORIGIN/../dir")`; making the executable depend on the install step creates a dependency loop.

### 24-runtimes
- `std/start.zig` exports `_start` unless the root source file DECLARES one (`@hasDecl(root, "_start")`); exporting `_start` from another file gives `error: exported symbol collision: _start` and `root source file struct 'x' has no member named 'main'`. Declare `pub export fn _start() callconv(.naked) noreturn { asm volatile (rt.start_asm : : [entry] "X" (&rt.Entry(main, opts).entry)); }` in the root file; `start_asm` is a `pub const` multiline string shared from a library file.
- Inside a function's `asm` operand template registers are written `%%rbp`; inside module-level assembly (`comptime { asm (...); }`) with a single `%`. A doc comment (`///`) cannot be attached to a `comptime` block. A `callconv(.naked)` function cannot be called from Zig (and unused parameters are an error): write the routine as module-level assembly with a `.globl` symbol and declare `extern fn green_switch(from: *usize, to: usize) callconv(.c) void;`.
- `std.os.linux.tls.initStatic(phdrs: []elf.ElfN.Phdr)` is public: it builds the static TLS block and sets the thread pointer. With a `threadlocal var x: u32` (PT_TLS alignment 4) it panics `incorrect alignment` in a safe build because the TCB lands at offset 4; `threadlocal var x: u32 align(16)` avoids it.
- `pub const panic = std.debug.FullPanic(handler)` with `fn handler(msg: []const u8, ret_addr: ?usize) noreturn` must be in the ROOT file (a program re-exports it: `pub const panic = rt.panic;`). Safe-build checks (index, overflow, `unreachable`, `@panic`) all end there with messages such as `index out of bounds: index 3, len 3`, `integer overflow`, `reached unreachable code`.
- `b.option(std.builtin.Optimize, "optimize", "...") orelse .safe` gives a default safe build (the enum values are lowercase `.debug .safe .fast .small`; `standardOptimizeOption(.{ .preferred_optimize_mode = ... })` applies only with `-Drelease`). Safe builds are 900 KB with DWARF, 550 KB stripped of debug info; `strip --strip-debug -o` keeps the symbols.
- `std.ArrayList(T).pop()` returns an optional (`while (list.pop()) |x|`); `std.StringHashMapUnmanaged(V)` with `.empty`, `put(gpa, k, v)`, `get`; `std.meta.stringToEnum(E, str)`; `std.Io.Dir.cwd().readFileAlloc(io, path, gpa, .limited(n))`; `std.process.Args.Iterator`: `init.minimal.args.iterate()`; `var a: [8]?*const fn () void = @splat(null);`; `linux.exit_group(code)` is `noreturn`.
- Without `build.zig`: `zig build-exe -O ReleaseSafe -target x86_64-linux-none --image-base 0x400000 -fno-PIE --dep rt --dep green -Mroot=prog.zig -O ReleaseSafe -target x86_64-linux-none --dep freelist -Mrt=rt.zig ... -Mgreen=green.zig ... -Mfreelist=freelist.zig` (every module repeats `-O` and `-target`).
- Zig's std start-up code (safe build, no libc) makes 22 system calls for a one-line program with an empty environment and 32 with 200 variables (extra `mmap`/`munmap`).

### 25-compilers-and-toolchains
- `std.Io.Dir.cwd().readFileAlloc(io, path, gpa, .limited(1 << 20))` reads a whole file; `std.Io.File.stderr().writer(io, &buf)` like stdout; `std.process.exit(n)`.
- `std.ArrayList(u8)` is unmanaged: `.empty`, `list.print(gpa, fmt, args)`, `list.appendSlice(gpa, s)`, `list.appendNTimes(gpa, c, n)`, `list.toOwnedSlice(gpa)`.
- `std.StaticStringMap(Tag).initComptime(.{ .{ "fn", .kw_fn }, ... })` then `.get(word)` for keyword tables.
- Zig's inline assembly is AT&T syntax by default: `xor ebp, ebp` fails with "unknown use of instruction mnemonic without a size suffix"; write `xorl %ebp, %ebp` / `callq zc_main` (a symbol that exists in another object can be named directly after an `extern fn` declaration).
- `std.os.linux.write(fd, ptr: [*]const u8, n)` wants a many-item pointer: `buf[i..].ptr`, not `&buf[i]`.
- An object for the linker: `b.addObject(.{ .name = "rt", .root_module = ... })`, `b.addInstallFile(obj.getEmittedBin(), "lib/rt.o")` (not `b.installArtifact`), target `.{ .cpu_arch = .x86_64, .os_tag = .linux, .abi = .none }`, `.optimize = .ReleaseSmall`, `.strip = true`.
- A build option reaches the code through `b.addOptions()` + `mod.addOptions("config", opts)` and `@import("config")`; `b.option(bool, "name", "help") orelse false`. A second `zig build -Dname=true` installs a differently named artifact beside the first.
- `[_]u8{x} ** n` in an expression is a syntax error here (whitespace around `**`): use `@splat`.
- `zig cc --version` prints clang 22.1.8 (bundled); `zig cc -target x86_64-linux-gnu.2.17` selects glibc 2.17's headers and symbols; the first build for a new libc takes several seconds (stubs), later ones are cached.
- `zig build-exe -O ReleaseSmall -fno-strip -target x86_64-linux-none` keeps symbols (ReleaseSmall strips by default); a 128-bit division shows `compiler_rt.udivmod.__udivti3` as a local text symbol of the executable.

### 26-systems-security
- `std.heap.DebugAllocator(.{}) = .init`; `dbg.allocator()`, `dbg.deinit()` returns `.ok` or `.leak`. A double free is logged as `error(DebugAllocator): Double free detected` and the program carries on; if the freed block was the last one in its page the page is unmapped and a second free segfaults. In ReleaseFast it keeps no bookkeeping (a leak reports `ok`).
- A panic prints `thread N panic: MESSAGE` with a stack trace and calls `abort` (SIGABRT, status 134 through a shell); a fault in Debug/ReleaseSafe prints `Segmentation fault at address 0x...` through the same handler (also SIGABRT).
- `std.Io.Dir.readFileAlloc` returns nothing for `/proc` files (size 0): open and loop on `linux.read`.
- Classic BPF (seccomp) is not in std (`std.os.linux.BPF` is eBPF): declare `extern struct { code: u16, jt: u8, jf: u8, k: u32 }` and `extern struct { len: u16, filter: [*]const Insn }`; std has `linux.SECCOMP.RET.{ALLOW,KILL_PROCESS,ERRNO,TRAP}`, `.SET_MODE_FILTER`, `linux.seccomp(op, flags, ptr)`, `linux.prctl(option: i32, ...)` with `@intFromEnum(linux.PR.SET_NO_NEW_PRIVS)`. Filter arrays can be built by a `comptime` function; `linux.E` is a `u16` enum (an `ERRNO | E.PERM` expression does not typecheck).
- `linux.getpid_raw` does not exist: `linux.syscall0(.getpid)`. `linux.wait4` takes `*i32` while the `linux.W.*` macros take `u32` (`@bitCast`); `linux.W.TERMSIG(status)` returns the `linux.SIG` enum (`@intFromEnum`).
- `linux.unshare(flags: usize)`, `linux.CLONE.NEWUSER/NEWNET/NEWUTS`, `linux.utsname`, `linux.uname`; no wrappers for `openat2` or `sethostname`: `linux.syscall4(.openat2, dirfd, path_ptr, &how, @sizeOf(OpenHow))`, `linux.syscall2(.sethostname, ptr, len)`.
- `exe.pie = true` plus `.pic = true` in `createModule` gives an `ET_DYN` executable with no interpreter (static-pie).
- `std.Random.DefaultPrng.init(seed)`; `rnd.int(u3)`, `rnd.uintLessThan(usize, n)`, `rnd.bytes(buf)`; `std.crypto.timing_safe.eql([N]u8, a, b)`; `std.fmt.allocPrintSentinel(gpa, fmt, args, 0)`; `std.fmt.hexToBytes`; `{x}` on a byte slice prints it as hex.
- `std.heap.FixedBufferAllocator` allocates without any system call, which is what a seccomp-sandboxed worker needs after the filter is installed.

### 27-reliability-and-failure-handling
- `errdefer |err| ...` is gone: the grammar in the 0.17.1 language reference is `errdefer BlockExprStatement` (a capture gives "expected block or expression, found '|'"). To act on the error, `catch |e| { ...; return e; }`.
- `std.StringArrayHashMap` does not exist; `std.array_hash_map.String(V)` (unmanaged: `gpa` argument) and `std.array_hash_map.Auto(K, V)` do. `std.StringHashMapUnmanaged([]u8)` with `.empty`, `getPtr`, `fetchRemove`, `putAssumeCapacity`, `ensureUnusedCapacity` works.
- `@typeInfo(ErrSet).error_set.error_names` is an optional slice of `[:0]const u8` (use `.?`); `@field(ErrSet, name)` gives the error value (usable in `inline for`).
- `std.testing.FailingAllocator.init(backing, .{ .fail_index = n })` works outside `zig test` (it is a plain allocator wrapper); its public fields `alloc_index`, `fail_index`, `allocated_bytes`, `freed_bytes`, `has_induced_failure`. `std.testing.checkAllAllocationFailures(a, fn, .{extra args})` returns `error.SwallowedOutOfMemoryError` / `error.NondeterministicMemoryUsage` on misuse. Setting `fa.fail_index = maxInt(usize)` cancels a pending planned failure.
- `std.hash.Crc32.hash(bytes)` is the IEEE CRC-32 (same as zlib's).
- `linux.signalfd(-1, &set, linux.SFD.CLOEXEC)`, `linux.sigprocmask(linux.SIG.BLOCK, &set, null)`, `linux.signalfd_siginfo.signo`; `linux.pipe2(&fds, .{ .NONBLOCK = true, .CLOEXEC = true })`; `linux.fcntl(fd, linux.F.GETPIPE_SZ, 0)`; there is no `linux.setitimer` with `itimerval` (its `itimerspec` has the wrong field types): use `linux.syscall3(.setitimer, 0, @intFromPtr(&tv), 0)` with an `extern struct` of four `i64`.
- `linux.open` is system call `open`, not `openat` (strace shows `open(`; filter with `-e trace=open,openat`).
- `[_]u8{0} ** n` does not parse: `var a: [n]u8 = @splat(0)`.
- `std.fmt.bufPrintSentinel(&buf, fmt, args, 0)` replaces `bufPrintZ`.

### 28-performance-and-data-oriented-design
- `std.meta.fields` is a `@compileError` ("deprecated in favor of @typeInfo"): iterate an enum with an explicit array of its values.
- `std.MultiArrayList(T)`: `var m: std.MultiArrayList(T) = .empty; try m.ensureTotalCapacity(gpa, n); m.appendAssumeCapacity(x); m.items(.field); m.deinit(gpa)`.
- Benchmarking: `std.mem.doNotOptimizeAway(value)` exists; a build in `ReleaseFast` removes a loop whose result is unused (measured 10 ns for a 20-million-step loop); two modes of one source: `b.addExecutable` twice with `.optimize = .ReleaseFast` / `.Debug` and the same `root_source_file`.
- A `Debug` build is not uniformly slow: a latency-bound loop of dependent shifts ran at the same speed; `std.mem.sort` ran 8.6x slower.
- `linux.perf_event_attr` fields: `attr.type = .HARDWARE; attr.config = @intFromEnum(linux.PERF.COUNT.HW.INSTRUCTIONS); attr.flags.disabled = true`; `linux.perf_event_open(&attr, pid, cpu, group_fd, flags)`; here the call returns `ACCES`.
- No public `ucontext_t` for x86-64 Linux was found in `std` (a private one is in `std/debug/cpu_context.zig`): declare `extern struct { flags: u64, link: ?*anyopaque, stack: linux.stack_t, gregs: [23]u64 }`; RIP is `gregs[16]`. Handler type `fn (linux.SIG, *const linux.siginfo_t, ?*anyopaque) callconv(.c) void` with `.flags = linux.SA.SIGINFO | linux.SA.RESTART` and `.handler = .{ .sigaction = f }`.
- `std.Io.Dir.cwd().readFileAlloc(io, path, alloc, .limited(n))` reads a whole file; `std.mem.tokenizeAny`; `std.StringHashMapUnmanaged(V)`: `ensureTotalCapacity`, `getOrPut`, `iterator`.
- `std.posix.iovec_const` has fields `base`, `len`; `linux.writev(fd, &iov, n)`; IOV_MAX is 1024.

### 29-debugging-systems-software
- `std.heap.DebugAllocator(.{ .never_unmap = true, .retain_metadata = true })` logs `Double free detected` with three traces (allocation, first free, second free) and the program continues; the default configuration unmaps freed pages, so a use after free or a double free is a segmentation fault (in `Allocator.free`'s `@memset(bytes, undefined)`).
- `init.gpa` is a `SafeAllocator` that reports leaks at exit (`error(SafeAllocator): leaked [addr: ...]`): use `init.arena` in a tool that exits.
- `std.debug.dumpCurrentStackTrace(.{})` prints the current trace and returns; `std.debug.print` writes with `writev`; the trace stops after 10,000 frames ("Stopping trace after 10001 frames").
- Safe builds install a SIGSEGV handler: the process ends with SIGABRT (134), not SIGSEGV (139); ReleaseFast has none.
- ReleaseFast has no safety checks: out-of-bounds, overflow and `.?` on null "work"; division by zero is caught only by the CPU (SIGFPE).
- Thread sanitizer: `b.createModule(.{ ..., .link_libc = true, .sanitize_thread = true })`; the report ends the process with status 66.
- Zig's DWARF (DWARF 5, `DW_LANG_Zig`, producer `zig 0.17.1`) is read by `llvm-symbolizer`/`llvm-dwarfdump`; binutils' `addr2line` here says `DWARF error: unknown format content type 8193`.
- valgrind needs a build for the baseline CPU: `zig build -Dcpu=baseline` (`b.standardTargetOptions` accepts `-Dcpu`); a default build dies with SIGILL in Zig's own `memset`.
- `linux.prctl(@intFromEnum(linux.PR.SET_PTRACER), linux.PR.SET_PTRACER_ANY, 0, 0, 0)` opts a process in to being attached to under Yama.
- Futex wait with `linux.futex_4arg(&word.raw, .{ .cmd = .WAIT, .private = true }, expected, null)` and wake with `futex_3arg(..., .{ .cmd = .WAKE, .private = true }, n)`.
- `std.Thread.spawn(.{}, fn, args)`, `join()`; `std.process.Args.Iterator.init` works on POSIX only (Chapter 30 uses `iterateAllocator`).
- `zig build -Doptimize=ReleaseSafe --prefix out/safe` installs a second build into another prefix from the same `build.zig`.

### 30-documentation-and-maintenance
- `zig build docs`: `b.addLibrary(.{ .name, .linkage = .static, .root_module = m })`, `b.addInstallDirectory(.{ .source_dir = lib.getEmittedDocs(), .install_dir = .prefix, .install_subdir = "docs" })` writes `index.html`, `main.js`, `main.wasm`, `sources.tar` (the sources, including `tally/*.zig` and the std files); the pages are rendered in the browser, so a test can only check `sources.tar`.
- `b.addFmt(.{ .paths = &.{ b.path("src"), b.path("build.zig") }, .check = true })` as a step: `zig build fmt` fails on unformatted code.
- `std.process.Args.Iterator.init` is a `@compileError` on Windows ("use initAllocator instead"): `try init.minimal.args.iterateAllocator(init.arena.allocator())` works everywhere.
- `std.Io.Dir.cwd().readFileAlloc(io, path, gpa, .limited(n))`; `std.Io.File.stdin().reader(io, &buf)`, `rd.interface.peekGreedy(1)` then `rd.interface.toss(n)`; `std.Io.File.stderr().writer(io, &buf)`.
- `zig test --dep NAME -Mroot=FILE -MNAME=PATH` runs a file that imports a module; `zig build-lib -dynamic -OReleaseSmall --name tally -femit-bin=PATH FILE` builds a shared library with the soname `libtally.so` (without `--name` the soname is `libcapi.so`, from the file name); a Debug shared library also exports weak `__ubsan_handle_*` symbols (build ReleaseSmall or filter by the `tally_` prefix).
- `export fn f(...) callconv(.c)`; an `extern struct` has the C layout; `-Dtarget=aarch64-linux-musl` and `-Dtarget=x86_64-windows` cross-build the tool (Windows also needs the `iterateAllocator` change above).
- `std.meta.stringToEnum`, `std.mem.splitScalar`, `std.fmt.parseInt`, `std.mem.trim` are unchanged; `errdefer` inside a loop body runs when the body is left by an error.

### 31-project-unix-utility-suite
- `init.minimal.args.toSlice(arena)` returns `[]const [:0]const u8`, which does not coerce to `[]const []const u8`: copy into an `arena.alloc([]const u8, n)`.
- A function parameter or a local that has the name of a top-level declaration of the same file is an error ("shadows declaration"): a helper `pub fn args(...)` forbids parameters named `args`.
- `var files: []const []const u8 = x; files = &.{"-"};` needs the declared slice type; without it the right side is a `*const [1][]const u8`.
- `std.fmt.bufPrint(&b, "{d: >6}\t", .{n})` right-aligns in 6 columns; `{c}` takes a `u8`.
- Several executables from one source with build options: `inline for (.{ .{ "name", false }, ... }) |v| { const opts = b.addOptions(); opts.addOption(bool, "flag", v[1]); m.addImport("bugs", opts.createModule()); ... }`.
- `linux.exit_group(code)` ends at once; nothing buffered by the program is flushed (flush your own buffer first).

### 32-project-process-supervisor
- `linux.wait4(-1, &status, linux.W.NOHANG, null)` returns 0 when no child has ended and `ECHILD` (-10) when there is none; `linux.kill(pid, .TERM)`; `linux.SIG.CHLD/USR1` are enum members; compare a `signalfd_siginfo.signo` (`u32`) with `@as(u32, @intCast(@backingInt(linux.SIG.HUP)))`.
- `linux.W.TERMSIG(status)` is an enum-like value: `@backingInt(...)` gives the number.
- A struct field with an array of structs initialised `@splat(.{})` works for a fixed table of services: `var services: [32]Service = @splat(.{});` (all fields need defaults; `spec: config.Spec = undefined` is allowed).
- `inline for (.{ .{ "minisup", false }, .{ "minisup-nomask", true } }) |v|` plus `b.addOptions()` builds two executables from one file with a compile-time flag.
- A `switch` on an enum with all states returning from a `while (true)` loop works as a "look again" idiom (see `shutdownStep`).

### 33-project-filesystem-image-tool
- `std.unicode.utf8Encode(cp: u21, out: []u8)` returns the length; surrogate pairs must be combined by hand.
- `std.ascii.eqlIgnoreCase(a, b)` compares ASCII-case-insensitively and leaves other bytes exact.
- `std.mem.readInt(u16, bytes[o..][0..2], .little)` for packed on-disk fields; `std.hash.Crc32` is used by Chapter 11's `part.zig`.
- Struct fields referring to a slice returned by `gpa.alloc` need an allocator that outlives the struct: `std.heap.page_allocator` as a file-level constant is the simplest for a command-line tool that exits.
- `@as(u32, 1024) << @intCast(x)` for a shift by a runtime `u32`.
- Importing sibling chapters' sources as modules works across three chapters (`sys` from 10, `blk` and `part` from 11): the build file names each by path and wires `addImport`.
- `fn f(ctx: anytype, comptime sink: fn (@TypeOf(ctx), []const u8) anyerror!void)` passes a callback and its context without a closure.
