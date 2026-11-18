# Chapter 2 — Understanding the Operating System Interface

<!-- diagrams: 6 -->

Chapter 1 showed that the same message reaches the kernel through four levels of software. This chapter looks at the boundary
itself: what the kernel promises to every process, what it refuses, and how a program talks to it. By the end you will have
written `sys.zig`, a thin layer over the Linux system calls that the rest of this book builds on.

**Prerequisites.** [Chapter 1](../01-what-is-systems-programming/README.md) (the stack, `trace.sh`). From Book 1:
[system calls](../../../book_001/chapters/02-first-executable/README.md) and [the memory model](../../../book_001/chapters/04-registers-memory-instructions/README.md).
From Book 2: [Chapter 13](../../../book_002/chapters/13-system-and-library-interfaces/README.md) read the same boundary from outside.

**By the end of this chapter you can** explain what the kernel does for a process and what the hardware enforces; call Linux
system calls from Zig and turn their `-errno` results into errors; show how a process's address space, descriptor table, permissions
and environment are separate from every other process's; and find the answer to "what does this call do?" in the manual rather than
guess.

## 2.1 Kernel and user space

A processor can run code in at least two privilege levels. The kernel runs in the privileged one (ring 0 on x86-64): it may touch
any memory, program the page tables, talk to devices. Every other program runs in the unprivileged one (ring 3): it can compute on
its own memory and nothing else. To do anything else it asks the kernel, and the only door is the `syscall` instruction.

```text
        user space (ring 3)                          kernel space (ring 0)
   +-----------------------------+              +----------------------------------+
   | your process                |   syscall    | system-call table (~350 entries) |
   |  code, stack, heap          | -----------> |   sys_write, sys_openat, ...     |
   |  its own descriptor table   | <----------- | scheduler, memory manager,       |
   |  its own address space      |   result     | filesystems, drivers, network    |
   +-----------------------------+   in rax     +----------------------------------+
        may use only its own pages                  may use everything
```

Two facts follow and the rest of the chapter demonstrates them. First, **the kernel is the only way to share a resource safely**:
if two programs both want the disk, the kernel decides. Second, **the boundary is enforced by hardware, not by good manners**:
a user program that touches a page it does not own does not "corrupt" it, it is stopped (section 2.6).

## 2.2 System calls

A system call is *a number and up to six arguments*. The number selects an entry in the kernel's table; the arguments go in
registers (Book 1 listed them; `man 2 syscall` is the official table); the result comes back in `rax`. Zig's `std.os.linux.SYS` is
the x86-64 table, and the repository caches the kernel's own copy
([`syscall_64.tbl`](../../../reference/manuals/vendor/syscall_64.tbl)), so you can check one against the other:

<!-- listing: src/sysnum.zig:3-14 -->
```zig
const std = @import("std");
const linux = std.os.linux;
const pr = @import("pr.zig");

pub fn main() void {
    pr.print("write = {d}, getpid = {d}, openat = {d}, exit_group = {d}\n", .{
        @intFromEnum(linux.SYS.write), @intFromEnum(linux.SYS.getpid), @intFromEnum(linux.SYS.openat), @intFromEnum(linux.SYS.exit_group),
    });
    var u: linux.utsname = undefined;
    _ = linux.uname(&u);
    pr.print("sysname = {s}, machine = {s}\n", .{ std.mem.sliceTo(&u.sysname, 0), std.mem.sliceTo(&u.machine, 0) });
}
```

<!-- run: ./zig-out/bin/sysnum -->
```
write = 1, getpid = 39, openat = 257, exit_group = 231
sysname = Linux, machine = x86_64
```

`pr.zig` is a tiny helper that formats into a stack buffer and issues one `write`; it uses no standard-library I/O object, so it is
safe to call from a child process after `fork` (section 2.4). The last two lines used the `uname` call, which fills in a
structure: this is how every program learns what kernel it is on, with no C library.

```text
   sys.open("x", flags, 0)           the system call                         the kernel
   +-----------------------+   rax = 2 (open), rdi, rsi, rdx                +------------------+
   | Zig: linux.open(..)   | ---------------------------------------------> | finds the file   |
   | Zig: check(rc)        | <--------------------------------------------- | checks the mode  |
   +-----------------------+   rax = 3  or  rax = -2 (ENOENT)               +------------------+
          |                              error if rax is in -4095..-1
          +--> fd 3        or      error.NoEnt
```

