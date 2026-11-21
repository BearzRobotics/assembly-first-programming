# Chapter 4 — Building the Development Workshop

<!-- diagrams: 4 -->

Chapters 1 to 3 gave you the ideas and the language. This chapter sets up the place where you will build everything else:
the pinned Zig, a project layout for components you will reuse, a debugger that works on Zig programs (and an honest account of
where it does not), the tools that take an executable apart, QEMU as a test machine, and the habit of keeping documentation that is checked.
Nothing here is decoration. Every later chapter uses `zig build test`, `qemu-test.sh`, `strace` and a debugger, and the
Part IV chapters (boot, interrupts, hardware) cannot be done without QEMU.

**Prerequisites.** [Chapter 3](../03-zig-for-systems-programming/README.md) (Zig and `build.zig`),
[Chapter 2](../02-understanding-the-operating-system-interface/README.md) (`sys.zig`); from Book 1, [debugging](../../../book_001/chapters/22-debugging/README.md)
and the [boot sector chapter](../../../book_001/chapters/27-bios/README.md).

**By the end of this chapter you can** install and verify the pinned Zig; create a project from a template that has a library, tests,
documentation and a format check; debug a Zig program with GDB and LLDB and know what each can and cannot show; take an executable apart
with the binutils; boot an image in QEMU from a script and make the *guest* report pass or fail; and keep a component's documentation under test.

## 4.1 The workshop, in one command

`check_workshop.sh` lists the tools of this book with their versions. *Required* tools decide the exit status; *needed later* tools are
reported but never fail the check (the chapters that use them say so). Here are its first and last lines; the middle is your machine's
versions, which this book does not pin:

<!-- run: ./check_workshop.sh | head -2 -->
```
Zig (pinned: 0.17.1)
  ok       zig                  0.17.1
```
<!-- run: ./check_workshop.sh | tail -1 -->
```
workshop: complete for Chapter 4
```

When something is missing the script says so by name, and its exit status is 1. With an empty `PATH` nothing is found:

<!-- run: PATH=/nonexistent /usr/bin/bash ./check_workshop.sh | grep -E 'MISSING +(zig|gdb)' -->
```
  MISSING  zig                  (required)
  MISSING  gdb                  (required)
```

Install what is missing with your system's package manager (Book 1's Appendix A lists the Ubuntu packages; on Ubuntu or WSL the needed-later group is
`mtools dosfstools iproute2 iputils-ping qemu-system-arm`). On the machine this book was written on `mcopy` (mtools) and
`qemu-system-arm` were missing when I ran the check; they are first needed in Chapters 10 and 20 respectively.

## 4.2 Installing the pinned Zig

The book is written for one release, **0.17.1**, and `check_workshop.sh` refuses a different version, because a program in this book may not compile on
another one (Chapter 3, section 3.12). Download the release tarball from the official index, verify it, unpack it, and put it on your `PATH`:

```
   https://ziglang.org/download/0.17.1/zig-x86_64-linux-0.17.1.tar.xz
   sha256  3581863e3cbcfd0fce0efc682ce7e9e93da96668a977791d356a26d2a7e9b17a      (from https://ziglang.org/download/index.json)
   $ sha256sum zig-x86_64-linux-0.17.1.tar.xz       # must print the line above
   $ tar xf zig-x86_64-linux-0.17.1.tar.xz && export PATH=$PWD/zig-x86_64-linux-0.17.1:$PATH
```

I downloaded the tarball while writing this chapter and its checksum matches the value in the official index. (The official release is also signed with
`minisign`; the public key is on the download page. I did not verify the signature, because `minisign` is not part of the workshop.) A version manager such as `zvm`
(which this machine uses) installs and switches releases for you; either way, `zig version` must print:

<!-- run: zig version -->
```
0.17.1
```

A project can record the version it needs: `zig init` writes a package file with `.minimum_zig_version`, and the next section shows what else it creates.

## 4.3 Zig's build system as a project layout

`zig init` creates a minimal project. This is what it writes in 0.17.1:

<!-- run: d=$(mktemp -d) && (cd $d && zig init >/dev/null 2>&1; find . -type f -not -path './.zig-cache/*' | sort); rm -r $d -->
```
./build.zig
./build.zig.zon
./src/main.zig
./src/root.zig
```

