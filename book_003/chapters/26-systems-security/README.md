# Chapter 26 — Systems Security

<!-- diagrams: 6 -->

**Prerequisites:** [Chapter 6](../06-virtual-memory/README.md) (pages and permissions), [Chapter 8](../08-executable-loading/README.md) (ELF segments), [Chapter 14](../14-interprocess-communication/README.md) and [Chapter 15](../15-services-and-process-supervision/README.md) (processes and services), [Chapter 25](../25-compilers-and-toolchains/README.md) (what compilers and linkers do with flags). [Book 2, Chapter 26](../../../book_002/chapters/26-difficult-samples/README.md) showed protections from the analyst's side; this chapter builds them. Zig 0.17.1, Linux x86-64, no root.

**By the end of this chapter you can:**
- Say what a trust boundary is and list the inputs of a program that cross one.
- Show the same memory-safety mistake in three Zig build modes and say what Zig's runtime checks catch and what they do not.
- Check a binary for position independence, a non-executable stack, RELRO, stack canaries and checked libc calls, with a tool you can read, and measure what ASLR randomizes.
- Reduce a process's privileges: capabilities, `no_new_privs`, a seccomp filter written as a BPF program, a user namespace.
- Write an interface in which the safe way is the short way (a path opened beneath a directory, a comparison that does not leak).
- Find a parser bug with random inputs, and show that the fix removes it.

**Scope.** Everything here is defensive. The programs with deliberate mistakes are small samples written for this chapter, and none of them takes you from "this is wrong" to "here is how to take over a machine": the damage they do is to their own variables. [Book 2, Chapter 31](../../../book_002/chapters/31-legal-and-ethical-boundaries/README.md) is the place for what you may and may not do to software that is not yours.

## 26.1 Security is about boundaries

A program is a machine for turning input into effects. **Security** is the question of which inputs may cause which effects, and who controls the inputs. Draw the boundary first:

```text
        untrusted                      the boundary                       trusted
   +----------------------+           +-------------+           +--------------------------+
   | command-line args    |           |             |           | your variables           |
   | files and paths      |  ----->   |   parsing   |  ----->   | the files you may write  |
   | network bytes        |           |  validation |           | the machine's secrets    |
   | environment, locale  |           |             |           | the privileges you hold  |
   +----------------------+           +-------------+           +--------------------------+
        the attacker chooses                 the program decides what crosses
```

Every bug in this chapter is a way for something to cross the boundary that should not: a byte written past an array (an input chooses a memory location), a `../` in a path (an input chooses a file), a length that the input promises and does not keep (an input chooses how much to read). The defenses come in three kinds, and a system wants all three: **prevent** the mistake (a language that checks bounds), **contain** it (the mistake exists but cannot reach far: privileges, sandboxes), **detect** it (canaries, fuzzing, logging).

## 26.2 Memory-safety mistakes, in three build modes

Zig has three ways to build the same code that differ in what they do about mistakes: **Debug** and **ReleaseSafe** insert runtime checks (array bounds, integer overflow, unreachable code) and stop the program with a message when one fails; **ReleaseFast** removes them, because the language defines these mistakes as *undefined behaviour* (the compiler may assume they never happen). `bugs.zig` is one program built all three ways; each case reads its number from the command line so that the compiler cannot see the mistake at compile time.

<!-- listing: src/bugs.zig:6-9 -->
```zig
const Account = extern struct {
    name: [8]u8,
    admin: u32,
};
```

The first case writes element 8 of an 8-element array that sits in front of a field `admin`. In memory the array and the field are neighbours:

```text
   Account (extern struct: the layout is the C layout, in order)

   offset   0 1 2 3 4 5 6 7  8 9 10 11
          +-+-+-+-+-+-+-+-+--+--+--+--+
          | name[0..7]    |  admin    |         name[8] is not in name: it is the first byte of admin
          +-+-+-+-+-+-+-+-+--+--+--+--+
   index   0 1 2 3 4 5 6 7  ^
                            name[8] = 1   writes here, if nothing checks
```

`trial.py` runs a command and prints its first line of output and how it ended. Each line below is one case in one mode:

<!-- run: for m in debug safe fast; do printf '%-6s ' $m; python3 trial.py ./zig-out/bin/bugs-$m oob 8; done -->
```console
$ for m in debug safe fast; do printf '%-6s ' $m; python3 trial.py ./zig-out/bin/bugs-$m oob 8; done
debug  stderr: panic: index out of bounds: index 8, len 8  [killed by SIGABRT]
safe   stderr: panic: index out of bounds: index 8, len 8  [killed by SIGABRT]
fast   admin = 1  [exit status 0]
```

