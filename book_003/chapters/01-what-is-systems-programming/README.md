# Chapter 1 — What Is Systems Programming?

<!-- diagrams: 4 -->

Books 1 and 2 taught you to read a machine and to read other people's programs. This book teaches you to build the software that
sits *under* ordinary applications: utilities, services, loaders, filesystems tools, runtimes, and in the last part a program that
starts on bare hardware. The language is Zig, version **0.17.1** (every listing in this book is compiled with that release; the
exact version matters because Zig's standard library changes between releases).

This first chapter does not build anything large. It answers a question you will need for the next 35 chapters: *what exactly
is systems programming, and where does a piece of software sit in the stack?* We answer it by running one tiny program at four
different levels and watching the operating system, because the operating system does not care which level you used.

**Prerequisites.** [Book 1, Chapter 2](../../../book_001/chapters/02-first-executable/README.md) (a program makes system calls) and
[Book 1, Chapter 22](../../../book_001/chapters/22-debugging/README.md) (reading a trace). Book 2 is helpful, not required for this chapter.
You need Zig 0.17.1, `strace` and `readelf`; Chapter 4 builds the whole workshop, and `make` in this directory builds this chapter.

**By the end of this chapter you can** place a program in the software stack; show with `strace` which system calls it really
makes; explain why the same call looks different in Zig, in C and in the kernel; measure what a resource (a descriptor, a system
call) costs; and build the same source for several operating systems and architectures.

## 1.1 What the word means

Application programming asks "what should the program do for its user?" Systems programming asks "what must exist so that
programs can do anything at all?": memory, files, processes, devices, a network, a way to start. A systems program usually
has one or more of these properties:

- its *users are other programs* (a library, a runtime, a shell, a loader, a driver, a server);
- it *manages a resource* (memory, descriptors, disk blocks, processes, time) and must account for every unit of it;
- it *must keep working when things fail* (a full disk, a closed pipe, an unreadable file), because other software depends on it;
- it *cares what a result costs* (system calls, copies, cache lines), because its cost is multiplied by everything above it;
- it *runs close to the operating system or hardware*, so it must follow interfaces that were written down by someone else.

Nothing in that list says "kernel". Most systems programming is done in user space: `ls`, `cp`, `sshd`, the dynamic linker, a
language runtime, a database's storage engine. This book follows that wider definition, and its last part goes below the operating
system (a bootloader, interrupts, a device) once you can see what you are standing on.

## 1.2 The stack

```text
  your application          prints a report, serves a web page
  --------------------------------------------------------------
  libraries and runtimes    Zig's std, the C library, a JVM, a shell
  --------------------------------------------------------------
  system-call interface     ~350 numbered entry points into the kernel   <- the boundary
  --------------------------------------------------------------
  the kernel                processes, memory, files, devices, network
  --------------------------------------------------------------
  hardware                  CPU, memory, disk, network card
```

The line labelled *boundary* is the one that matters. Everything above it is ordinary code that can be replaced, wrapped or removed;
everything below is reached only through numbered system calls. Book 1 crossed the boundary by hand with the `syscall`
instruction. This book crosses it from a language with a real standard library, so a fair first question is: *how much of that
library is between my code and the kernel, and what does it cost?*

## 1.3 One message, four levels

Here is the same program four times: write `hello, stack` and a newline to standard output. Each version stops at a different level
of the diagram.

The standard library level (Zig's `std`; `main` receives an `init` value that carries the I/O interface, the allocator, the
arguments and the environment):

<!-- listing: src/hello_std.zig:2-10 -->
```zig
const std = @import("std");

pub fn main(init: std.process.Init) !void {
    var buf: [64]u8 = undefined;
    var w = std.Io.File.stdout().writer(init.io, &buf);
    try w.interface.writeAll("hello, stack\n");
    try w.interface.flush();
}
```

The C library level: Zig can call a C function without a header, by declaring it; the build links libc (`link_libc = true` in
`build.zig`). We use C here for a genuine purpose: to show what the C library's `write` is.

<!-- listing: src/hello_libc.zig:2-9 -->
```zig
const std = @import("std");

extern "c" fn write(fd: c_int, buf: [*]const u8, count: usize) isize;

pub fn main() void {
    const msg = "hello, stack\n";
    _ = write(1, msg, msg.len);
}
```

The raw system call level, still in Zig: `std.os.linux` contains the numbered calls and no libc is linked.

<!-- listing: src/hello_raw.zig:2-8 -->
```zig
const std = @import("std");
const linux = std.os.linux;

pub fn main() void {
    const msg = "hello, stack\n";
    _ = linux.write(1, msg, msg.len);
}
```

And the instruction itself. Zig has no keyword for `syscall`, so this is one of the places where assembly is genuinely required
(Book 1, Chapter 2 did it for the whole program). The comment lists the convention that Book 1 taught:

<!-- listing: src/hello_asm.zig:3-14 -->
```zig
const std = @import("std");

pub fn main() void {
    const msg = "hello, stack\n";
    _ = asm volatile ("syscall"
        : [ret] "={rax}" (-> usize),
        : [number] "{rax}" (1),
          [fd] "{rdi}" (1),
          [buf] "{rsi}" (msg),
          [len] "{rdx}" (msg.len),
        : .{ .rcx = true, .r11 = true, .memory = true });
}
```

Build all of them and run each one (`make`):

<!-- run: for p in hello_std hello_libc hello_raw hello_asm; do ./zig-out/bin/$p; done -->
```
hello, stack
hello, stack
hello, stack
hello, stack
```

Same output. Now ask the kernel what it saw. `trace.sh` (in this directory) runs a program under `strace` and prints the system
calls with addresses and process numbers removed so that the output is the same on every run. These are the calls of the raw
version, in order:

<!-- run: ./trace.sh names zig-out/bin/hello_raw -->
```
execve
mmap
arch_prctl
prlimit64
prlimit64
sigaltstack
rt_sigaction
rt_sigaction
rt_sigaction
rt_sigaction
write
exit_group
```

Twelve calls. Only one of them, `write`, is the program's own: the others are the Zig runtime preparing the process in a Debug build
(an alternate signal stack, handlers for crashes, the stack limit). That matches what Book 1 taught about `_start`: something runs
before `main`. <!-- expect: ./trace.sh count zig-out/bin/hello_raw => 12 --> The number is 12 for the Debug build of this program
with this Zig.

The `write` itself, at three of the four levels:

<!-- run: ./trace.sh calls write zig-out/bin/hello_raw -->
```
write(1, "hello, stack\n", 13) = 13
```
<!-- run: ./trace.sh calls write zig-out/bin/hello_asm -->
```
write(1, "hello, stack\n", 13) = 13
```
<!-- run: ./trace.sh calls write zig-out/bin/hello_libc -->
```
write(1, "hello, stack\n", 13) = 13
```

Identical: `write(1, "hello, stack\n", 13)`. The raw call, the instruction and the C library function end at the same kernel entry.
The fourth level, the standard library, did something I did not expect, and I want to show it rather than hide it:

<!-- run: ./trace.sh calls pwritev zig-out/bin/hello_std -->
```
pwritev(1, [{iov_base="hello, stack\n", iov_len=13}], 1, 0) = 13
```

`std.Io.File`'s writer used `pwritev`, a *positional vectored* write (descriptor 1, one buffer, offset 0), not `write`. For a
terminal or pipe the kernel ignores the offset; for a file it matters, because `pwritev` does not move the file position. I
did not choose this: the library did, and the only way I found out was to look. That is the central habit of systems
programming: **the call you wrote is not necessarily the call that was made, so check.**

### What each level adds

I counted all the system calls of each program (Debug build):

<!-- run: for p in hello_asm hello_raw hello_std; do echo "$p $(./trace.sh count zig-out/bin/$p)"; done -->
```
hello_asm 12
hello_raw 12
hello_std 36
```

The two lowest levels make twelve calls; the standard library makes 36, three times as many, because it also asks how many CPUs
there are, installs handlers for `SIGIO` and `SIGPIPE`, and maps memory for its allocator and its I/O buffers. The C level is a
different kind of larger: the program is *dynamically linked*, so the kernel starts the loader first, and the loader finds and maps the
libraries (this is Book 2, Chapter 16). You can see the request for the loader in the file itself:

<!-- expect: readelf -lW zig-out/bin/hello_libc | grep -c INTERP => 1 -->
<!-- expect: readelf -lW zig-out/bin/hello_raw | grep -c INTERP => 0 -->

`hello_libc` has an `INTERP` program header (the path of the dynamic loader); `hello_raw` has none. The first two lines of the
trace of `hello_libc` are the kernel starting the loader, which then opens `ld.so.cache` and the libraries. The program's own
`write` is far down the list and is still the only one that prints.

Release builds remove most of the Debug runtime. The Makefile builds the same sources again with `-Doptimize=ReleaseSmall`:

<!-- run: ./trace.sh names out/small/bin/hello_raw -->
```
execve
mmap
arch_prctl
prlimit64
prlimit64
sigaltstack
write
exit_group
```

Six calls before `write`: building for release removed the crash handlers, but the process still has to set up thread-local storage
(`arch_prctl`) and a stack limit. The point is not the number; it is that the cost of *starting* is a property of the build mode
and of the runtime, not of your code.

```text
                hello_asm / hello_raw         hello_std               hello_libc
  your code     main                          main                    main
                  |                             |                       |
  library       (nothing)                     std.Io (positional      libc write()
                  |                              vectored write)         |
  boundary      write -----------------------> pwritev ------------->   write
                  |                             |                       |
  kernel        the same kernel, the same file description, the same bytes
```

## 1.4 System interfaces

A *system interface* is a contract written down by someone else: the system-call table, the C library's functions, the file
formats. You will meet it as numbers, structures and error codes. The most important thing the contract fixes is **how failure is
reported**, because the two levels above disagree:

<!-- listing: src/errshape.zig:3-17 -->
```zig
const std = @import("std");
const linux = std.os.linux;

extern "c" fn write(fd: c_int, buf: [*]const u8, count: usize) isize;

pub fn main(init: std.process.Init) !void {
    const raw: usize = linux.write(99, "x", 1);
    const via_libc: isize = write(99, "x", 1);
    const err: c_int = std.c._errno().*;
    var buf: [256]u8 = undefined;
    var w = std.Io.File.stdout().writer(init.io, &buf);
    try w.interface.print("raw system call returned {d}\n", .{@as(isize, @bitCast(raw))});
    try w.interface.print("C library returned {d}, errno {d} ({s})\n", .{ via_libc, err, @tagName(linux.errno(raw)) });
    try w.interface.flush();
}
```

Descriptor 99 is not open, so both calls must fail:

<!-- run: ./zig-out/bin/errshape -->
```
raw system call returned -9
C library returned -1, errno 9 (BADF)
```

The kernel returns **−9** in the result register (`-EBADF`); the C library converts that into the value **−1** and stores `9` in a
thread-local variable called `errno`. Zig's `std.os.linux.errno` does the opposite conversion for you: it looks at the raw value
and says "this is an error number (`BADF`)", so a Zig wrapper never needs a global `errno`. Chapter 2 builds that wrapper.

> **Look it up.** `man 2 syscall` describes the convention for every architecture; `man 3 errno` lists the error names; the
> numbers are in [`syscall_64.tbl`](../../../reference/manuals/vendor/syscall_64.tbl) (the Linux x86-64 table, cached in this
> repository). Zig 0.17.1's own reference for `std.os.linux` is its source: `lib/std/os/linux.zig` under `zig env`'s `lib_dir`.

## 1.5 Resource management

Every descriptor, mapping and process is a resource with a limit. Here is a program that leaks the simplest one:

<!-- listing: src/fdleak.zig:3-19 -->
```zig
const std = @import("std");
const linux = std.os.linux;

pub fn main(init: std.process.Init) !void {
    var count: usize = 0;
    const err = while (true) {
        const rc = linux.open("/dev/null", .{ .ACCMODE = .RDONLY }, 0);
        switch (linux.errno(rc)) {
            .SUCCESS => count += 1, // we never close it: this is the leak
            else => |e| break e,
        }
    };
    var buf: [128]u8 = undefined;
    var w = std.Io.File.stdout().writer(init.io, &buf);
    try w.interface.print("opened {d} files, then {s}\n", .{ count, @tagName(err) });
    try w.interface.flush();
}
```

The limit belongs to the *process* and is set by the shell (`ulimit -n`). I run the program with a limit of 32 descriptors:

<!-- run: sh -c 'ulimit -n 32; ./zig-out/bin/fdleak' -->
```
opened 29 files, then MFILE
```

Twenty-nine, not thirty-two: descriptors 0, 1 and 2 (standard input, output, error) were already open. The error, `MFILE`, is
`EMFILE` ("too many open files in this process"); a related one, `ENFILE`, means the whole *system* is out of file entries. A
systems program that does not close what it opens fails exactly like this, but hours later, in production, in some other function.
Exercise 3 fixes it with `defer`, the Zig construct that runs a statement when the scope ends, and Chapter 3 returns to it.

```text
  descriptor table of one process (the kernel's, one per process)       the limit (ulimit -n 32)
  ---------------------------------------------------------------------------------------------
   0 --> terminal (stdin)      3 --> /dev/null   <- fdleak opens 3 ... 31: 29 opens
   1 --> terminal (stdout)     4 --> /dev/null      the 30th open fails with EMFILE
   2 --> terminal (stderr)     ...
```

## 1.6 Reliability and failure

In an application a failed call may mean "tell the user". In systems software it means "decide": retry, fall back, release what you hold,
or stop cleanly, and *never* ignore it. Zig makes the decision visible: an error is an ordinary value (`error.OpenFailed`), the
function says in its type that it may fail (`!void`), and `try` either propagates the error or handles it where you choose. The
programs in this chapter return errors out of `main`; Zig then prints `error: Usage` and exits with a non-zero status.
Chapter 3 teaches the details. For now notice what `fdleak` does: it does not crash when the limit is hit, it *reports* it. A crash
is a different thing: Chapter 27 returns to what a program should do when it cannot continue.

## 1.7 Performance and efficiency: the system call as a unit of cost

```text
  user mode      main() ---> write(1, "x", 1) ---+                     +--- next statement
                                                  | syscall instruction |
  kernel mode                                     +--> find file, copy 1 byte, return
                 1000 times: 1000 mode switches. Buffered: 1 switch for 1000 bytes.
```

A system call is not a function call. It switches the processor into the kernel and back, and many CPU mitigations make that
more expensive than it used to be. You do not need the exact price to see the effect: write 1000 bytes one call at a time, or
fill a buffer and write once.

<!-- listing: src/bytes.zig:6-18 -->
```zig
pub fn main(init: std.process.Init) !void {
    var it = std.process.Args.Iterator.init(init.minimal.args);
    _ = it.next();
    const mode = it.next() orelse return error.Usage;
    if (std.mem.eql(u8, mode, "unbuffered")) {
        for (0..1000) |_| _ = linux.write(1, "x", 1); // 1000 system calls
    } else if (std.mem.eql(u8, mode, "buffered")) {
        var buf: [1000]u8 = undefined;
        var w = std.Io.File.stdout().writer(init.io, &buf);
        for (0..1000) |_| try w.interface.writeByte('x'); // fills the buffer ...
        try w.interface.flush(); // ... one system call
    } else return error.Usage;
}
```

<!-- expect: ./trace.sh calls write zig-out/bin/bytes unbuffered | wc -l => 1000 -->
<!-- expect: ./trace.sh calls pwritev zig-out/bin/bytes buffered | wc -l => 1 -->

The unbuffered version makes 1000 `write` calls; the buffered one makes one `pwritev`. The output is the same 1000 bytes. I
did not time them in this chapter, because a timing depends on the machine and the load (this machine often has a large
compile running); counting calls is exact and is what you can reason about. Exercise 2 asks you to predict the count for other buffer
sizes, and the answer is not the obvious one.

## 1.8 Portability: one source, several systems

The standard-library level is the one that is portable by design. The same `hello_std.zig` builds for other architectures and
another operating system with a flag, and `cross.sh` does it and asks `file` what each result is:

<!-- run: ./cross.sh -->
```
x86_64-linux     ELF 64-bit LSB executable, x86-64
aarch64-linux    ELF 64-bit LSB executable, ARM aarch64
riscv64-linux    ELF 64-bit LSB executable, UCB RISC-V
x86_64-windows   PE32+ executable for MS Windows 6.00 (console), x86-64
```

Four targets from one compiler on one machine; none of them was run here except the first (this computer cannot run ARM, RISC-V
or Windows programs without an emulator or the other system), so what the table proves is the *format* of each file, not
its behaviour. The raw level is not portable in the same way. `std.os.linux.write` means "the Linux system call" and nothing
else. The compiler will happily build it for Windows too:

<!-- run: zig build-exe src/hello_raw.zig -target x86_64-windows -O ReleaseSmall -femit-bin=out/cross/hello_raw.exe; file -b out/cross/hello_raw.exe | cut -d, -f1-2 -->
```
PE32+ executable for MS Windows 6.00 (console), x86-64
```
<!-- expect: objdump -d out/cross/hello_raw.exe | grep -c syscall => 1 -->

A Windows executable that contains a Linux `syscall` instruction. I did not run it (Windows has no such system call: its
kernel interface is a different table, Book 2, Chapter 20); the point is that the compiler checked the *syntax* and
not the *meaning*. Portability in systems programming means choosing the level at which a call is made on purpose.

## 1.9 Putting it together: where is a piece of software?

Ask three questions of any program, in this order:

1. **What does it call?** `strace` shows system calls; `ltrace` or a debugger shows library calls.
2. **What is between it and the kernel?** `readelf -l` shows whether a loader (`INTERP`) is involved; `readelf -d` shows
   the libraries it needs.
3. **What does the platform promise?** Man pages (section 2 for system calls, 3 for the C library), kernel documentation, the
   ABI documents ([System V x86-64](../../../reference/manuals/vendor/x86-64-psabi-1.0.pdf)).

This is the same discipline as Book 2, run in the other direction: there you recovered a program's interfaces from its binary;
here you choose them and must be able to defend the choice.

## Guided exercises

Solutions are in [`exercises/solutions/ch01/`](../../exercises/solutions/ch01/) (spoilers), checked by `check_ch01.py`.

1. **Which calls are the program's?** Compare the trace of `hello_libc` with the trace of `hello_raw` (`./trace.sh names`).
   Which calls appear only in `hello_libc`, in what order does the loader make them, and where does `write` come? Which of
   the twelve calls of `hello_raw` does the Debug runtime make, and which one is the program's?
2. **Predict, then measure.** `ex2_chunks.zig` writes 1000 bytes through a buffer of *N* bytes. For *N* = 1, 10, 64, 500, 999 and 1000
   write your prediction of the number of write calls first, then count them with `trace.sh`. Explain any difference, and find the formula.
3. **Fix the leak.** Make `fdleak` open and close `/dev/null` 100,000 times without ever reaching the limit, using `defer`.
   Run it with `ulimit -n 16` to prove it.
4. **Four targets.** Without running `cross.sh`, predict the `Machine:` line `readelf -h` prints for the `aarch64-linux`
   and `riscv64-linux` builds; then check.
5. **Another failing call.** Write `errshape2`, like `errshape`, for `open("/nonexistent/file")`. What does each level return?

## Independent challenge

Write `bytecount FILE`, which prints the size of a file **by reading it** (not by calling `stat`), using **fewer than 64
system calls in total** on a 1 MiB file. First do it the naive way, one byte per `read`, and measure how many calls it makes;
then choose a buffer size that meets the limit and say how you chose it. (The Debug runtime alone is 12 calls.)

## Documentation exercise

`man 2 syscall` has a table of the registers each architecture uses for a system call. Find the x86-64 row. The **fourth**
argument is not in the register that the C calling convention uses for its fourth argument. Which register is it, and
why must it differ (hint: what does the `syscall` instruction itself change)? Verify with an experiment: `pread64` takes four
arguments (`fd`, buffer, count, offset); call it with inline assembly so that it reads one byte at offset 3 of a file that contains
`0123456789`. Say what the manual said and what the experiment showed.

## Summary

- Systems programming builds the software that other programs stand on: it manages resources, survives failure, counts costs and
  follows interfaces someone else wrote.
- The system-call boundary is the same whatever level calls it. Libraries add startup work, buffering and sometimes a different
  call (`pwritev` for `write`): look at what really runs.
- Errors cross the boundary in two shapes: the kernel returns `-errno`, the C library `-1` plus `errno`; Zig turns both into values.
- Resources are limited and must be released (`defer`); costs are counted in system calls; a build runs on every target it
  compiles for but is only tested where it can run.

## What to carry forward

Chapter 2 gives the interface a name, `sys.zig`, a small wrapper over the Linux calls that turns `-errno` into Zig errors, and
looks at descriptors, memory protection, permissions and the environment. Chapter 3 is the Zig you need; Chapter 4 the workshop
(tests, a debugger, QEMU). The tool you take with you now is `trace.sh`: count and name the system calls of anything you build.