That is enough for a program, but a systems project keeps its reusable parts apart from its entry point and wires a few extra steps. The chapter's
template does that, and `newproject.sh NAME` copies it:

<!-- run: d=$(mktemp -d) && ./newproject.sh demo $d/demo >/dev/null && (cd $d/demo && find . -type f | sort); rm -r $d -->
```
./build.zig
./docs/README.md
./src/lib/args.zig
./src/lib/sys.zig
./src/lib.zig
./src/main.zig
```

```text
   +-------------------------------+        +----------------------------------------------+
   | build.zig                     |        | src/lib.zig  (module "lib")                  |
   |  lib_mod ---------------------+------> |   sys.zig   Chapter 2's system-call layer    |
   |  exe_mod (imports lib by name)|        |   args.zig  the command line as a slice      |
   |  steps: run  test  docs  fmt  |        +----------------------------------------------+
   +-------------------------------+        src/main.zig = thin executable;  docs/README.md = documentation template
```

The shape to keep: **a library module that other projects can import, a thin executable on top, tests in the same files as the code, and four
steps that every project in this book has.**

<!-- run: d=$(mktemp -d) && ./newproject.sh demo $d/demo >/dev/null && (cd $d/demo && zig build -l); rm -r $d -->
```
  install (default)            Copy build artifacts to prefix path
  uninstall                    Remove build artifacts from prefix path
  run                          Run the program (arguments after --)
  test                         Run the unit tests
  docs                         Generate API documentation into zig-out/docs
  fmt                          Check that the source is formatted (zig fmt --check)
```

The `fmt` step runs `zig fmt --check`; when I first built the template it failed, because I had pasted Chapter 2's `sys.zig` in unformatted. The standard formatter is
part of the language's tooling, and a check that fails in CI is a better reviewer than a person. The `docs` step produces browsable API documentation from the `///` comments (section 4.8).

## 4.4 Debugging Zig programs: GDB and LLDB

A Debug build carries DWARF debugging information, so both debuggers can work with it, but neither understands Zig fully. `bug.zig` has a bug to find: `average` should
print 25 for 10, 20, 30 and 40.

<!-- listing: src/bug.zig:1-13 -->
```zig
// 4.4: a program with a bug to find with a debugger. average() is supposed to print 25 for 10, 20, 30, 40.
const pr = @import("pr.zig");

fn average(values: []const u32) u32 {
    var total: u32 = 0;
    for (values) |v| total += v;
    return total / @as(u32, @intCast(values.len + 1)); // the bug is on this line
}

pub fn main() void {
    const data = [_]u32{ 10, 20, 30, 40 };
    pr.print("average = {d}\n", .{average(&data)});
}
```

<!-- run: ./zig-out/bin/bug -->
```
average = 20
```

**GDB 17.1** knows the function names (`bug.average`) and can read registers and memory and report a function's return value, but it does not match Zig's source lines:

<!-- expect: gdb -q -batch -ex 'set debuginfod enabled off' -ex 'info line bug.zig:7' zig-out/bin/bug 2>&1 | grep -c 'contains no code' => 1 -->

It says line 7 of `bug.zig` "contains no code", although line 7 is where the division is. So I break on the function's first instruction (`break *'bug.average'`, quoted because the name contains a dot) and
read the arguments the way Book 1 and Book 2 taught, from the registers. The session is the script `session.gdb`:

<!-- listing: session.gdb:5-10 -->
```
break *'bug.average'
run
printf "slice length (rdx) = %d\n", $rdx
printf "slice items (rax)  = %d %d %d %d\n", ((int*)$rax)[0], ((int*)$rax)[1], ((int*)$rax)[2], ((int*)$rax)[3]
finish
printf "returned (rax)     = %d\n", $rax
```

<!-- run: ./dbg.sh gdb -->
```
slice length (rdx) = 4
slice items (rax)  = 10 20 30 40
Value returned is $1 = 20
returned (rax)     = 20
```