In the two checked builds the program stops with `index out of bounds` (killed by `SIGABRT`: Zig's panic handler prints the message and calls `abort`). In ReleaseFast nothing checks: the write lands in `admin`, which now holds 1. The program that was never asked to touch `admin` has changed it, and nothing said so. That is the memory-safety bug class: the attacker's data (here, the index) chooses where the write goes.

Index 7 is valid and the same program prints `admin = 0` in every mode: the check is a *bounds* check, and it costs a comparison per access. The same three modes on an integer that overflows:

<!-- run: for m in debug safe fast; do printf '%-6s ' $m; python3 trial.py ./zig-out/bin/bugs-$m overflow 10; done -->
```console
$ for m in debug safe fast; do printf '%-6s ' $m; python3 trial.py ./zig-out/bin/bugs-$m overflow 10; done
debug  stderr: panic: integer overflow  [killed by SIGABRT]
safe   stderr: panic: integer overflow  [killed by SIGABRT]
fast   x = 204  [exit status 0]
```

<!-- expect: python3 trial.py ./zig-out/bin/bugs-fast overflow 10 => 204 -->
250 + 10 does not fit in a `u8`. The checked builds say `integer overflow`. ReleaseFast printed 204: not even the wrap-around result (4) that hardware arithmetic would give. That is what "undefined behaviour" means in practice: the compiler optimized on the assumption that the overflow cannot happen, and the result is whatever its reasoning left behind. (What 0.17.1 did with this program is shown; it is not a promise, and a different compiler version may print something else.) When wrapping *is* what you mean, say so, and all three modes agree:

<!-- run: for m in debug safe fast; do printf '%-6s ' $m; python3 trial.py ./zig-out/bin/bugs-$m wrap 10; done -->
```console
$ for m in debug safe fast; do printf '%-6s ' $m; python3 trial.py ./zig-out/bin/bugs-$m wrap 10; done
debug  wrapping 4, saturating 255, overflow flag 1  [exit status 0]
safe   wrapping 4, saturating 255, overflow flag 1  [exit status 0]
fast   wrapping 4, saturating 255, overflow flag 1  [exit status 0]
```

`+%` wraps, `+|` saturates, `@addWithOverflow` returns the result and an overflow flag. Choosing one is the whole fix: the mistake was not knowing which one the code meant.

**Use after free** is the second classic. The program below frees a page and then reads it:

<!-- run: for m in debug safe fast; do printf '%-6s ' $m; python3 trial.py ./zig-out/bin/bugs-$m uaf 0; done -->
```console
$ for m in debug safe fast; do printf '%-6s ' $m; python3 trial.py ./zig-out/bin/bugs-$m uaf 0; done
debug  stderr: Segmentation fault at address 0x...  [killed by SIGABRT]
safe   stderr: Segmentation fault at address 0x...  [killed by SIGABRT]
fast   (no output)  [killed by SIGSEGV]
```

The page allocator returned the page to the kernel (Chapter 7), so the read faults. That is the *lucky* outcome: with an allocator that reuses memory (a pool, a free list) the read would succeed and return somebody else's data. A debugging allocator tells you about the mistake instead of waiting for luck. With `std.heap.DebugAllocator`, a double free is reported with the stack that allocated the block, and a leak is reported when the allocator is deinitialized:

<!-- run: for m in debug fast; do printf '%-6s ' $m; python3 trial.py ./zig-out/bin/bugs-$m double-free 1; done -->
```console
$ for m in debug fast; do printf '%-6s ' $m; python3 trial.py ./zig-out/bin/bugs-$m double-free 1; done
debug  stderr: error(DebugAllocator): Double free detected. Allocation: ; freed 2 time(s); leaks: ok  [exit status 0]
fast   (no output)  [killed by SIGSEGV]
```

<!-- run: for m in debug fast; do printf '%-6s ' $m; python3 trial.py ./zig-out/bin/bugs-$m leak 0; done -->
```console
$ for m in debug fast; do printf '%-6s ' $m; python3 trial.py ./zig-out/bin/bugs-$m leak 0; done
debug  stderr: error(DebugAllocator): memory address 0x... leaked: ; leaks: leak  [exit status 0]
fast   leaks: ok  [exit status 0]
```

In the checked builds the allocator says `Double free detected` and `leaks: leak`; in ReleaseFast it has no bookkeeping (`leaks: ok` for a block that was never freed; the double free corrupts its state and the process dies with `SIGSEGV`). This is the use of `DebugAllocator` in tests: it is a leak and double-free detector that costs nothing in release builds because it is not there.

**What the checks do not do.** They are a debugging and testing tool that is also safe to leave on (ReleaseSafe); they are not a proof. They catch an index when the code runs with that index. A test that never reaches the bad index never sees the failure, which is why §26.6 generates inputs. Zig's checks also do not cover `unsafe` operations you ask for: `@ptrCast`, `@intFromPtr`, `volatile` access through a raw pointer, `extern` code. The Clang `AddressSanitizer` (look it up: [the cached LLVM page](../../../reference/manuals/llvm/AddressSanitizer.md)) catches a wider range of memory mistakes in C and C++ at about twice the run time; `zig cc` can use it with `-fsanitize=address`, where the runtime library is available.

## 26.3 Protections the toolchain adds

The mistakes above are in the program. The platform adds layers that make a mistake harder to exploit, without fixing it. Five of them are visible in the ELF file ([Chapter 8](../08-executable-loading/README.md), [Book 2, Chapter 14](../../../book_002/chapters/14-elf-internals/README.md)):

| Protection | What it does | Where it shows |
|---|---|---|
| **NX** (non-executable stack) | data pages cannot be executed | `PT_GNU_STACK` without the `X` flag |
| **PIE** + **ASLR** | the program and the stack, heap and libraries are loaded at random addresses, so an attacker does not know where anything is | `e_type` is `ET_DYN`; run-time addresses change |
| **RELRO** | the relocation tables (the GOT) are made read-only after start-up; "full" resolves every symbol before `main`, so the GOT can be sealed | `PT_GNU_RELRO` and `DT_FLAGS` `BIND_NOW` |
| **Stack canary** | a random value between the locals and the return address is checked before returning; a linear overwrite changes it and the program aborts | a reference to `__stack_chk_fail` |
| **FORTIFY** | libc calls with a known destination size (`memcpy`, `strcpy`) are replaced with checked versions | symbols `__memcpy_chk` and friends |

`hcheck` reads those five facts straight from the file, in about 150 lines ([the whole file](src/hcheck.zig)): the program headers for NX, PIE and RELRO, the dynamic section for `BIND_NOW`, the symbol tables for the canary and fortify. The same C program, built five ways:

<!-- run: ./variants.sh && python3 matrix.py -->
```console
$ ./variants.sh && python3 matrix.py
file     pie  nx   relro    canary  fortify  wx
weak     no   no   none     no      no       none
default  yes  yes  full     yes     yes      none
hardened yes  yes  full     yes     yes      none
zigcc    no   yes  full     no      no       none
zigexe   no   yes  partial  no      no       none
```

`weak` is built with every protection switched off, to have something to compare with; `hardened` with every protection on. The `default` row is a plain `gcc -O1` on this machine: Ubuntu's gcc turns almost everything on by default, which is why a program you build without thinking about it is already a PIE with a canary. Zig's C compiler (`zigcc`) and a Zig program (`zigexe`) are not built with a canary at all: Zig's protection is the runtime checking of §26.2, not a canary. (This is a fact about the defaults of the tools used, checked here; it is not a ranking.)

```text
   a stack frame of greet(), as gcc lays it out with -fstack-protector-all (addresses grow upward)

   high  +------------------------+
         | return address         |   what a stack overwrite is after
         | saved rbp              |
         | canary                 |   a random word chosen at start-up; checked just before `ret`
         | (padding)              |   unused bytes the compiler leaves to align the frame
         | buf[16]                |   strcpy starts here and writes upward
   low   +------------------------+
         overflow of <= 16: stays in buf;  up to the padding: invisible;  reaches the canary: caught at `ret`
```

**The canary, measured.** `canary.c` copies its argument into a 16-byte buffer without looking at the length (a deliberate mistake, written for study; the overflow reaches only the program's own stack frame). Feeding it arguments of growing length to the build without a canary and the build with one (the table switches address randomization off for these runs with `personality(ADDR_NO_RANDOMIZE)`, so that the result does not depend on luck):

<!-- run: python3 canary_table.py -->
```console
$ python3 canary_table.py
 argument  without canary          with -fstack-protector-all
     8 B  returned normally       returned normally
    15 B  returned normally       returned normally
    20 B  killed by SIGSEGV       returned normally
    24 B  killed by SIGSEGV       returned normally
    28 B  killed by SIGSEGV       killed by SIGABRT (stack smashing detected)
    40 B  killed by SIGSEGV       killed by SIGABRT (stack smashing detected)
```

Three things to read from the table. Without a canary, any overflow that reaches saved registers brings the program down some time later, in the wrong place: it crashes when it returns. With the canary, an overflow of 28 bytes or more is caught at the return and reported (`stack smashing detected`). **But an overflow of 20 or 24 bytes goes unnoticed**: it lands in padding between the buffer and the canary, and the program returns normally having corrupted its own memory. A canary detects an overwrite that *reaches it*, and only when the function returns. It is a tripwire, not a wall. (An argument of exactly 16 bytes, which overflows by the one terminating NUL byte, is not in the table because it has no reliable outcome: with randomization on it sometimes returned normally and sometimes crashed, and with it off the build without a canary did not finish within 30 seconds. An unchecked overflow does not behave in a way you can write a test around, which is part of what makes it dangerous.)

**FORTIFY** is the same idea for libc calls: the compiler knows the buffer in `hello.c` is 32 bytes, so a `memcpy` of an unchecked length becomes a checked call. Giving the three builds a 40-byte argument:

<!-- run: for v in weak default hardened; do printf '%-9s ' $v; python3 trial.py ./out/variants/$v $(python3 -c "print('B'*40)"); done -->
```console
$ for v in weak default hardened; do printf '%-9s ' $v; python3 trial.py ./out/variants/$v $(python3 -c "print('B'*40)"); done
weak      BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB  [exit status 0]
default   stderr: *** buffer overflow detected ***: terminated  [killed by SIGABRT]
hardened  stderr: *** buffer overflow detected ***: terminated  [killed by SIGABRT]
```

The weak build prints the string it just overflowed into and carries on. Both builds with FORTIFY abort with `buffer overflow detected` before the copy is made.

**ASLR**, measured: `aslr` prints the address of a stack variable, a fresh mapping, a function and a global. Run it 20 times, normally and under `setarch -R` (which switches randomization off for that run):

<!-- run: python3 aslr_count.py zig-out/bin/aslr 20 -->
```console
$ python3 aslr_count.py zig-out/bin/aslr 20
20 runs of aslr: distinct values of each address
         with ASLR  setarch -R
stack           20           1
mmap            20           1
code             1           1
data             1           1
```

The stack and the mapping move on every run. The program's own code and data do not: this build is not a PIE, so they have a fixed address (this is `zigexe` in the table above). The same program built position-independent (`aslr-pie`, `exe.pie = true`) moves them too:

<!-- run: python3 aslr_count.py zig-out/bin/aslr-pie 20 -->
```console
$ python3 aslr_count.py zig-out/bin/aslr-pie 20
20 runs of aslr-pie: distinct values of each address
         with ASLR  setarch -R
stack           20           1
mmap            20           1
code            20           1
data            20           1
```

With `setarch -R` every address is the same on every run, which is what makes bugs reproducible in a debugger (it is what GDB does by default) and what an attacker without ASLR relies on. The cost of PIE is small: a register holds the base and code addresses are computed relative to it.

**Where this fits.** None of these protections fixes a bug. Each raises the cost of turning a bug into something worse, and the cost is paid at build time. Check them like any other property: `hcheck` in the build, the matrix in a test.

## 26.4 Doing less: least privilege

A hardened program can still be wrong, so also limit what a wrong program can do. The kernel offers four mechanisms of increasing strength, and they combine.

```text
   +----------------------------------------------------------------------+
   | user ID and file permissions         who you are                       |   always on
   |  +-----------------------------------------------------------------+ |
   |  | capabilities                     which of root's powers you have  | |   drop what you do not need
   |  |  +------------------------------------------------------------+ | |
   |  |  | no_new_privs, namespaces     what you can gain, what you see | | |   private view of the system
   |  |  |  +-------------------------------------------------------+ | | |
   |  |  |  | seccomp filter            which system calls you may make| | | |   the smallest surface
   |  |  |  +-------------------------------------------------------+ | | |
   |  |  +------------------------------------------------------------+ | |
   |  +-----------------------------------------------------------------+ |
   +----------------------------------------------------------------------+
```

**Capabilities.** The all-powerful `root` is split into about forty separate powers: binding low ports (`net_bind_service`), loading kernel modules (`sys_module`), reading any file (`dac_read_search`)... A process has several sets of them; the *effective* set is what it can use now. `capshow` decodes the masks the kernel publishes in `/proc/PID/status`. A mask is a number with one bit per capability:

<!-- run: ./zig-out/bin/capshow --decode 0000000000000400 -->
```console
$ ./zig-out/bin/capshow --decode 0000000000000400
0000000000000400 net_bind_service
```

An ordinary process on this machine holds none:

<!-- run: ./zig-out/bin/capshow | grep -E '^(CapEff|NoNewPrivs|Seccomp)' -->
```console
$ ./zig-out/bin/capshow | grep -E '^(CapEff|NoNewPrivs|Seccomp)'
CapEff: 0000000000000000 (none)
NoNewPrivs: 0
Seccomp: 0
```

(`NoNewPrivs: 0` and `Seccomp: 0` are the two flags §26.4's `sandbox` sets.) The capability model is why a web server needs only `net_bind_service` to listen on port 80 and not root. The tool shows one more fact about capabilities: they are relative to a *user namespace*. Inside a fresh one, created by an unprivileged user, the same process holds all of them, because it is "root" of a world that contains nothing of value:

<!-- run: unshare --user --map-root-user ./zig-out/bin/capshow | grep -E '^CapEff' | cut -c1-40 -->
```console
$ unshare --user --map-root-user ./zig-out/bin/capshow | grep -E '^CapEff' | cut -c1-40
CapEff: 000001ffffffffff chown,dac_overr
```

**User namespaces** let you do that deliberately. `userns` forks a child that creates a user, network and hostname namespace, maps its own user ID to 0, and then does things that would need root on the real system:

<!-- listing: src/userns.zig:64-84 -->
```zig
    if (pid == 0) {
        const rc = linux.unshare(linux.CLONE.NEWUSER | linux.CLONE.NEWNET | linux.CLONE.NEWUTS);
        if (linux.errno(rc) != .SUCCESS) {
            sayf("user namespaces are not available here: unshare says {s}\n", .{@tagName(linux.errno(rc))});
            linux.exit_group(77);
        }
        var m: [64]u8 = undefined;
        // map our outer uid/gid to 0 inside; "deny" setgroups first, as the kernel requires of an unprivileged process
        _ = writeFile("/proc/self/setgroups", "deny");
        _ = writeFile("/proc/self/uid_map", std.fmt.bufPrint(&m, "0 {d} 1\n", .{uid}) catch "");
        _ = writeFile("/proc/self/gid_map", std.fmt.bufPrint(&m, "0 {d} 1\n", .{gid}) catch "");
        var hb2: [65]u8 = undefined;
        const h = "sandbox";
        const sh = linux.syscall2(.sethostname, @intFromPtr(h.ptr), h.len);
        var nb: [2048]u8 = undefined;
        sayf("inside: uid {d}, sethostname {s}, host name {s}, network devices: {s}\n", .{ linux.getuid(), if (linux.errno(sh) == .SUCCESS) "worked" else "failed", hostname(&hb2), netDevices(&nb) });
        // what "root" in here is worth outside: nothing
        const rc2 = linux.open("/etc/shadow", .{ .ACCMODE = .RDONLY }, 0);
        sayf("inside: open(/etc/shadow) {s}\n", .{if (linux.errno(rc2) == .SUCCESS) "worked" else @tagName(linux.errno(rc2))});
        linux.exit_group(0);
    }
```

<!-- run: ./zig-out/bin/userns -->
```console
$ ./zig-out/bin/userns
before: uid 1000, host name beavercreek
inside: uid 0, sethostname worked, host name sandbox, network devices: lo
inside: open(/etc/shadow) ACCES
after: uid 1000, host name beavercreek
```

Inside, the child is uid 0, it changed its host name (the parent's did not change: the name belongs to the namespace), it sees one network device, `lo`, and the real machine's devices are not there at all. It also could not read `/etc/shadow` (`ACCES`): being root in the namespace gave it nothing over files owned by the real root. That is the basis of unprivileged containers. (User namespaces are enabled by default on Ubuntu 24.04; if they are disabled on a machine, the program says so and exits with 77 instead of failing, and the tests skip it.)

**seccomp-bpf.** The most precise tool: a program the kernel runs on every system call, which can allow it, fail it with an errno, deliver a signal, or kill the process. The program is **classic BPF**, a tiny instruction set with one accumulator, loads from a fixed `seccomp_data` structure (the architecture, the system call number, the six arguments) and conditional jumps. `sandbox` builds a filter at compile time from a list of allowed system calls and prints it:

<!-- listing: src/sandbox.zig:32-51 -->
```zig
fn filter(comptime default: u32) [4 + allowed.len * 2 + 1]Insn {
    var f: [4 + allowed.len * 2 + 1]Insn = undefined;
    var i: usize = 0;
    f[i] = stmt(LD_W_ABS, OFF_ARCH);
    i += 1;
    f[i] = jump(AUDIT_ARCH_X86_64, 1, 0); // right architecture: skip the next instruction
    i += 1;
    f[i] = stmt(RET_K, SC.RET.KILL_PROCESS); // wrong architecture (a 32-bit call on a 64-bit kernel): never allowed
    i += 1;
    f[i] = stmt(LD_W_ABS, OFF_NR);
    i += 1;
    for (allowed) |nr| {
        f[i] = jump(nr, 0, 1); // equal: fall through to ALLOW, else skip it
        i += 1;
        f[i] = stmt(RET_K, SC.RET.ALLOW);
        i += 1;
    }
    f[i] = stmt(RET_K, default);
    return f;
}
```

<!-- run: ./zig-out/bin/sandbox list -->
```console
$ ./zig-out/bin/sandbox list
 0: ld   [4]    ; the architecture
 1: jeq  #0xc000003e, jt +1, jf +0
 2: ret  #0x80000000   ; KILL_PROCESS
 3: ld   [0]    ; the system call number
 4: jeq  #0x1, jt +0, jf +1
 5: ret  #0x7fff0000   ; ALLOW
 6: jeq  #0xe7, jt +0, jf +1
 7: ret  #0x7fff0000   ; ALLOW
 8: ret  #0x00050001   ; ERRNO
```

Read it as a program: load the architecture; if it is x86-64 skip the next line, else kill (a 32-bit `int 0x80` call on a 64-bit kernel uses different numbers, so the filter must check); load the call number; if it is 1 (`write`) allow; if it is 231 (`exit_group`) allow; otherwise do the default action. Installing it takes two calls: `prctl(PR_SET_NO_NEW_PRIVS)`, without which only a privileged process may install a filter (and which also keeps a later `exec` of a setuid program from gaining anything), and `seccomp(SET_MODE_FILTER)`. After that there is no call to remove the filter. With the default action "fail with EPERM", the program can only write and exit; `getpid` and `open` come back as `-1` (that is `-EPERM`):

<!-- run: ./zig-out/bin/sandbox errno -->
```console
$ ./zig-out/bin/sandbox errno
inside the sandbox: write works
getpid() returned -1
open() returned -1
still alive
```

With the default "kill" the first forbidden call ends the process, with a signal that says so (`SIGSYS`, "bad system call"):

<!-- run: python3 trial.py ./zig-out/bin/sandbox kill -->
```console
$ python3 trial.py ./zig-out/bin/sandbox kill
inside the sandbox: write works  [killed by SIGSYS]
```

```text
   process                         kernel
   write(1, "hi", 2) --syscall-->  [ filter: ld nr; jeq 1 -> ALLOW ]  --> performs the call
   getpid()         --syscall-->  [ filter: no match -> default ]
                                        |-- ERRNO(EPERM) --> returns -EPERM, the call is not made
                                        |-- TRAP         --> delivers SIGSYS to the process
                                        +-- KILL_PROCESS --> the process ends (SIGSYS)
```

Two lessons. First, an allowlist is the right shape: everything not named is refused, so an unexpected call is a failure the filter reports, not a hole. Second, writing the list is the hard part: this program needs only two calls *because it was written for that*, after setting everything up before installing the filter. A normal Zig or C program makes dozens of calls at start-up (the dynamic loader, `mmap`, `rt_sigaction`...), and sandboxing it means installing the filter late (after initialization) or listing them all. The standard pattern is **privilege separation**: a small process that does the dangerous work (parsing untrusted input) runs under a filter that allows `read`, `write` and `exit_group`, and a larger, trusted process does the rest; the independent challenge builds one.

## 26.5 Interfaces that are hard to misuse

Most vulnerabilities are not clever; they are an interface that made the mistake the easy path. Two examples.

**Paths.** A server is asked for the file `req` under the directory `root`. The textbook code joins them and opens the result:

<!-- run: ./mksite.sh; for r in index.txt ../secret.txt link.txt a/../../secret.txt; do ./zig-out/bin/serve out/site/pub $r naive; done -->
```console
$ ./mksite.sh; for r in index.txt ../secret.txt link.txt a/../../secret.txt; do ./zig-out/bin/serve out/site/pub $r naive; done
index.txt: welcome to the public page
../secret.txt: the admin password is swordfish
link.txt: the admin password is swordfish
a/../../secret.txt: the admin password is swordfish
```

`../secret.txt` escapes the directory, and so does a symlink inside it, and so does `a/../../`. Checking the string for `..` is the usual fix, and it is wrong in at least three ways (symlinks, encodings, a check that is not applied on every path). The kernel can do it right, because it is the one that resolves the path: `openat2` with **`RESOLVE_BENEATH`** refuses any resolution that leaves the directory the descriptor refers to, whatever the path says, symlinks included. The `serve` tool has the same two lines, one per mode:

<!-- listing: src/serve.zig:28-42 -->
```zig
    if (std.mem.eql(u8, mode, "naive")) {
        const path = try std.fmt.allocPrintSentinel(gpa, "{s}/{s}", .{ root, req }, 0);
        fd = linux.open(path, .{ .ACCMODE = .RDONLY }, 0);
    } else {
        const rootz = try gpa.dupeSentinel(u8, root, 0);
        const dirfd = linux.open(rootz, .{ .ACCMODE = .RDONLY, .DIRECTORY = true }, 0);
        if (linux.errno(dirfd) != .SUCCESS) {
            try out.print("cannot open the root: {s}\n", .{errName(dirfd)});
            try out.flush();
            std.process.exit(1);
        }
        const reqz = try gpa.dupeSentinel(u8, req, 0);
        const how = OpenHow{ .flags = 0, .mode = 0, .resolve = RESOLVE_BENEATH | RESOLVE_NO_MAGICLINKS };
        fd = linux.syscall4(.openat2, dirfd, @intFromPtr(reqz.ptr), @intFromPtr(&how), @sizeOf(OpenHow));
    }
```

<!-- run: for r in index.txt ../secret.txt link.txt a/../../secret.txt; do ./zig-out/bin/serve out/site/pub $r safe; done -->
```console
$ for r in index.txt ../secret.txt link.txt a/../../secret.txt; do ./zig-out/bin/serve out/site/pub $r safe; done
index.txt: welcome to the public page
../secret.txt: refused (XDEV)
link.txt: refused (XDEV)
a/../../secret.txt: refused (XDEV)
```

The first request works; the other three are refused with `XDEV` (`EXDEV`, "cross-device link", the errno the kernel uses for this particular refusal). The safe version is not longer or harder to write; it is a different function, and the safe one is the one you have to ask for. The design lesson is to put the *constraint* into the call (a descriptor for the root, a flag) instead of into code that checks the input beforehand.

**Comparisons.** To check a password, token or MAC, `a == b` returns at the first different byte, so the time it takes tells the caller how many leading bytes were right. `compare` counts the bytes each version looks at (the count stands in for the time: a real timing attack measures microseconds, with noise, and needs many samples; the mechanism is exactly this):

<!-- run: ./zig-out/bin/compare -->
```console
$ ./zig-out/bin/compare
guess      early-exit looked at   constant-time looked at
xxxxxxxx   1                      8
hxxxxxxx   2                      8
huxxxxxx   3                      8
hunxxxxx   4                      8
hunterxx   7                      8
hunter2!   8                      8   (equal)
recovered from the counts alone: hunter2! in 752 guesses (brute force over the same alphabet: up to 94^8 = 6095689385410816)
```

<!-- expect: ./zig-out/bin/compare => 752 guesses -->
The early-exit comparison takes one step more for each correct leading byte, so an attacker who can see the count recovers the secret one byte at a time (752 guesses here instead of a search over 94^8). The constant-time version always looks at all of them. The standard library has one: `std.crypto.timing_safe.eql` (the test file checks that it agrees with ours). Use it for anything secret; use `==` for everything else.

Three more habits of the same kind, all natural in Zig: a **slice** carries its length, so a function that takes `[]const u8` cannot be given a length that is not true of the data (a C function taking `char *` and a separate `size_t` can); an **error union** makes the failure of an operation part of its type, so it cannot be ignored by accident; and `std.crypto.secureZero` wipes a secret from memory in a way the optimizer may not remove.

## 26.6 Finding bugs with random inputs

The mistakes of §26.2 only show when the bad value arrives. A **fuzzer** provides bad values by the thousand: it generates inputs (random, or mutations of valid ones), runs the program, and reports the ones that make it crash or break a stated property. It is the cheapest way to test code that parses data from outside the boundary.

`fuzznotes.zig` holds a small parser and a fuzzer for it. The format: a count byte, then that many records, each a length byte followed by that many bytes. Version 1 has the mistake a first draft usually has: it reads the length byte but never checks that the bytes are there.

<!-- listing: src/fuzznotes.zig:11-23 -->
```zig
/// version 1: the author forgot that the length byte is a promise the input may not keep
pub fn parseV1(data: []const u8, out: *std.ArrayList(Note), gpa: std.mem.Allocator) !void {
    if (data.len < 1) return error.Truncated;
    const count = data[0];
    var pos: usize = 1;
    for (0..count) |_| {
        if (pos >= data.len) return error.Truncated;
        const len = data[pos];
        pos += 1;
        try out.append(gpa, data[pos .. pos + len]); // BUG: never checks that pos + len <= data.len
        pos += len;
    }
}
```

The fuzzer starts from valid inputs (zero to five random records), mutates them (flip a bit, truncate, append, overwrite a byte), and checks two properties: the parser does not crash, and whatever it accepts encodes back to exactly the same bytes. Before every parse it writes the input to standard error, so that when the process dies the last line names the culprit. `fuzz.sh` runs it and reports:

<!-- run: ./fuzz.sh v1 20000 -->
```console
$ ./fuzz.sh v1 20000
round trip differs on case 0: parsed, but the notes do not encode back to the input
round trip differs on case 3: parsed, but the notes do not encode back to the input
panic: index out of bounds: index 80, len 20
the last input before the crash: case 9 02054753a61a014882094607ad70125ea9f16a8d (20 bytes)
run again on that input alone:
panic: index out of bounds: index 80, len 20
version 2 on the same input: error: Truncated
```

Two different bugs, found by two different properties. The *round-trip* property failed twice before the crash: version 1 accepts bytes after the last record without comment (nothing is wrong with the record structure, but an input that is not what the format says is not rejected). The *crash* property then found the missing check: a 20-byte input whose second record claims 80 bytes. Version 2 on the same input answers `Truncated` instead. Running version 2 under the same fuzzer, with the same random sequence and the same number of cases:

<!-- run: ./fuzz.sh v2 20000 -->
```console
$ ./fuzz.sh v2 20000
v2: 20000 cases, 9659 parsed and round-tripped, 0 parsed but did not round-trip, 10341 rejected with an error, 0 crashes
```

All 20,000 cases are either parsed and round-tripped or rejected with an error; none crashes, and none is accepted without matching its encoding. That is evidence, not proof: random inputs reached the code that the checks protect, and found nothing. A **coverage-guided** fuzzer (Zig 0.17.1 has one inside the test runner: `std.testing.fuzz`; this chapter did not run it) steers its mutations toward inputs that reach new code, and finds much more in less time; the random mutator here is the simplest thing that works, and it is deterministic (a fixed seed), so the result above is reproducible.

Three practices make fuzzing pay. Fuzz the **parsers**, the code that touches input first. Keep the **properties** simple (no crash; round trip; two implementations agree). And keep every crashing input as a **regression test**: `0101` (count 1, one record claiming 1 byte, none present) is a smallest such input for version 1: two bytes (Exercise 6).

## 26.7 A hardening checklist

| # | Check | How to verify |
|---|---|---|
| 1 | Shipped binaries are built with safety checks on (`ReleaseSafe`) unless a measurement says otherwise | the build file; §26.2 |
| 2 | PIE, NX, full RELRO, canary on C code, FORTIFY on C code | `hcheck` in the build (§26.3) |
| 3 | Tests run under `DebugAllocator` (leaks and double frees fail the test) | `std.testing.allocator` does this |
| 4 | Every parser of outside data has been fuzzed, and its crashing inputs are tests | §26.6 |
| 5 | Paths from outside are opened beneath a directory descriptor, not joined | §26.5 |
| 6 | Secrets are compared in constant time and wiped after use | §26.5 |
| 7 | The process holds no capability it does not use | `capshow` (§26.4) |
| 8 | The process is not root unless it must be; `no_new_privs` is set | `/proc/PID/status` |
| 9 | Dangerous work is in a child with a seccomp allowlist | §26.4 and the challenge |
| 10 | Dependencies are pinned and their hashes recorded (`build.zig.zon`) | `zig build` refuses a mismatch |
| 11 | A way to receive reports of problems and to ship updates exists before they are needed | [Book 2, Chapter 31](../../../book_002/chapters/31-legal-and-ethical-boundaries/README.md) (disclosure) |

None of the rows is optional because another is present: they fail differently. A canary does not stop a path traversal; a seccomp filter does not stop a logic error; fuzzing does not stop a misconfiguration.

## 26.8 Exercises

**Guided exercises** (solutions in [`exercises/solutions/ch26`](../../exercises/solutions/ch26/); `check_ch26.py` re-runs them):

1. **The valid index.** Run `bugs-fast oob 7` and `bugs-safe oob 7`. What do they print, and why do they agree when 8 made them differ?
2. **Check the checker.** Run `hcheck` on twenty programs of `/usr/bin` and compare each of its answers with `readelf` (`-h` for the type, `-l` for `GNU_STACK` and `GNU_RELRO`, `-d` for `BIND_NOW`, `--dyn-syms` for `__stack_chk_fail`). Do they agree? Name two programs that lack something.
3. **What moves.** Run `aslr-pie` ten times and say which of the four addresses vary, with and without `setarch -R`; then say what the difference between `aslr` and `aslr-pie` is, in one sentence.
4. **Allow one more call.** Change `sandbox.zig` so that `getpid` is allowed. How many filter instructions are added? What does `errno` mode print now?
5. **A symlink inside.** Create `pub/alias.txt` as a symlink to `index.txt` (inside `pub`) and `pub/etc.txt` as a symlink to `/etc/hostname`. Request each in `naive` and in `safe` mode. Which are served, and why?
6. **Smallest crash.** By reasoning, not searching, write the shortest input that crashes version 1 of the parser, and show that version 2 rejects it.

```text
   +---------------------------+   pipe: the file's bytes    +-----------------------------------+
   | parent: trusted           | --------------------------> | child: parses untrusted bytes      |
   | opens files, owns secrets |                             | seccomp: read, write, exit_group   |
   | waits for the child       | <-------------------------- | answers with a count, nothing else |
   +---------------------------+   pipe: the result          +-----------------------------------+
        survives if the child is killed (SIGSYS)
```

**Independent challenge.** Privilege separation. Write a program that reads a file, forks a child, installs a seccomp allowlist (`read`, `write`, `exit_group` only) in the child, and has the child parse the file's bytes with version 2 of the notes parser and report the number of notes on a pipe. The parent waits and prints the child's answer. Then add a flag that makes the child *misbehave* (it tries to open a file after being sandboxed) and show that the child is killed by `SIGSYS` while the parent survives and says so.

**Documentation exercise.** The `prctl(2)` manual page says that `PR_SET_NO_NEW_PRIVS` cannot be unset once set, and that the setting is inherited by children and preserved across `execve`. Verify all three statements by experiment.

## Summary

- Security starts at the trust boundary: list what crosses it and who controls it.
- Zig's Debug and ReleaseSafe builds check bounds and overflow; ReleaseFast does not, and what a mistake does there is undefined behaviour (an `u8` that printed 204). Say what you mean (`+%`, `+|`, `@addWithOverflow`).
- NX, PIE with ASLR, RELRO, canaries and FORTIFY are visible in the file and checkable by a short program; each raises the cost of exploiting a bug without removing it, and a canary misses overwrites that stay short of it.
- Least privilege has layers: capabilities, `no_new_privs`, namespaces, a seccomp allowlist. They are cheap, and they work best when the program is designed to be sandboxed (privilege separation).
- Put the constraint in the interface: `openat2` with `RESOLVE_BENEATH`, a constant-time compare, slices and error unions.
- Fuzz parsers with simple properties and keep the crashing inputs.

## What to carry forward

- Project 4 (a restricted executable loader) applies §26.4 to a loader: what a loaded program may do after it starts.
- Project 6 (a reusable component) uses §26.5: its public interface is where misuse is made easy or hard.
- What this chapter did not do: cryptography beyond one comparison, kernel hardening, Secure Boot and measured boot, the Windows equivalents of every mechanism here, and anything about finding vulnerabilities in software that is not yours.
