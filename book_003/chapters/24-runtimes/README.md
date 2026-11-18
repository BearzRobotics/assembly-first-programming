# Chapter 24 — Runtimes

<!-- diagrams: 8 -->

Every program you have run in this book had something under it that you did not write: the code that ran before `main`, the code that runs when `main` returns, and a set of services the program calls without thinking. That is its **runtime**. In Chapters 1–22 we mostly let somebody else provide it: Zig's start-up code, or glibc's. Chapter 8 loaded programs that had none, and Chapter 9 followed the loader into the C library's. This chapter builds one.

By the end you will have a runtime for static Linux programs of about two hundred lines (`rt.zig`), a green-thread scheduler on top of it, and a small language, a stack machine with a garbage collector, running on both Zig's runtime and ours. Along the way you will find out what is actually necessary, and a few things that are only necessary because you did not know about them.

**Prerequisites.** [Chapter 7](../07-memory-allocators/README.md) (the free-list allocator, which becomes our heap), [Chapter 8](../08-executable-loading/README.md) (what the kernel gives a new process), [Chapter 9](../09-dynamic-linking-and-runtime/README.md) (dynamic linking), [Chapter 5](../05-processes-and-threads/README.md) (kernel threads, for contrast) and [Book 1, Chapter 14](../../../book_001/chapters/14-dynamic-memory/README.md) (memory management).

**By the end of this chapter you can**

- say what a runtime is, and measure what one costs: size, imports, system calls;
- find the arguments, the environment and the auxiliary vector on the stack the kernel builds, and write the entry stub that hands them to a program;
- explain what thread-local storage needs from the runtime, and what happens without it;
- choose and implement a policy for exit handlers, buffered output and panics;
- switch between user-space threads with a small assembly routine, and say what that does and does not give you;
- build a garbage-collected heap, test it against a reference with random programs, and show that the tests catch broken collectors;
- take any program and list what it depends on at run time without running it.

Everything builds with `make`. `zig version` must print:

<!-- expect: zig version => 0.17.1 -->
<!-- run: zig version -->
```console
$ zig version
0.17.1
```

## 24.1 What a runtime is

A program is a function that somebody has to call. Between the kernel and your `main` there is code that puts the process into the state `main` assumes; around `main` there is code that does what a function return cannot (flush output, run cleanup, report the exit status); and under it there is code that the language promises (an allocator, a panic message, threads, a garbage collector).

```text
   +---------------------------------------------------------------+
   |  your program:  main(), the functions it calls                |
   +---------------------------------------------------------------+
   |  the RUNTIME                                                  |
   |    before main : find argv/envp/auxv, set up thread-local     |
   |                  storage, relocate, run constructors          |
   |    services    : buffered output, an allocator, atexit,       |
   |                  panic policy, threads, a collector           |
   |    after main : exit handlers, flush, choose the exit status  |
   +---------------------------------------------------------------+
   |  the kernel:  execve, write, mmap, exit_group, clone ...      |
   +---------------------------------------------------------------+
```

How much of that you get depends on what you link. Here is one program, "print `hello`", on five runtimes: the C library dynamically linked, the C library statically linked, Zig's own start-up code with and without the C library, and our own `rt.zig`:

<!-- expect: ./compare.sh | wc -l => 6 -->
<!-- run: ./compare.sh -->
```console
$ ./compare.sh
program             bytes  syscalls  output
hello_c             14464        36  hello
hello_c_static     735512        18  hello
hello_zig          620136        22  hello
hello_zig_libc     587904        49  hello
hello_rt             6552         3  hello
```