The slice `values` arrived with length 4 in `rdx` and its pointer in `rax`, the items are right, and the function returned 20. With a total of 100 that means a divisor of 5: one more than the length. That is the bug. (Notice *which registers*: not the
System V convention that Book 1 taught, where a slice would be in `rdi` and `rsi`.) Zig's own functions use an **unspecified calling convention**; only `extern` and `callconv(.c)` functions use the C ABI, as in Chapter 3. Here are the first instructions of `average`:

<!-- run: objdump -d --no-show-raw-insn -M intel --disassemble='bug.average' zig-out/bin/bug | sed -n '7,11p' | cut -f2- -->
```
00000000011e5220 <bug.average>:
push   rbp
mov    rbp,rsp
sub    rsp,0x70
mov    QWORD PTR [rsp],rax
```

`rax` and `rdx` are stored to the stack first: the slice. (This is from the Debug build; an optimized build changes it, and a different Zig release may change it again. When you reverse-engineer a Zig program, Book 2's lesson applies: do not assume the C ABI.)

**LLDB 21.1.8** is the other way round. It reads the line table, so it can stop on a source line and print a backtrace with file names, but it warns that it has no plugin for the language "zig" and shows no variables:

<!-- run: ./dbg.sh lldb -->
```
frame #0: bug`bug.average at bug.zig:7:5
frame #1: bug`bug.main at bug.zig:12:42
frame #2: bug`start.posixCallMainAndExit at start.zig:788:64
frame #3: bug`start._start at start.zig:248:5
```

<!-- expect: lldb -b -o 'breakpoint set -n bug.average' -o run zig-out/bin/bug 2>&1 | grep -c 'no plugin for the language' => 1 -->

```text
   LLDB: the source view                      GDB: the machine view
   +--------------------------+               +-----------------------------------+
   | bug.zig:7 in average     |               | rax = slice pointer, rdx = 4      |
   | called from bug.zig:12   |               | items 10 20 30 40, returned 20    |
   +--------------------------+               +-----------------------------------+
        WHERE the bug is                           WHAT the data was
```

The same bug is visible from both sides: LLDB tells you *where* (line 7, called from `bug.zig:12`), GDB tells you *what the data was*. Use both. This is a snapshot of tools in late 2026 (GDB 17.1, LLDB 21.1.8,
Zig 0.17.1); the situation changes, and the way to find out is to try, as above. Chapter 29 returns to debugging systems software.

## 4.5 Inspecting what the compiler made

The binutils from Book 1 work on Zig's output. Four questions you will ask constantly:

<!-- run: readelf -hW zig-out/bin/bug | grep -E 'Type|Machine' -->
```
  Type:                              EXEC (Executable file)
  Machine:                           Advanced Micro Devices X86-64
```

An ordinary executable for x86-64. Where does it start, and how many pieces does the kernel map?

<!-- expect: nm zig-out/bin/bug | grep -c ' start._start$' => 1 -->
<!-- expect: readelf -lW zig-out/bin/bug | grep -c LOAD => 4 -->

The entry point is the symbol `start._start`, Zig's own start code in `std/start.zig` (not `main`: `main` is called from `posixCallMainAndExit`, as the backtrace above showed).
There are four `LOAD` segments (read-only, code, read-only data, writable data). The Debug build also carries many DWARF sections:

<!-- run: readelf -SW zig-out/bin/bug | grep -o '\.debug_[a-z_]*' | sort -u | wc -l -->
```
12
```

And `ar`, which builds and lists static libraries (Chapter 3 used one):

<!-- run: ar t out/libdocumented.a -->
```
documented.o
```

`objdump -d`, `nm`, `readelf -S -l -d -s`, `strace` and `xxd` are the rest of the kit; Book 2, Chapters 3 and 15 teach reading ELF in depth.

## 4.6 QEMU: a machine you can script

QEMU emulates a whole computer. For a systems programmer it is the test machine: you can boot code that no operating system will run, watch it, break it, and throw the machine away.
The smallest useful test is a boot sector that prints one line on the serial port and then tells QEMU to exit. This one is assembly because a BIOS boot sector runs in
16-bit real mode, which Zig does not target (Book 1, Chapter 27 explains boot sectors); the one assembly source is built twice, with two different exit values:

<!-- listing: src/boot.s:4-28 -->
```
.code16
.intel_syntax noprefix

.text
.globl _start
_start:
    cli
    xor   ax, ax
    mov   ds, ax                    # offset == address in segment 0
    mov   si, offset message
    mov   dx, 0x3F8                 # COM1: writing a byte to this port sends it out of QEMU's serial line
.Lnext:
    lodsb
    test  al, al
    jz    .Ldone
    out   dx, al
    jmp   .Lnext
.Ldone:
    mov   dx, 0xF4                  # the isa-debug-exit device (iobase=0xf4 on QEMU's command line)
    mov   al, EXIT_VALUE            # QEMU exits with status (value << 1) | 1: 0x10 gives 33
    out   dx, al
.Lhang:
    hlt
    jmp   .Lhang

```

The guest communicates with the outside through two **devices**: the serial port (`out dx, al` with `dx = 0x3F8` sends a byte to QEMU's standard output) and `isa-debug-exit` at port `0xF4`. QEMU
exits with status `(value << 1) | 1`, so a guest that writes `0x10` makes QEMU exit with 33, and "exit status 0" is impossible (the lowest is 1, from writing 0). `qemu-test.sh` runs an image with no
display and checks the status and the output:

<!-- run: ./qemu-test.sh out/boot_ok.bin 33 "workshop ok" -->
```
PASS: status 33, output [workshop ok]
```

The second image writes `0x11`, so QEMU exits with 35, and the test must say so:

<!-- run[1]: ./qemu-test.sh out/boot_bad.bin 33 "workshop ok" -->
```
FAIL: exit status 35, expected 33
```

A test that can fail is a test: this is the harness every later boot-level chapter uses. (`snapshot=on` keeps the image file unmodified, and `timeout 60` bounds a hung guest.) QEMU also has a GDB server.
Starting halted (`-S`) and attaching shows where an x86 processor begins, which no operating system will ever show you:

<!-- run: ./qemu-gdb.sh out/boot_ok.bin -->
```
cs = 0xf000, rip = 0xfff0
after one instruction: rip = 0xe05b
```

`cs = 0xf000, rip = 0xfff0`: the reset vector at physical address `0xFFFF0`, in the BIOS ROM. After one instruction the processor jumps to the BIOS's start-up code (`0xe05b` in the QEMU 10.2.1 BIOS; it will differ in another version).
Chapter 16 follows the boot from there. The port (19101) is the one this chapter owns; the script starts QEMU, attaches `gdb` in batch mode and always stops QEMU on exit.

```text
   host                                           QEMU process (a virtual PC)
   +-------------------+   -drive file=boot.bin   +--------------------------------+
   | qemu-test.sh      | -----------------------> | BIOS -> boot sector (512 bytes) |
   |  timeout 60       |   serial  <------------- | out 0x3F8: "workshop ok"        |
   |  checks status    |   exit    <------------- | out 0xF4:  status (v<<1)|1      |
   +-------------------+                          +--------------------------------+
   gdb -ex 'target remote :19101'  <-- -S -gdb tcp::19101 -->  halted at cs:ip = f000:fff0
```

## 4.7 Testing in virtual machines

```text
   +---------+     +-----------+     +------------------+     +-----------+
   |  image  | --> |  machine  | --> |     protocol     | --> |   bound   |
   +---------+     +-----------+     +------------------+     +-----------+
   built from      fixed devices:    serial text and an       timeout 60:
   the code        no display,       exit status the          a hang is a
   under test      one serial port   guest chooses            failure
```

The harness above is the pattern. A *test in a virtual machine* has four parts: an **image** built from the code under test; a **machine** with a fixed configuration (no display, one serial
port, a fixed exit device); a **protocol** by which the guest reports its result (here the exit status, plus serial text); and a **bound** (a timeout, so a guest that hangs is a failure, not a stuck build).
Keep the machine definition in the script, not in your head. For these chapters QEMU runs without hardware acceleration, so results are deterministic and the same on every machine; KVM would be faster
but is not needed for 512 bytes. Chapters 17 to 20 reuse `qemu-test.sh`; Chapter 13 adds network devices.

Two limits to know: this QEMU build emulates BIOS PCs (and, in Chapter 20, RISC-V), not every machine; and a test that passes in QEMU proves behaviour on QEMU's model of the hardware, which is a very good model but not the
hardware. Chapter 19 says what that difference costs.

## 4.8 Reusable components and documentation

A component such as `sys.zig` should be a file with a documented interface, tests, and no dependencies you did not choose. The template puts every such file under `src/lib/`, re-exports it from `src/lib.zig`, and
generates documentation from comments in two forms: `//!` at the top of a file describes the module, `///` before a declaration describes it. `zig build docs` turns them into an HTML page
(`zig-out/docs/index.html`). Comments rot unless something checks them, so the chapter includes a small checker, `doccheck.py`, which fails when a file has no module comment or a public declaration has no `///`:

<!-- run: python3 doccheck.py src/documented.zig && echo "documented.zig: ok" -->
```
documented.zig: ok
```
<!-- run[1]: python3 doccheck.py src/undocumented.zig -->
```
src/undocumented.zig:8: public declaration without a /// comment: pub fn forgotten() void {}
```

The template also has `docs/README.md`: one paragraph on what the component is, its interface, its behaviour and limits, how it is tested and a table of decisions. Fill it in when you write the component, not afterwards. The
whole book is maintained the same way: its prose is tested (`tools/check_prose.py`), so a listing or an output in a chapter that no longer matches the code fails the build. Chapter 30 returns to maintenance.

## Guided exercises

Solutions: [`exercises/solutions/ch04/`](../../exercises/solutions/ch04/), checked by `check_ch04.py`.

1. **Break the workshop on purpose.** Run `check_workshop.sh` with an empty `PATH` and read what it says. Which exit status does it return, and which tools does it name?
2. **A project of your own.** Create a project named `tally` with `newproject.sh`. Add `src/lib/counter.zig` with a `Counter` that stops at a limit and a test, re-export it from `src/lib.zig`, and
   make `zig build test`, `zig build run -- a b` and `zig build docs` work. Prove your test is really run by breaking it.
3. **Find the bug.** Using the registers in GDB, show why `bug` prints 20, then fix it. What would the output of `finish` have been for the fixed program?
4. **The exit protocol.** Predict QEMU's exit status when the guest writes `0x00`, `0x10` and `0x20`. Then build boot sectors for each and check with `qemu-test.sh`.
5. **Read an executable.** Using only `readelf` and `nm`, show that the ELF entry point of `bug` is the address of `start._start`.
6. **Checked documentation.** Run `doccheck.py` on `undocumented.zig`, fix the file, and run it again.

## Independent challenge

Write a boot sector that adds the three bytes after a label `data` (1, 2, 3), prints the sum as a digit on the serial port, and exits with the status `(sum << 1) | 1`. For the data given the sum is 6, so the
output must be `6` and the status 13. Test it with `qemu-test.sh`. (It is assembly, for the same reason as `boot.s`; keep it under thirty lines.)

## Documentation exercise

`qemu-system-x86_64 -device isa-debug-exit,help` lists the device's properties. Does it say how the exit status is computed? Find the formula in QEMU's own documentation or source (`hw/misc/debugexit.c`), and
verify it with an experiment: which status does QEMU return when the guest writes 0?

## Summary

- The workshop is a checked list (`check_workshop.sh`) with the pinned Zig, the binutils, a debugger, QEMU and, for later chapters, a few more; `zig version` must print 0.17.1.
- A project has a library module, a thin executable, tests next to code and four steps (run, test, docs, fmt); `newproject.sh` makes one.
- GDB reads registers and memory of Zig programs but not their source lines; LLDB reads source lines but not their variables. Zig functions do not use the C calling convention unless told to.
- `readelf`, `nm`, `objdump`, `ar` and `strace` take a Zig executable apart exactly as they take a C one apart.
- QEMU is a scriptable test machine: an image, a fixed device set, a guest-to-host protocol (serial text and an exit status), a timeout.
- Documentation that is generated and checked stays true.

## What to carry forward

Part II starts with Chapter 5: processes and threads, built from the raw calls of Chapter 2, tested with `zig build test`, traced with `strace`, and debugged with what you set up here.
Keep `check_workshop.sh` and `newproject.sh` close: every chapter from here on is a project in this shape.