### The wrapper: `sys.zig`

Raw results are awkward: a `usize` that is either a value or `-errno`. Chapter 1 showed the two conventions. We will not call a raw
`linux.open` in every program; `sys.zig` makes the conversion once:

<!-- listing: src/sys.zig:16-39 -->
```zig
/// Converts a raw result into a value or a Zig error. The kernel reports an error as a result in -4095..-1.
pub fn check(rc: usize) Error!usize {
    return switch (linux.errno(rc)) {
        .SUCCESS => rc,
        .PERM => error.Perm,
        .NOENT => error.NoEnt,
        .INTR => error.Intr,
        .IO => error.Io,
        .BADF => error.BadF,
        .AGAIN => error.Again,
        .NOMEM => error.NoMem,
        .ACCES => error.Acces,
        .FAULT => error.Fault,
        .EXIST => error.Exist,
        .NOTDIR => error.NotDir,
        .ISDIR => error.IsDir,
        .INVAL => error.Inval,
        .MFILE => error.MFile,
        .NOTTY => error.NotTty,
        .NOSPC => error.NoSpc,
        .PIPE => error.Pipe,
        else => error.Unexpected,
    };
}
```

Each wrapper in `sys.zig` is one system call and one `try check(...)`; nothing is allocated and nothing is hidden. You can see that
by running `fds` (section 2.5) under `strace`. Both `open` calls are the system call number 2, `open` itself; this surprised me, because
the C library on this machine makes the *newer* call `openat` (number 257, which the kernel's own table lists next to it) for the same
request. Zig's `linux.open` on x86-64 uses the older entry. Both exist; both work; the lesson of Chapter 1 again, *look at what ran*:

<!-- run: ../01-what-is-systems-programming/trace.sh calls open zig-out/bin/fds -->
```
open("/dev/null", O_RDWR) = 3
open("/dev/zero", O_RDONLY) = 3
```

`sys.zig` has its own unit tests (a missing file is `error.NoEnt`; a closed descriptor is `error.BadF`; a pipe round trip;
anonymous memory), which `zig build test` runs. We will add to this file in later chapters.

> **Look it up.** `man 2 open` documents each error a call can return, and `man 7 signal`, `man 7 pipe`, `man 7 path_resolution`
> explain the concepts. `man 2 intro` explains how to read section 2. They ship with the system you are running, so they match
> your kernel more closely than anything on the web.

## 2.3 System libraries

Between your code and `syscall` there is usually a library: the C library on most systems, or Zig's `std` here. It does four things.
It *wraps* the call (the Zig or C function with a proper type); it *adapts the error convention* (`-1` plus `errno`, or a Zig
error); it *adds services that are not system calls* (formatting, buffering, memory allocation, `printf`); and it *chooses which
call to make* (Chapter 1: `pwritev` for a `write`). A systems programmer decides, for each interface, whether to go through a
library (portable, convenient) or straight to the kernel (small, exact, Linux only). `sys.zig` goes straight to the kernel on
purpose: it is the layer that makes later chapters' behaviour visible.

## 2.4 Process boundaries

Every process has its own *address space*: its pointers are valid only inside it. `fork(2)` creates a second process with a copy of the
first's address space; from then on they diverge. This program changes a variable in the child:

<!-- listing: src/forkdemo.zig:15-24 -->
```zig
pub fn main() !void {
    var x: i32 = 1;
    const pid = linux.fork();
    if (pid == 0) { // the child
        x = 2;
        pr.print("child:  x = {d}\n", .{x});
        linux.exit_group(0);
    }
    const st = wait(pid);
    pr.print("parent: x = {d} (child exited with status {d})\n", .{ x, linux.W.EXITSTATUS(st) });
```

The second half opens a file, forks, lets the child write to it, then the parent writes, and finally reads the file back:

<!-- run: ./zig-out/bin/forkdemo -->
```
child:  x = 2
parent: x = 1 (child exited with status 0)
shared.txt holds:
from the child
from the parent
```

Two things to notice. `x` in the parent is still 1: the child's write changed *its own copy*. And the file holds both lines in order,
neither overwritten: after `fork` the two processes' descriptor 3 points to **one** open file description in the kernel, which holds
the file offset, so the child's write moved the offset for the parent too.

```text
   before fork                  after fork
   parent                       parent                    child
   x = 1       --->             x = 1                     x = 2        <- separate memory
   fd 3 --+                     fd 3 --+                  fd 3 --+
          |                            |                         |
          v                            v                         v
   [open file description:      [ ONE open file description: offset, flags, the file ]
    offset 0, the file]
```

Because memory is not shared, a child must *send* its result: through a pipe, a file, a signal or an exit status. Exercise 2 does this.
Zig 0.17.1's `std.process` also has a higher-level way to start programs, but Chapter 5 returns to `fork` and `exec` when it
builds processes properly; here the raw call is the clearer lesson.

## 2.5 File descriptors

A descriptor is a small non-negative integer: an index into a table the kernel keeps for each process. Entries point to *open file
descriptions* (a file, a pipe, a socket, a terminal, a device). The rules that matter are few: `open` returns the **lowest
free** number; `dup` copies an entry to the lowest free number; `close` frees it; descriptors 0, 1 and 2 are standard input,
output and error by convention. Linux shows the table under `/proc/self/fd`:

<!-- run: ./zig-out/bin/fds -->
```
open returned 3: /dev/null
dup returned 4: /dev/null
after close(3): fd 3 is (closed), fd 4 is /dev/null
the next open reuses the lowest free number: 3 (/dev/zero)
```

The first `open` returned 3 (0, 1, 2 are taken). `dup` returned 4, and both name `/dev/null`. After `close(3)`, the next `open` reused 3, not 5:
the lowest free number. This is not trivia: shells implement redirection by closing and reopening low descriptors before running a
program, and a program that closes descriptor 1 and then opens a file has just redirected its own output.

```text
   descriptor table (per process)            open file descriptions (kernel)
   0  -----------------------------------> terminal
   1  -----------------------------------> terminal
   2  -----------------------------------> terminal
   3  -----------+
   4  -----------+---------------------->  /dev/null   (offset, flags: shared by 3 and 4)
```

## 2.6 Memory protection

The kernel gives a process *pages* (4096 bytes on x86-64), each with permissions: read, write, execute, or none. The processor checks
every access in hardware; a forbidden one raises a fault, and the kernel answers by sending the process `SIGSEGV`, whose default action is to
kill it. `memprot` runs six accesses, each in a child so that the parent can report how it ended:

<!-- listing: src/memprot.zig:3-25 -->
```zig
const std = @import("std");
const linux = std.os.linux;
const sys = @import("sys");
const pr = @import("pr.zig");

// Without this, Debug builds install a SIGSEGV handler that prints a stack trace; we want the plain kernel behaviour.
pub const std_options: std.Options = .{ .enable_segfault_handler = false };

fn trial(comptime name: []const u8, comptime body: fn () void) void {
    const pid = linux.fork();
    if (pid == 0) {
        body();
        linux.exit_group(0); // reached only if the access was allowed
    }
    var status: i32 = 0;
    _ = linux.waitpid(@intCast(pid), &status, 0);
    const st: u32 = @bitCast(status);
    if (linux.W.IFSIGNALED(st)) {
        pr.print("{s}: killed by signal {d} ({s})\n", .{ name, @intFromEnum(linux.W.TERMSIG(st)), @tagName(linux.W.TERMSIG(st)) });
    } else {
        pr.print("{s}: ran to the end\n", .{name});
    }
}
```

<!-- run: ./zig-out/bin/memprot -->
```
read and write a read-write page: ran to the end
read a PROT_NONE page: killed by signal 11 (SEGV)
write a read-only page: killed by signal 11 (SEGV)
read after munmap: killed by signal 11 (SEGV)
read address 0: killed by signal 11 (SEGV)
read a kernel address: killed by signal 11 (SEGV)
```

Only the read-write page behaves. Reading a `PROT_NONE` page, writing a read-only page, using memory after `munmap`, reading
address 0 and reading a kernel address all end the same way: the process is killed by signal 11. In this program Zig's default
fault handler is switched off, because in a Debug build it would print a stack trace first; this is the plain kernel behaviour.
Notice, too, that Zig refuses to *write* a null dereference unless you say `allowzero`: the language is protecting you at compile
time from the same fault the hardware would raise at run time. The type of `touchRead` in `memprot.zig` opts out on purpose.

```text
   virtual address space of one process          one page (4096 bytes)
   0x0000_0000_0000_0000   unmapped: address 0 faults          +----------------+
   ...                                                          | permissions:   |
   0x0000_7fxx_xxxx_xxxx   your pages: R, RW, RX, or none       |   R W X       |
   ...                                                          +----------------+
   0xffff_8000_0000_0000   kernel half: any user access faults  mprotect(2) changes them
```

> **Look it up.** The page-table permission bits are described in the Intel SDM, Volume 3, chapter "Paging"
> ([cached copy](../../../reference/manuals/vendor/intel-sdm.pdf)); `man 2 mmap`, `man 2 mprotect` and `man 7 signal` describe the
> software side. We return to virtual memory properly in Chapter 6.

## 2.7 Permissions

A file's mode (nine permission bits plus a few more) is checked against the process's user id every time it is opened. The
check happens in the kernel at `open`, not later, so a program that holds an open descriptor keeps its access even if the mode changes.

<!-- run: ./zig-out/bin/perms -->
```
mode  read     write
0000  Acces    Acces
0400  allowed  Acces
0200  Acces    allowed
0600  allowed  allowed
```

The table is the result of asking the kernel, not of my reading the manual; the manual predicted it. Mode `0000` allows nothing, `0400`
only reading, `0200` only writing. (If you run this as root, the program says so and prints nothing: root is exempt from these
bits, so the experiment shows nothing. Test results in this book assume an ordinary user.) Exercise 4 shows that permission is checked
on the *directories* along a path too.

## 2.8 Environment variables

The environment is the one input that no `main` signature shows. The kernel copies the strings `NAME=value` onto the new
process's stack, after the arguments and before the auxiliary vector (Book 2, Chapter 14 shows the layout from the other side):

```text
   high addresses
   +------------------------------+
   | environment strings          |   "A=1\0B=2\0"
   | argument strings             |   "./prog\0"
   +------------------------------+
   | auxiliary vector (AT_...)    |
   | envp[]: pointers, ends NULL  |
   | argv[]: pointers, ends NULL  |
   | argc                         |  <- stack pointer at _start
   +------------------------------+
   low addresses
```

In Zig 0.17.1 the runtime parses it into `init.environ_map`, which a program receives through `main`. The block is also readable
as a file, `/proc/self/environ`, with NUL separators. `envdump` shows all three views:

<!-- listing: src/envdump.zig:9-27 -->
```zig
pub fn main(init: std.process.Init) !void {
    var it = std.process.Args.Iterator.init(init.minimal.args);
    _ = it.next();
    const mode = it.next() orelse return error.Usage;
    if (std.mem.eql(u8, mode, "count")) {
        pr.print("{d} variables\n", .{init.environ_map.count()});
    } else if (std.mem.eql(u8, mode, "get")) {
        while (it.next()) |name| {
            if (init.environ_map.get(name)) |v| pr.print("{s}={s}\n", .{ name, v }) else pr.print("{s} (unset)\n", .{name});
        }
    } else if (std.mem.eql(u8, mode, "raw")) {
        const fd = try sys.open("/proc/self/environ", .{ .ACCMODE = .RDONLY }, 0);
        defer sys.close(fd);
        var buf: [4096]u8 = undefined;
        const n = try sys.read(fd, &buf);
        var parts = std.mem.splitScalar(u8, buf[0..n], 0);
        while (parts.next()) |entry| if (entry.len > 0) pr.print("[{s}]\n", .{entry});
    } else return error.Usage;
}
```

`env -i` starts a program with an empty environment, then adds what you name:

<!-- run: env -i ./zig-out/bin/envdump count -->
```
0 variables
```
<!-- run: env -i A=1 B=2 ./zig-out/bin/envdump raw -->
```
[A=1]
[B=2]
```
<!-- run: FOO=bar ./zig-out/bin/envdump get FOO NOPE -->
```
FOO=bar
NOPE (unset)
```

(The number of variables in your normal shell is machine-specific, so it is not pinned.) Three habits follow. The
environment is **inherited**: a child process gets a copy of its parent's, which is why a secret in an environment variable
reaches every program you start. It is **untrusted input**: a name like `LD_PRELOAD` changes what code is loaded (Book 2, Chapter 16),
and `PATH` changes what runs. And a lookup must compare the *whole name*: `A` must not match `AB=3` (exercise 5).

## 2.9 Linux system interfaces

Linux exposes much of the system as files, because the descriptor interface is universal. `/proc` describes processes
(`/proc/self/status`, `/proc/PID/fd`, `/proc/PID/maps`), `/sys` describes devices and kernel objects, `/dev` holds device nodes.
Operations that do not fit "read bytes, write bytes" go through `ioctl(2)`: a descriptor, a request number and a pointer. `procinfo` uses both:

<!-- run: ./zig-out/bin/procinfo | cat -->
```
Name:	procinfo
Threads:	1
ioctl(TIOCGWINSZ) on stdout: NotTty
```

`Threads: 1` and the program's own name come from `/proc/self/status`. The `ioctl` asked "how big is this terminal?" (`TIOCGWINSZ`)
of standard output, which here is a pipe (`| cat`), and the kernel answered `ENOTTY`, "inappropriate ioctl for device". Run `./zig-out/bin/procinfo`
directly in a terminal and it reports the terminal's width instead. That is the standard way a program decides whether to print
colour or a progress bar.

## 2.10 Man pages and kernel documentation

The authoritative description of an interface is, in order: the man page on your system (`man 2 NAME` for system calls, `man 3`
for the C library, `man 7` for overviews, `man 5` for file formats; `man -k WORD` searches; `man 2 intro` and `man 7 man-pages`
explain the sections), the kernel's own documentation (<https://docs.kernel.org/>), the source of the kernel and of the
library you use, and, for Zig, the language reference and the standard-library source of **0.17.1**: `zig env` prints `lib_dir`, and
`lib/std/os/linux.zig` there is the file this chapter's examples are checked against. Prefer these to a blog post; when two disagree,
write a six-line program and ask the kernel. That is what the documentation exercise below does.

## Guided exercises

Solutions: [`exercises/solutions/ch02/`](../../exercises/solutions/ch02/), checked by `check_ch02.py`.

1. **Numbers.** Find the numbers of `write`, `getpid`, `openat` and `exit_group` in `syscall_64.tbl` (a script is fine) and compare
   them with what `sysnum` printed.
2. **Send, don't share.** Make a child compute `6 * 7` and make the parent print it, using a pipe from `sys.zig`.
3. **One page, three protections.** Map a page read-write, write 7 in it, then `mprotect` it read-only and show that a child's
   write dies with SIGSEGV while the parent can still read 7; then make it read-write again.
4. **The directory matters.** Create a directory containing a file; for directory modes `0700`, `0600`, `0400`, `0100`, `0000`
   predict, then measure, whether the file can be opened for reading.
5. **Whole names only.** Write `envget NAME` that finds `NAME=value` in `/proc/self/environ` without the standard library's map. It
   must say `NAME (unset)` when absent, and must not confuse `A` with `AB`.

## Independent challenge

Write `procfds PID`: print the process's name and how many descriptors it has open, using only `/proc` (the file
`/proc/PID/status` and the directory `/proc/PID/fd`). You will need `getdents64` to list a directory. Test it on a `sleep` that you
start with two extra descriptors open (`sleep 30 3</dev/null 4</dev/null`).

## Documentation exercise

`man 7 pipe` states the capacity of a pipe. Find the sentence. Then verify it: ask the kernel for the capacity with
`fcntl(F_GETPIPE_SZ)`, and also measure it by filling a non-blocking pipe until `write` fails with `EAGAIN`. Do the two numbers
agree with each other and with the manual? Write down which Linux version change the manual mentions.

## Summary

- The kernel is the only way to share resources, and the hardware enforces its boundary: a bad access is a fault, not corruption.
- A system call is a number plus up to six registers; the kernel returns `-errno`, which `sys.zig` converts to Zig errors, once.
- A process owns an address space, a descriptor table, an environment: `fork` copies them, descriptors share open file descriptions.
- Descriptors are numbered from the lowest free slot; `/proc` shows them. Permissions are checked at `open`, on every
  directory on the path as well.
- The manual on your machine is the first authority; an experiment settles disagreements.

## What to carry forward

`sys.zig` (with `pr.zig`) is the first reusable component of this book. Chapter 3 teaches the Zig behind it: allocators, error sets,
comptime and `build.zig`. Chapter 4 shows how to organise components like this one into a project of your own, and Chapter 5
builds processes properly on top of `fork`, `exec` and `wait`.