(Sizes are of the stripped files, system calls are counted by `strace`, and both are pinned to this machine's toolchain: gcc 15.2, glibc 2.43, Zig 0.17.1. The system calls include the `execve` that started the program.) <!-- expect: ./compare.sh | grep hello_rt => 6552 -->
<!-- expect: ./compare.sh | grep hello_c_static => 735512 -->
<!-- expect: ./compare.sh | grep -w hello_c => 14464 -->
The same line of output costs 6552 bytes and three system calls on our runtime, and between 14464 bytes (but with the loader and `libc.so.6` behind it) and 735512 bytes on the others. Most of that difference is not waste: Zig's start-up code installs a crash handler and knows how to print a stack trace, and glibc's initializes locale, stdio and a hundred other things this program does not use. A runtime is a bundle of decisions made for the *typical* program. What is it we need for ours?

One thing about this measurement surprised me. The first time `make test` ran it, `hello_zig` made 28 system calls where my shell had shown 25: the test harness's environment was bigger than mine. Zig's start-up code copies the environment into a map before `main`, and the number of calls grows with the environment's size, so `compare.sh` runs everything with an empty environment and `envcost.sh` shows the effect:

<!-- run: ./envcost.sh -->
```console
$ ./envcost.sh
variables   hello_zig    mmap+munmap   hello_rt
0                  22              6          3
200                32             16          3
```

The whole difference is `mmap` and `munmap` pairs. Our runtime does not copy the environment: it leaves `envp` where the kernel put it and searches it on demand (`Process.getenv`), so its three calls are three calls however big the environment is. (I did not trace the extra calls to a function in the standard library; the pattern in the call names is all I measured.)

`rtdeps.sh` answers the question that matters for *dependencies* without running anything: does the program need an interpreter (the dynamic loader of Chapter 9), which libraries, how many functions does it import from them?

<!-- run: ./rtdeps.sh out/cmp/hello_c out/cmp/hello_c_static out/cmp/hello_zig out/cmp/hello_zig_libc out/cmp/hello_rt -->
```console
$ ./rtdeps.sh out/cmp/hello_c out/cmp/hello_c_static out/cmp/hello_zig out/cmp/hello_zig_libc out/cmp/hello_rt
program        type  interpreter  needed                             imports
hello_c        DYN   ld-linux-x86-64.so.2 libc.so.6                          6
hello_c_static EXEC  -            -                                  0
hello_zig      EXEC  -            -                                  0
hello_zig_libc EXEC  ld-linux-x86-64.so.2 libc.so.6 ld-linux-x86-64.so.2     98
hello_rt       EXEC  -            -                                  0
```

<!-- expect: ./rtdeps.sh out/cmp/hello_zig_libc | awk 'END {print $NF}' => 98 -->
`hello_c` is the only one of the C programs with an interpreter and a needed library; `hello_zig` and `hello_zig_libc` are *the same source file*, and the whole difference between "depends on nothing" and "depends on an interpreter, a library and 98 imported functions" is one build option (`link_libc`). That dependency is a runtime decision, and it is made at build time.

## 24.2 What the kernel hands over

The kernel starts a process by building one data structure on the new stack and jumping to the entry point. Everything a runtime needs is in it. The System V x86-64 ABI ([the cached psABI](../../../reference/manuals/vendor/x86-64-psabi-1.0.pdf), section 3.4.1, figure 3.9) draws it like this, lowest address first:

```text
   rsp ->  +----------------------+
           | argc                 |   one eightbyte
           +----------------------+
           | argv[0]  ...  argv[argc-1]   one pointer each
           +----------------------+
           | 0                    |   ends argv
           +----------------------+
           | envp[0] ...          |   one pointer each ("NAME=value")
           +----------------------+
           | 0                    |   ends envp
           +----------------------+
           | auxv: (type, value)  |   two eightbytes each: AT_PHDR, AT_PHNUM, AT_PAGESZ, AT_RANDOM ...
           | ...  (AT_NULL, 0)    |   ends the auxiliary vector
           +----------------------+
           | the strings, and other information (higher addresses)
           +----------------------+
```

Chapter 8 built this structure for a guest; here we *read* one. The psABI also lists the only registers with a defined value at entry: `rsp` (16-byte aligned), `rbp` (unspecified: mark the outermost frame by setting it to zero) and `rdx` (a function to register with `atexit`; the kernel leaves it at 0 for a program it starts directly). Nothing else is defined: no `rdi`, no `rsi`. A C `main(argc, argv)` gets its arguments from somebody who read the stack first, and that somebody is the runtime.

Our entry stub is the only code in the runtime that cannot be Zig, because there is no stack frame yet and no Zig function can be the entry. It makes the three changes the System V calling convention needs, and calls a Zig function with the stack pointer as its argument:

<!-- listing: src/rt.zig:59-73 -->
```zig
pub const start_asm =
    \\ xorl %%ebp, %%ebp
    \\ movq %%rsp, %%rdi
    \\ andq $-16, %%rsp
    \\ callq %[entry:P]
;

/// The C-ABI function that `_start` calls, specialised for the program's `main` and options.
pub fn Entry(comptime main_fn: fn (*const Process) u8, comptime opts: Options) type {
    return struct {
        pub fn entry(sp: [*]usize) callconv(.c) noreturn {
            run(sp, main_fn, opts);
        }
    };
}
```

`xorl %ebp, %ebp` marks the outermost frame (a debugger's unwinder stops there). `movq %rsp, %rdi` passes the address of `argc` as the first argument. `andq $-16, %rsp` makes the alignment the convention requires for a `call` (the psABI promises it already; the instruction costs nothing and the stub would be wrong on a system that did not keep the promise). The function it calls does the real work:

<!-- listing: src/rt.zig:75-102 -->
```zig
fn run(sp: [*]usize, comptime main_fn: fn (*const Process) u8, comptime opts: Options) noreturn {
    @setRuntimeSafety(false); // nothing below may panic: the panic path itself needs the runtime to be ready
    const argc = sp[0];
    const argv: [*][*:0]u8 = @ptrCast(sp + 1);
    const envp: [*:null]?[*:0]u8 = @ptrCast(@alignCast(argv + argc + 1));
    var n: usize = 0;
    while (envp[n] != null) n += 1;
    const auxv: [*]elf.Auxv = @ptrCast(@alignCast(envp + n + 1));
    var at_phdr: usize = 0;
    var at_phnum: usize = 0;
    var i: usize = 0;
    while (auxv[i].a_type != elf.AT.NULL) : (i += 1) {
        switch (auxv[i].a_type) {
            elf.AT.PHDR => at_phdr = auxv[i].a_un.a_val,
            elf.AT.PHNUM => at_phnum = auxv[i].a_un.a_val,
            else => {},
        }
    }
    process = .{ .argc = argc, .argv = argv, .envp = envp, .auxv = auxv, .phdrs = @as([*]elf.ElfN.Phdr, @ptrFromInt(at_phdr))[0..at_phnum] };
    if (opts.tls) linux.tls.initStatic(process.phdrs);
    exit(main_fn(&process));
}

// ---- exit handlers and leaving ---------------------------------------------------------------------------------

var handlers: [8]?*const fn () void = @splat(null);
var nhandlers: usize = 0;

```

It finds `argv` just above `argc`; `envp` after the zero that ends `argv`; the auxiliary vector after the zero that ends `envp`; walks the vector for `AT_PHDR` and `AT_PHNUM` (the program's own program headers: that is how a program finds its own `PT_TLS` segment, section 24.3); sets up thread-local storage if asked; calls `main`; and exits with its result. The `@setRuntimeSafety(false)` is there because the safety checks call the panic handler, and the panic handler needs this very function to have finished.

Here is a program that uses it. It prints what it was given:

<!-- listing: src/hello_rt.zig:1-26 -->
```zig
//! hello_rt: a program that runs on our own runtime (src/rt.zig): no C library, no std start-up code.
const rt = @import("rt");
const std = @import("std");

pub const panic = rt.panic;
pub export fn _start() callconv(.naked) noreturn {
    asm volatile (rt.start_asm
        :
        : [entry] "X" (&rt.Entry(main, .{ .tls = false }).entry),
    );
}

fn bye() void {
    rt.print("exit handler ran\n", .{});
}

fn main(p: *const rt.Process) u8 {
    rt.print("argc = {d}\n", .{p.argc});
    var i: usize = 0;
    while (p.arg(i)) |a| : (i += 1) rt.print("argv[{d}] = {s}\n", .{ i, a });
    rt.print("page size (AT_PAGESZ) = {d}\n", .{p.aux(std.elf.AT.PAGESZ).?});
    rt.print("secure mode (AT_SECURE) = {d}\n", .{p.aux(std.elf.AT.SECURE).?});
    rt.print("HOME is {s}\n", .{if (p.getenv("HOME") != null) "set" else "not set"});
    _ = rt.atexit(&bye);
    return if (p.argc > 1) 3 else 0;
}
```

<!-- expect: env -i out/bin/hello_rt a b | grep -c '^argv' => 3 -->
<!-- run: env -i out/bin/hello_rt a b -->
```console
$ env -i out/bin/hello_rt a b
argc = 3
argv[0] = out/bin/hello_rt
argv[1] = a
argv[2] = b
page size (AT_PAGESZ) = 4096
secure mode (AT_SECURE) = 0
HOME is not set
exit handler ran
```

`argc` counts the program name, which is `argv[0]`. The page size is the auxiliary vector's `AT_PAGESZ` (a value the kernel knows and a program should ask for, not assume), `AT_SECURE` is 0 because this is not a set-user-id program, and `env -i` emptied the environment, so `HOME` is not set. The last line is an exit handler (section 24.5), and the status is 3 because the program returns 3 when it has arguments.

A mistake worth recording, because it cost me a failed build. My first version of the runtime exported `_start` from inside `rt.zig`, from a helper called by the program's root file. The build failed:

<!-- run: mkdir -p out && zig build-exe -O ReleaseSmall -target x86_64-linux-none src/collision.zig -femit-bin=out/collision 2>&1 | grep 'error:' | sed 's#.*error: #error: #' -->
```console
$ mkdir -p out && zig build-exe -O ReleaseSmall -target x86_64-linux-none src/collision.zig -femit-bin=out/collision 2>&1 | grep 'error:' | sed 's#.*error: #error: #'
error: root source file struct 'collision' has no member named 'main'
error: exported symbol collision: _start
```

Zig's own start-up code, `std/start.zig`, exports a `_start` **unless it finds one declared in the program's root file** (it tests whether the root source file has a declaration with that name). Exporting one from somewhere else is not "declaring" it, so the build gets two. That is why every program here begins with `pub export fn _start()` in its *root file*, and a helper in `rt.zig` supplies the assembly string and the function it calls. The practical rule for writing your own runtime on Zig: the root file must declare the entry point.

## 24.3 Thread-local storage needs the runtime

A `threadlocal var` is a variable with one copy per thread. On x86-64 Linux the compiler addresses the main program's thread-locals as a *negative* offset from the **thread pointer**, the base of the FS segment (`fs_base`). The kernel starts a process with `fs_base = 0` and does not build the block the compiler expects: that is the runtime's job (the C library does it before `main`, and so does Zig's start-up code). Nothing in the program says it is needed; the first access finds out.

```text
   what the compiler assumes                      what the kernel gives a new process
   +------------------------------+
   | TLS block (initial values    |  <- thread pointer - 16:        fs_base = 0
   |   copied from PT_TLS)        |     counter = 7                 the thread pointer points at nothing:
   +------------------------------+                                 address (0 - 16) = 0xffff...fff0
   | thread control block (TCB)   |  <- thread pointer (fs_base)   is not mapped
   |   first word: points to self |
   +------------------------------+
```

`rt_tls.zig` is a program with one thread-local variable, built twice from the same source, once with the runtime's TLS set-up and once without:

<!-- listing: src/rt_tls.zig:14-21 -->
```zig
threadlocal var counter: u32 align(16) = 7; // lives in the .tdata segment: its initial value is copied into each thread's TLS block

fn main(_: *const rt.Process) u8 {
    rt.print("counter starts at {d}\n", .{counter});
    counter += 1;
    rt.print("counter is now {d}\n", .{counter});
    return 0;
}
```

<!-- run: zig-out/bin/rt_tls -->
```console
$ zig-out/bin/rt_tls
counter starts at 7
counter is now 8
```

<!-- run: sh -c 'zig-out/bin/rt_tls_off; echo status $?' 2>/dev/null -->
```console
$ sh -c 'zig-out/bin/rt_tls_off; echo status $?' 2>/dev/null
status 139
```

Status 139 is 128 + 11: the shell reports death by `SIGSEGV`. Under gdb the cause is visible (exercise 3): the faulting instruction addresses memory through `%fs:` and `fs_base` is 0. The runtime's set-up is one call, `std.os.linux.tls.initStatic(phdrs)`: it reads the `PT_TLS` program header, builds the block and the control block in a static buffer, copies the initial data in, and sets `fs_base` with `arch_prctl`. It needs the program headers, which is why the runtime parses the auxiliary vector first. (A static PIE program would also have to apply its own relocations before touching a global; ours is not position independent, and the runtime says so rather than pretending.)

Two details came out of running this, not out of reading. The first build of `rt_tls` stopped with `runtime panic: incorrect alignment`: the program's only thread-local was a `u32`, `PT_TLS` therefore has alignment 4, and Zig 0.17.1's `initStatic` placed the 8-byte-aligned thread control block at offset 4 of the area. Declaring the variable `align(16)` (as in the listing) makes the segment's alignment 16 and fixes it; real programs rarely notice because Zig's own library has larger thread-locals. And the `ReleaseSafe` build noticed a misalignment that a build without safety checks would have run happily on an x86 processor, which tolerates unaligned accesses.

## 24.4 Leaving: exit handlers, buffered output, and the exit status

A function return is not enough to end a process. Three things have to happen, in a fixed order, and the order is a design decision:

```text
   main returns code
        |
        v
   1. exit handlers   (atexit: last registered runs first, like destructors)
        |
        v
   2. flush the output buffer      (the handlers may have written to it)
        |
        v
   3. exit_group(code)             (the only way out: one call ends every thread)
```

<!-- listing: src/rt.zig:104-118 -->
```zig
pub fn atexit(f: *const fn () void) bool {
    if (nhandlers == handlers.len) return false;
    handlers[nhandlers] = f;
    nhandlers += 1;
    return true;
}

/// Normal termination: exit handlers (last in, first out), then the output buffer, then the kernel.
pub fn exit(code: u8) noreturn {
    while (nhandlers > 0) {
        nhandlers -= 1;
        handlers[nhandlers].?();
    }
    flush();
    linux.exit_group(code);
```

Output is buffered by the runtime (256 bytes here): `rt.put` collects bytes and `rt.flush` writes them. That is why `hello_rt` made *one* `write` call for all its lines, and why `rt.exit` flushes *after* the handlers: a handler's last message must not be lost. The exercise 4 program registers three handlers and shows the order. If the output were not flushed before `exit_group`, the lines would simply vanish: the kernel does not know the buffer exists.

## 24.5 Error handling: the runtime's policy

When a Zig program breaks one of its own rules in a safe build (an index out of bounds, an integer overflow, `unreachable`, an explicit `@panic`), the compiler's check calls the program's **panic handler**. The runtime decides what that means. Ours is six lines:

<!-- listing: src/rt.zig:172-180 -->
```zig
pub fn panicHandler(msg: []const u8, _: ?usize) noreturn {
    write(2, "runtime panic: ");
    write(2, msg);
    write(2, "\n");
    linux.exit_group(101);
}

/// Put `pub const panic = rt.panic;` in the root file: Zig's safety checks (bounds, overflow, unreachable, @panic) then call panicHandler.
pub const panic = std.debug.FullPanic(panicHandler);
```

It says what happened, skips the exit handlers (the program's state is no longer trusted: running arbitrary cleanup code on a corrupted heap is how a crash becomes a security hole) and exits with 101. A program opts in with `pub const panic = rt.panic;` in its root file. `rt_panic NAME` triggers each rule in turn:

<!-- run[101]: zig-out/bin/rt_panic explicit 2>&1 -->
```console
$ zig-out/bin/rt_panic explicit 2>&1
runtime panic: the program gave up
```

<!-- run[101]: zig-out/bin/rt_panic index 2>&1 -->
```console
$ zig-out/bin/rt_panic index 2>&1
runtime panic: index out of bounds: index 3, len 3
```

<!-- run[101]: zig-out/bin/rt_panic overflow 2>&1 -->
```console
$ zig-out/bin/rt_panic overflow 2>&1
runtime panic: integer overflow
```

<!-- run[101]: zig-out/bin/rt_panic unreachable 2>&1 -->
```console
$ zig-out/bin/rt_panic unreachable 2>&1
runtime panic: reached unreachable code
```

All four ended in the same function: the safety checks are the compiler's, the *meaning* is the runtime's. Zig's own start-up code makes a different choice. The same broken promise, `@panic("the program gave up")`, on `std/start.zig` and the default panic handler:

<!-- run: sh -c 'zig-out/bin/panic_std 2>/dev/null; echo status $?' 2>/dev/null -->
```console
$ sh -c 'zig-out/bin/panic_std 2>/dev/null; echo status $?' 2>/dev/null
status 134
```

Status 134 is 128 + 6, `SIGABRT`: the default handler prints a message and a stack trace to standard error and then *aborts*, so that the shell (and a supervisor like Chapter 15's `zsup`) can tell a crash from an error exit, and a core dump is produced if the system allows. Ours exits with a plain 101, which a supervisor cannot tell from "the program chose that status". Neither is wrong; each is a policy. Two more languages give two more answers to the same question. Rust ends the process with status 101 after a panic in the main thread (the number is where ours comes from), and C has no panic at all: `abort()` raises `SIGABRT`, as does a failed `assert`.

<!-- run: sh -c 'out/panic_rs 2>/dev/null; echo status $?' 2>/dev/null -->
```console
$ sh -c 'out/panic_rs 2>/dev/null; echo status $?' 2>/dev/null
status 101
```

<!-- run: sh -c 'out/panic_c; echo status $?' 2>/dev/null -->
```console
$ sh -c 'out/panic_c; echo status $?' 2>/dev/null
status 134
```

## 24.6 Memory management: the heap is a runtime service

Our runtime has an allocator, because the virtual machine of section 24.8 needs one, and it is [Chapter 7](../07-memory-allocators/README.md)'s free list over a static buffer, imported by path (`freelist.zig`), not rewritten:

<!-- listing: src/rt.zig:160-167 -->
```zig
/// The runtime's allocator: Chapter 7's boundary-tag free list over a static 1 MiB region (the program's .bss).
pub fn heap() std.mem.Allocator {
    if (!heap_ready) {
        heap_list = FreeList.init(&heap_bytes, .first_fit);
        heap_ready = true;
    }
    return heap_list.allocator();
}
```

One mebibyte of the program's `.bss`: no `brk`, no `mmap`, and no system call at all to allocate. The price is the limit. The program is 6 KB of code and a megabyte of address space the kernel maps lazily, so what it costs is nothing until it is used:

```text
   the program's address space (hello_rt)

   0x400000   +-----------------+
              | headers, .text  |  a few kilobytes of code and read-only data
              +-----------------+
              | .data           |
              | .bss  (1 MiB)   |  <- heap_bytes: the free list's buffer; zero-filled by the kernel when first touched
              +-----------------+
              |   (unmapped)    |
   rsp ->     | the stack       |  8 MiB by default (Chapter 6)
```

A heap that cannot grow is a decision with consequences, and the next sections will run into one.

## 24.7 Thread support: green threads

The kernel's threads (Chapter 5) cost a system call each, a kernel stack and a trip through the scheduler every time they switch. A **green thread** (also called a coroutine, fiber or user-space thread) is the opposite deal: the runtime keeps its own stacks and switches between them with a function call. The kernel sees one thread. The scheduler is cooperative: a thread runs until it calls `yield`.

The switch itself cannot be written in Zig, because Zig cannot say "return, but on a different stack". It is 15 instructions, and the reason it is only 15 is the calling convention of [Chapter 23](../23-system-libraries-apis-and-abis/README.md): a function may destroy `rax`, `rcx`, `rdx`, `rsi`, `rdi`, `r8`–`r11` and the vector registers, so the caller already expects them to be gone. Only `rbx`, `rbp`, `r12`–`r15` and the stack pointer must survive a call, and those are what the switch saves.

<!-- listing: src/green.zig:26-48 -->
```zig
comptime {
    asm (
        \\ .text
        \\ .globl green_switch
        \\ .type green_switch, @function
        \\ green_switch:
        \\ pushq %rbp
        \\ pushq %rbx
        \\ pushq %r12
        \\ pushq %r13
        \\ pushq %r14
        \\ pushq %r15
        \\ movq %rsp, (%rdi)
        \\ movq %rsi, %rsp
        \\ popq %r15
        \\ popq %r14
        \\ popq %r13
        \\ popq %r12
        \\ popq %rbx
        \\ popq %rbp
        \\ retq
        \\ .size green_switch, .-green_switch
    );
```

(It is *module-level* assembly, with a symbol `green_switch` that Zig declares `extern`: a `callconv(.naked)` function cannot be called from Zig code, which I found by trying. Inside a module-level `asm` the register names are written with one `%`; inside a function's `asm` operand template they need two, `%%rbp`. Both are in this chapter's code.)

```text
   green_switch(&A.sp, B.sp)  called by A                      what happens, in order
   +--------------------+        +--------------------+
   | A's stack          |        | B's stack          |     1. push rbp rbx r12 r13 r14 r15 on A's stack
   |   ... A's frames   |        |   ... B's frames   |     2. store rsp in A.sp (so A can be resumed)
   |   return into A    |        |   six saved regs   |     3. load rsp from B.sp (the processor is now on B's stack)
   |   six saved regs   | <- A.sp|   return into B    |     4. pop the six registers B had saved
   +--------------------+        +--------------------+     5. ret: continue B where it called green_switch
```

A new thread has never run, so there is nothing for `green_switch` to restore. `spawn` builds the frame the switch *would have saved*, so that the first switch into the thread "returns" into its entry function:

<!-- listing: src/green.zig:59-75 -->
```zig
pub fn spawn(entry: *const fn (usize) void, arg: usize) !usize {
    const id = for (threads[1..], 1..) |t, i| {
        if (t.state == .free or t.state == .done) break i;
    } else return error.TooManyThreads;
    const top = @intFromPtr(&stacks[id]) + stack_size; // 16-byte aligned
    const frame: [*]usize = @ptrFromInt(top - 8 * 8);
    frame[0] = 0; // r15
    frame[1] = 0; // r14
    frame[2] = 0; // r13
    frame[3] = 0; // r12
    frame[4] = 0; // rbx
    frame[5] = 0; // rbp
    frame[6] = @intFromPtr(&trampoline); // the return address green_switch will use
    frame[7] = 0; // a fake return address for trampoline itself: rsp is 8 mod 16 on entry, as after a call
    threads[id] = .{ .sp = @intFromPtr(frame), .state = .ready, .entry = entry, .arg = arg };
    return id;
}
```

```text
   the stack of a new green thread (high addresses at the top; top = start of stacks[id] + 16 KiB)

   top      +----------------------+
   top - 8  | 0                    |  a fake return address for trampoline: rsp is 8 mod 16 on entry, as after a call
   top - 16 | &trampoline          |  green_switch's ret pops this and jumps to it
   top - 24 | rbp = 0              |
   top - 32 | rbx = 0              |
   top - 40 | r12 = 0              |    the six registers green_switch will pop
   top - 48 | r13 = 0              |
   top - 56 | r14 = 0              |
   top - 64 | r15 = 0              |  <- saved sp: what spawn stores, what the first switch loads into rsp
   ...      |  (the rest of the 16 KiB is the thread's stack, growing down)
```

`yield` picks the next ready thread round robin and switches. `green_demo` runs three workers that print a line and yield, three times each:

<!-- run: zig-out/bin/green_demo -->
```console
$ zig-out/bin/green_demo
thread 1 (arg 10) step 1
thread 2 (arg 20) step 1
thread 3 (arg 30) step 1
thread 1 (arg 10) step 2
thread 2 (arg 20) step 2
thread 3 (arg 30) step 2
thread 1 (arg 10) step 3
thread 2 (arg 20) step 3
thread 3 (arg 30) step 3
all threads finished
```

The output interleaves exactly as round robin says it must. The runtime's cost shows in the system-call census:

<!-- expect: ../01-what-is-systems-programming/trace.sh names zig-out/bin/green_demo | sort | uniq -c | wc -l => 3 -->
<!-- run: ../01-what-is-systems-programming/trace.sh names zig-out/bin/green_demo | sort | uniq -c -->
```console
$ ../01-what-is-systems-programming/trace.sh names zig-out/bin/green_demo | sort | uniq -c
      1 execve
      1 exit_group
     10 write
```

One `execve`, one `exit_group`, ten `write`s (nine lines of workers and the last line): **no thread-related system call at all**. Every one of the switches between the workers happened without the kernel being asked. The second demo shows blocking: a producer and a consumer share a one-slot mailbox, and "blocking" is a loop that yields:

<!-- run: zig-out/bin/green_demo pipe -->
```console
$ zig-out/bin/green_demo pipe
producer put 100
consumer took 100
producer put 200
consumer took 200
producer put 300
consumer took 300
```

What this does not give you, reasoned and not measured here: a green thread that calls a *blocking system call* (`read` on a socket, `nanosleep`) blocks the one kernel thread, and with it every other green thread; real runtimes avoid that by making all I/O non-blocking and switching to another green thread while the kernel works (Chapter 13's `epoll` loop is the other half of such a runtime). And nothing here uses more than one processor. Each stack is 16 KiB with no guard page: a thread that recurses deeply runs off the end of its array into the next thread's stack, silently. Exercise 5 makes the threads unequal; the guard page is the usual challenge to add (Chapter 6 has the `mprotect` for it).

## 24.8 A language runtime: a garbage-collected virtual machine

A *language* runtime is what a language promises beyond what the processor does. Languages with automatic memory management promise that you never free anything: the **garbage collector** finds the memory nobody can reach any more and gives it back. We build the smallest one that is real.

The machine ("mu") has integers and pairs (cons cells), a stack for operands and sixteen local slots, and a dozen instructions: `push N`, `cons` (pop two values, push a pair), `car`, `cdr`, `add`, `sub`, `dup`, `drop`, `swap`, `isobj` (is it a pair?), `load N`, `store N`, `jmp`/`jmpz LABEL`, `print`, `gc` (collect now) and `halt`. An example program, in `programs/sum.mu`, builds the list 5, 4, 3, 2, 1 and adds it up:

<!-- expect: out/bin/mu programs/sum.mu => 15 -->
<!-- run: out/bin/mu programs/sum.mu -->
```console
$ out/bin/mu programs/sum.mu
15
```

Every pair the program creates is an object on the machine's heap:

<!-- listing: src/vm.zig:11-19 -->
```zig
pub const Obj = struct {
    next: ?*Obj, // the list of all objects: how the sweep finds them
    marked: bool = false,
    dead: bool = false, // only with keep_dead: a collected object that is kept so that a later use can be DETECTED
    car: Value,
    cdr: Value,
};

pub const Value = union(enum) { int: i64, obj: *Obj };
```

`next` threads *every* object into one list: that is how the sweep finds them without a separate table. A collector with this shape is **mark and sweep** (McCarthy, 1960):

```text
   roots                       the heap: one list of every object, reachable or not
   +-------------------+        objects --> [A]-->[B]-->[C]-->[D]-->[E]-->[F]--> null
   | operand stack     |
   |   ... pair B  --------->  B -> C -> (an int)
   | locals            |       A -> B               (A was dropped: nothing in the roots points at A)
   |   local 0: pair D --------->  D
   +-------------------+       E, F: unreachable

   1. MARK   from each root, follow car and cdr, set the mark bit:      B*  C*  D*
   2. SWEEP  walk the list of all objects; free the unmarked, clear the marks:
             A, E, F freed;   B, C, D stay.
```

<!-- listing: src/vm.zig:68-104 -->
```zig
    fn markValue(self: *Vm, v: Value) Error!void {
        if (v == .obj) try self.gray.append(self.gpa, v.obj);
        // an explicit work list instead of recursion: a list of a million pairs must not need a million stack frames
        while (self.gray.pop()) |o| {
            if (o.dead) return error.UseAfterCollect;
            if (o.marked) continue;
            o.marked = true;
            if (o.car == .obj) try self.gray.append(self.gpa, o.car.obj);
            if (o.cdr == .obj) try self.gray.append(self.gpa, o.cdr.obj);
        }
    }

    pub fn collect(self: *Vm) Error!void {
        self.stats.collections += 1;
        // 1. mark: everything reachable from the roots
        for (self.stack[0..self.sp]) |v| try self.markValue(v);
        if (self.opts.bug != .skip_locals) {
            for (self.locals) |v| try self.markValue(v);
        }
        // 2. sweep: walk the list of all objects; free the unmarked, clear the marks of the rest
        var link: *?*Obj = &self.objects;
        while (link.*) |o| {
            if (o.marked) {
                o.marked = false;
                link = &o.next;
            } else {
                link.* = o.next;
                self.live -= 1;
                self.stats.freed += 1;
                if (self.opts.keep_dead) {
                    o.dead = true;
                    try self.graveyard.append(self.gpa, o);
                } else self.gpa.destroy(o);
            }
        }
        self.threshold = @max(self.opts.min_threshold, self.live * 2);
    }
```

The marking uses an explicit work list instead of recursion, because a list of a million pairs must not need a million stack frames. And there is a detail in the most-read function of the machine that decides whether the collector is *correct*:

<!-- listing: src/vm.zig:162-177 -->
```zig
                .cons => {
                    if (self.sp < 2) return error.StackUnderflow;
                    if (self.opts.bug == .pop_early) {
                        // the classic mistake: take the operands off the stack, THEN allocate. If the allocation collects, nothing
                        // reaches them any more.
                        const cdr = try self.pop();
                        const car = try self.pop();
                        const o = try self.newObj(car, cdr);
                        try self.push(.{ .obj = o });
                    } else {
                        // the operands stay on the stack (they are roots) until the new pair exists
                        const o = try self.newObj(self.stack[self.sp - 2], self.stack[self.sp - 1]);
                        self.sp -= 2;
                        try self.push(.{ .obj = o });
                    }
                },
```

`cons` needs two values and a place to put the new pair, and allocating the pair may start a collection. If the operands were *popped* first, the only things pointing at them would be two local variables of the interpreter, which the collector cannot see: a collection triggered by that very allocation would free a pair that the new pair is about to reference. So the operands stay on the stack, where they are roots, until the new pair exists. The same care applies to every allocation in a runtime: **a value that only a machine register or a C-style local variable holds is invisible to the collector.** Real runtimes call this "rooting", and most real-world collector bugs are a missing root.

The machine runs on two runtimes. Here is the same program on Zig's start-up code (`mu`) and on ours (`mu_rt`), with the statistics, using a collection threshold of 100 live objects:

<!-- run: out/bin/mu --gc-threshold 100 --stats programs/garbage.mu -->
```console
$ out/bin/mu --gc-threshold 100 --stats programs/garbage.mu
200
collections 99, allocated 10000, freed 9900, peak live 100
```

<!-- run: out/bin/mu_rt --gc-threshold 100 --stats programs/garbage.mu -->
```console
$ out/bin/mu_rt --gc-threshold 100 --stats programs/garbage.mu
200
collections 99, allocated 10000, freed 9900, peak live 100
```

<!-- expect: out/bin/mu --gc-threshold 100 --stats programs/garbage.mu | tail -1 => collections 99, allocated 10000, freed 9900, peak live 100 -->
10000 pairs were allocated (200 rounds of 50); the machine never had more than 100 alive, and 99 collections returned 9900 of them. Identical output on the two runtimes: the machine does not know which one it runs on, it asks for an `Allocator`.

And then the heap of section 24.6 shows its limit. `programs/big.mu` allocates 150000 pairs in all. With the default threshold, which collects when 1024 objects are alive, it fits on both:

<!-- run: out/bin/mu_rt --stats programs/big.mu -->
```console
$ out/bin/mu_rt --stats programs/big.mu
300
collections 149, allocated 150000, freed 149000, peak live 1024
```

but a threshold so high that the collector never runs asks the runtime's 1 MiB heap for what it does not have:

<!-- run[1]: out/bin/mu_rt --gc-threshold 1000000 --stats programs/big.mu -->
```console
$ out/bin/mu_rt --gc-threshold 1000000 --stats programs/big.mu
collections 0, allocated 16376, freed 0, peak live 16376
error: OutOfMemory
```

<!-- run: out/bin/mu --gc-threshold 1000000 --stats programs/big.mu -->
```console
$ out/bin/mu --gc-threshold 1000000 --stats programs/big.mu
300
collections 0, allocated 150000, freed 0, peak live 150000
```

The same collector, never run, on a heap that can grow (`mu`, whose allocator takes memory from the kernel as needed) simply keeps all 150000 pairs. On the fixed heap it stops after 16376 pairs with `OutOfMemory`: 64 bytes each (48 for the object and 16 for the allocator's header) times 16376 is about the whole megabyte.
<!-- expect: out/bin/mu_rt --gc-threshold 1000000 --stats programs/big.mu | grep -c 16376 => 1 --> **A garbage collector is how a program with a fixed heap keeps going.**

## 24.9 Testing a collector

A collector that frees too little only wastes memory. One that frees too much *corrupts* the program, and does it some time later and somewhere else. That kind of bug needs a test that does not depend on knowing where the bug is. The machine has seven unit tests (`zig build test`), and the stronger test is differential: random programs through the Zig machine with a tiny threshold (so that it collects all the time) and through `mu_ref.py`, a reference interpreter in Python that has **no collector** (Python's own does the job):

<!-- run: python3 fuzz_mu.py 200 -->
```console
$ python3 fuzz_mu.py 200
200 programs, 0 differ from the reference
```

<!-- run: python3 fuzz_mu.py 200 --rt -->
```console
$ python3 fuzz_mu.py 200 --rt
200 programs, 0 differ from the reference
```

200 random programs agree with the reference, on Zig's runtime and on ours. `mu_gen.py` builds programs that allocate heavily, keep some pairs in local slots, overwrite them (so they become garbage), and finish by printing every integer reachable from the locals and the stack, so a pair that was wrongly freed cannot hide. The machine has a debugging mode, `--keep-dead`, in which a collected object is not returned to the allocator but marked dead, and any later use of it is an error (`UseAfterCollect`): without it a use after free usually still *works*, which is the worst thing it could do for a test.

Can the test catch a broken collector? That is not a question to answer by assuming. The machine has two deliberately broken variants, selected with `--bug`: `skip_locals` (the mark phase forgets the local slots) and `pop_early` (the mistake from section 24.8, popping the operands before allocating):

<!-- run: python3 fuzz_mu.py 200 --bug skip_locals -->
```console
$ python3 fuzz_mu.py 200 --bug skip_locals
200 programs, 146 differ from the reference (collector with bug skip_locals)
```

<!-- run: python3 fuzz_mu.py 200 --bug pop_early -->
```console
$ python3 fuzz_mu.py 200 --bug pop_early
200 programs, 148 differ from the reference (collector with bug pop_early)
```

(With `--bug`, `fuzz_mu.py` exits with 0 only if the comparison *found* differences: these two runs must find some, or `make test` fails.) Both are caught, by most of the programs. A test that has never been seen to fail tells you nothing; this one has failed twice, on purpose.

## 24.10 What does a program depend on?

Last, the question the chapter began with, asked of any program: what does it need from its runtime? You can answer without running it:

```text
   readelf -d     NEEDED libraries, RUNPATH       readelf -l     INTERP: is there a dynamic loader?
   nm -D --undefined-only    the imports          readelf -h     Type: EXEC (static) or DYN (PIE / shared)
   strace -c                  what it actually does (this one runs it)
```

`rtdeps.sh` of section 24.1 is exactly that. Run it on a program you did not write, such as a system utility, and on a Zig program built with and without `link_libc`: the difference in the "imports" column is the C runtime's size. A **static** runtime (everything inside the file: `hello_zig`, `hello_c_static`, `hello_rt`) is larger per program and has no external dependency: nothing to be missing, nothing to be replaced, nothing to be patched without a rebuild. A **dynamic** runtime (the C library as a shared object, `hello_c`) is smaller per program and shared in memory, and every program on the machine is exposed to the version of the library that happens to be installed, which is exactly what Chapter 23's ABI discipline is for.

## 24.11 Milestone: a runtime and a collector

The deliverables are `rt.zig` (entry stub, auxiliary vector, TLS, exit handlers, buffered output, heap, panic policy), `green.zig` (a scheduler on top of it) and `vm.zig` (a collected heap behind a small instruction set), each tested. `make test` runs the unit tests of the machine, 200 random programs through it on both runtimes, the same programs through both broken collectors (which must be caught), the solutions checker, and then checks every listing and every output in this chapter against the real programs.

## 24.12 Guided exercises

Each has a solution in `book_003/exercises/solutions/ch24/` (try it first).

1. **Dependencies.** Run `rtdeps.sh` and `trace.sh names` on the five hello programs. Which have an interpreter? Which call `openat` before `main`, and why? Which is the only one with exactly three system calls?
2. **A program on our runtime.** Write `revecho` for `rt.zig`: print the arguments in reverse order, one per line, and exit with a status equal to `argc`. Build it without `build.zig` (the command is in the checker).
3. **No thread pointer.** Run `rt_tls_off` under gdb. Which instruction faults, and what is `fs_base`? Then confirm that `rt_tls` has a non-zero `fs_base` when it exits.
4. **Exit handlers.** Register three handlers in a program of your own and predict the output order. Then show with `rt_panic` that a panic skips the handlers and that `rt.exit(42)` does not.
5. **Unequal threads.** Spawn three green threads that need 1, 3 and 2 steps. Predict the output of the round robin before you run it, then compare with a model of your own.
6. **The collector on a real task.** Write a `mu` program that builds the list 1 2 3 4 5, reverses it into a new list and prints it. Run it on both runtimes with a threshold of 3 and `--keep-dead`, and check the output against `mu_ref.py`.

## 24.13 Independent challenge

Add an instruction to the machine: `len` pops a list and pushes the number of pairs in it. It must not allocate (why does that matter for rooting?), it must treat a dead object like `car` does, and it needs a unit test. Then extend `mu_gen.py` and `mu_ref.py` so that the random programs use it, and show that the differential test still passes and that both broken collectors are still caught.

## 24.14 Documentation exercise

Find the "Initial Process Stack" figure in the psABI (section 3.4.1, `reference/manuals/vendor/x86-64-psabi-1.0.pdf`) and the list of registers with a defined value at process entry. Verify with gdb, stopped at `_start` of `hello_rt` started with two arguments, that `rsp` is 16-byte aligned, that the word at `rsp` is `argc`, and that `rdx` is zero. What does the psABI say `rdx` is for, and why is it zero here?

## 24.15 Summary

- A runtime is the code before `main`, around it, and underneath it. It is a bundle of decisions made for a typical program, and you can measure it: size, imports, system calls.
- The kernel hands over `argc`, `argv`, `envp` and the auxiliary vector on the stack and nothing else; the entry stub is the one piece that cannot be written in Zig. In Zig the root file must declare `_start`.
- Thread-local storage, exit handlers, buffered output and the panic policy are runtime decisions: a `threadlocal` crashes without a thread pointer, output vanishes without a flush, and a panic can exit, abort or unwind.
- A green-thread switch is 15 instructions because the calling convention lets it save only six registers; it costs no system call, and it cannot hide a blocking one.
- A garbage collector needs its roots: a value that only an interpreter local holds is invisible, and the classic bugs are missing roots. A test must be shown to fail: the differential test catches both broken collectors.
- `readelf`, `nm` and `strace` tell you what a program depends on; the static and dynamic choices trade size against exposure.

## 24.16 What to carry forward

Chapter 25 builds the other thing that decides what runs: a small compiler, whose output needs exactly the runtime you just wrote (an entry stub, an exit, a panic policy). Chapter 26 looks at what happens when a program in a runtime is *attacked*, which is where the `rdx`, auxiliary-vector and panic decisions of this chapter start to matter. And Project 6 asks you to ship a reusable component: use Chapter 23's ABI discipline and this chapter's habit of measuring what you depend on.
