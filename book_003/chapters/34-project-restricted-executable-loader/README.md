# Chapter 34 — Project 4: A Restricted Executable Loader

<!-- diagrams: 5 -->

**Prerequisites:** [Chapter 8, Executable Loading](../08-executable-loading/README.md) (the loader this project restricts), [Chapter 6, Virtual Memory](../06-virtual-memory/README.md), [Chapter 5, Processes and Threads](../05-processes-and-threads/README.md), and [Book 2, Chapter 15 (ELF Internals)](../../../book_002/chapters/15-elf-internals/README.md). Chapter 26 (systems security) is being written alongside this one; this project uses two of its tools (resource limits and a system-call filter) and teaches them from the manual, so it does not depend on it.

**By the end of this project you will have:**
- A **loader** in Zig that reads an ELF file, **validates** it against a small, written subset of the format, **refuses** everything else with a *named reason*, maps the segments, applies one kind of relocation, builds the initial stack, and starts the program in a child process under **resource limits** and a **system-call filter**.
- An **acceptance test** that runs *any* loader with the same command-line interface against a corpus of 11 programs and 28 deliberately broken files, and **controls**: loaders with one fault each that the test must reject.
- A design note that says what the loader promises, and what it does **not**.

This is the fourth capstone. [Chapter 8](../08-executable-loading/README.md) taught how a loader works by building one that accepts what the kernel would; this one asks the opposite question: **what should a loader refuse?** A loader is a parser for untrusted input that ends by jumping into it, so its value lies in the cases it turns down. **Work through the brief and the milestones first and write your own; the reference implementation (section 34.7) is for comparison.**

> **How this chapter was checked.** Zig 0.17.1; the guests are freestanding x86-64 Linux programs built by this chapter's `build.zig`; every output below is real and pinned by the prose test. The tests ran as an ordinary user on Linux 7.0 with seccomp available. Not tested: another kernel version, a kernel without seccomp, `AT_SECURE` programs, 32-bit programs, a loader run as `root`. The restrictions are **not a security boundary against a hostile program** (section 34.7 says exactly why).

## 34.1 The brief

Build an educational loader, `rload`, that:

1. **parses a restricted ELF subset** (section 34.2): 64-bit, little-endian, x86-64, either an executable at fixed addresses (`ET_EXEC`) or a position-independent executable (`ET_DYN`), no dynamic linker, no thread-local storage, at most four loadable segments;
2. **validates the required headers** and **explains every unsupported feature**: a refusal names the feature (a code such as `E_TLS`) and says in a sentence what was wrong;
3. **maps the supported segments** with the protections the file asks for, and zeroed memory for the part of a segment that has no file bytes;
4. **applies a limited set of relocations**: one type, `R_X86_64_RELATIVE`, which is all a static position-independent program needs;
5. **establishes an execution environment**: a stack with a guard page, `argc`/`argv`, an empty environment, a small auxiliary vector, and zeroed registers;
6. runs the program **restricted**: a CPU-time limit, an address-space limit, a limit on open files, and a **seccomp** system-call filter that allows a handful of calls and kills the program on any other.

No C, and **assembly only where Zig has no word for it**: the reference loader has one `asm` block (the three instructions that switch to the guest's stack and jump). The guests have one each too (the entry stub), and a one-line `asm` store in two of them where the compiler must not be allowed to reason the store away.

## 34.2 The specification

### The command line

```text
rload [--explain] [--policy=strict|none] [--cpu=SECONDS] [--mem=MIB] FILE [ARG...]
```

| option | meaning | default |
|---|---|---|
| `--explain` | do not run the program: print the plan (or the refusal) and stop | off |
| `--policy=strict` / `none` | the system-call filter | `strict` |
| `--cpu=N` | CPU-time limit in seconds | 5 |
| `--mem=N` | address-space limit in MiB | 256 |
| `FILE ARG...` | the program and its arguments; the guest's `argv[0]` is `FILE` exactly as given | |

### Exit statuses

| status | meaning |
|---|---|
| the guest's own | the program ran and exited |
| **2** | the loader was used wrongly (no file, an unknown option or policy) |
| **3** | the file was **refused**; the first line of standard error is `rload: refused: CODE: sentence` |
| **4** | the guest was **killed by a signal**; standard error says which: `rload: guest killed by signal N (NAME): reason` |
| **5** | the loader itself failed (the file cannot be opened, a mapping failed) |

With `--explain` a loadable file exits 0 and prints, as its last line, `rload: loadable`. A guest's own status can be 2, 3, 4 or 5 too: the table is the *loader's*, and the line on standard error is what tells them apart. (That is a weakness of this interface; your design note should say so.)

### The subset

A file is **accepted** when all of these hold; each rule that fails has its own code:

| code | the rule |
|---|---|
| `E_SIZE` | the file is at most 16 MiB |
| `E_TRUNC` | the file is as long as the headers say |
| `E_MAGIC` `E_CLASS` `E_DATA` `E_VERSION` | `\x7fELF`, 64-bit, little-endian, version 1 |
| `E_TYPE` | the type is `ET_EXEC` or `ET_DYN` |
| `E_MACHINE` | the machine is x86-64 |
| `E_PHENT` `E_PHNUM` | program headers are 56 bytes each, 1 to 16 of them |
| `E_PHTYPE` | every program header is of a type the loader knows |
| `E_INTERP` | there is no `PT_INTERP` (no dynamic linker) |
| `E_TLS` | there is no `PT_TLS` |
| `E_NLOAD` | there are 1 to 4 `PT_LOAD` segments |
| `E_SEGFILE` | each segment's file bytes are inside the file, and no more than its size in memory |
| `E_SEGALIGN` | each segment's address and file offset agree modulo the page size (4096) |
| `E_SEGRANGE` | addresses are at least 64 KiB (`ET_EXEC`), below 2^46, no segment over 64 MiB, the whole image at most 64 MiB |
| `E_WX` | no segment is both writable and executable, and the stack is not executable |
| `E_OVERLAP` | no two segments share a page |
| `E_ENTRY` | the entry point is inside an executable segment |
| `E_DYNAMIC` | the dynamic section, if any, asks only for a relocation table and symbol tables |
| `E_RELOC` `E_RELOCRANGE` | every relocation is `R_X86_64_RELATIVE` (or `NONE`), and writes inside a writable segment |

The corpus has one broken file for each code that a single damaged field can produce:

<!-- run: cat out/corpus/bad.json -->
```console
$ cat out/corpus/bad.json
{
 "arm64": "E_MACHINE",
 "below-64k": "E_SEGRANGE",
 "big-endian": "E_DATA",
 "elf32": "E_CLASS",
 "entry-outside": "E_ENTRY",
 "executable-stack": "E_WX",
 "header-only": "E_TRUNC",
 "huge-memsz": "E_SEGRANGE",
 "interp": "E_INTERP",
 "larger-than-16mib": "E_SIZE",
 "memsz-below-filesz": "E_SEGFILE",
 "misaligned": "E_SEGALIGN",
 "needs-library": "E_DYNAMIC",
 "no-load": "E_NLOAD",
 "no-phdrs": "E_PHNUM",
 "not-elf": "E_MAGIC",
 "overlapping": "E_OVERLAP",
 "phdrs-past-end": "E_TRUNC",
 "phentsize": "E_PHENT",
 "relocatable": "E_TYPE",
 "relocation-in-read-only": "E_RELOCRANGE",
 "segment-past-end": "E_SEGFILE",
 "tls": "E_TLS",
 "too-many-loads": "E_NLOAD",
 "unknown-phdr": "E_PHTYPE",
 "unsupported-relocation": "E_RELOC",
 "version-2": "E_VERSION",
 "writable-and-executable": "E_WX"
}
```

### What the guest sees

An `ET_EXEC` program is mapped where it says; an `ET_DYN` program at `0x10000000` (fixed, so that every run looks the same). It starts with the stack pointer at `argc`, then `argv[]`, a null, an **empty environment** and a null, then the auxiliary vector (`AT_PHDR`, `AT_PHENT`, `AT_PHNUM`, `AT_PAGESZ`, `AT_ENTRY`, `AT_SECURE`, `AT_RANDOM`), all registers zero.

```text
   address space of the guest                          the initial stack (grows down; sp is 16-byte aligned)

   0x00000000 +------------------+ unmapped            high addresses
              | (below 64 KiB:   |
              |  never mapped)   |                     +------------------------+
   0x00400000 +------------------+ <- ET_EXEC          | argument strings, then |
              | segment 0  r--   |    segments at      | 16 random bytes        |
              | segment 1  r-x   |    their own        +------------------------+
              +------------------+    addresses        | AT_NULL, 0             |
              ...                                      | AT_RANDOM ... AT_PHDR  |
   0x10000000 +------------------+ <- ET_DYN           +------------------------+
              | base + vaddr     |    placed here      | 0   (end of envp)      |
              | ... r-- r-x rw-  |                     | 0   (end of argv)      |
              +------------------+                     | argv[argc-1] ... argv[0]|
              ...                                      | argc                   |  <- rsp at entry
              +------------------+                     +------------------------+
              | guard page ----- | PROT_NONE           low addresses
              | stack 1 MiB      |   (an overflow is a segmentation fault, not a silent overwrite)
              +------------------+
```

### The restrictions

* **Resource limits** (`setrlimit`): `RLIMIT_CPU` = the `--cpu` seconds (the signal `SIGXCPU` at the limit, `SIGKILL` one second later); `RLIMIT_AS` = the `--mem` MiB; `RLIMIT_NOFILE` = 8; `RLIMIT_CORE` = 0.
* **The system-call filter** (`--policy=strict`): `read`, `brk`, `exit` and `exit_group` are allowed; `write` is allowed **for descriptors 1 and 2 only**; every other call kills the process (`SIGSYS`), and so does a call made through another architecture's convention. `--policy=none` installs no filter.

## 34.3 Milestones

Run the acceptance test after each; it says which check fails.

| | adds | taught in |
|---|---|---|
| M1 | read the file, check the header (`E_MAGIC` ... `E_MACHINE`), `--explain` | [Book 2, Chapter 15](../../../book_002/chapters/15-elf-internals/README.md) |
| M2 | the program headers: the rules of the table, one at a time, each with a unit test | [Chapter 8](../08-executable-loading/README.md) |
| M3 | map the segments and **run an `ET_EXEC` program** (`hello`, `exit7`, `bss`) | Chapters 6, 8 |
| M4 | the stack and `argv` (`args`) | Chapter 8 |
| M5 | `ET_DYN`: the base, the dynamic section, the relocations (`pie_rel_pie`) | [Book 2, Chapter 17](../../../book_002/chapters/17-linking-and-runtime-resolution/README.md) |
| M6 | a **child process**, and the exit status or the signal | Chapter 5 |
| M7 | the resource limits | the `setrlimit(2)` manual |
| M8 | the system-call filter | the `seccomp(2)` manual; section 34.7 |
| M9 | the documentation and the controls of your own | section 34.5 |

## 34.4 The test plan

Three layers:

1. **Unit tests** (`zig build test`): the parser (a minimal ELF is built in memory and broken one field at a time) and the filter (the BPF program is evaluated by a small interpreter in the test, so the policy is tested without a kernel).
2. **The acceptance test**, `accept.py LOADER CORPUS`: 76 checks (a program that must run, one that must be stopped, 28 files refused twice each: with `--explain` and without). It knows nothing about your code; the corpus is built by `mkcases.py` from the guests by damaging one field of a copy at a time.
3. **Controls**: **six loaders, built from the same sources with one deliberate fault each** (`-Dfault=...`), which the test must reject, and for the reason the fault is about:

| loader | the fault | the check that must fail |
|---|---|---|
| `rload-skip_reloc` | relocations are not applied | the position-independent program prints nothing it should |
| `rload-allow_wx` | the writable-and-executable check is off | the file with `RWE` is accepted and runs |
| `rload-no_seccomp` | no filter is installed | the forbidden system call is not killed |
| `rload-no_rlimit` | no limits are set | the endless loop and the memory hog are not stopped |
| `rload-wrong_exit` | the guest's exit status is replaced by 0 | `exit7` |
| `rload-keep_handlers` | the guest inherits the loader's signal handlers | a crash is reported as the loader's signal (section 34.7) |

```text
   guests (Zig, built by zig build)        mkcases.py                  the loader under test
  +--------------------------------+    +---------------+          +---------------------+
  | hello  args  exit7  bss  spin  | -> | good/  (11)   | -------> |  run / explain      |
  | hog  forbidden  badwrite crash |    | bad/   (28)   |          |  (any program that  |
  | pie_rel_pie  tlsuse  ...       |    | bad.json:     |          |   has the interface)|
  +--------------------------------+    | file -> code  |          +----------+----------+
                                        +---------------+                     |
                                                                   status, stdout, stderr
                                                                              v
                                              accept.py: 76 checks, each compares what it got with
                                              what the specification says: the exit status, the output,
                                              the first line of standard error, the time it took
```

<!-- run: python3 accept.py zig-out/bin/rload out/corpus --quiet -->
```console
$ python3 accept.py zig-out/bin/rload out/corpus --quiet
76 of 76 checks pass
ACCEPTED
```

<!-- run[1]: python3 accept.py zig-out/bin/rload-no_seccomp out/corpus --quiet -->
```console
$ python3 accept.py zig-out/bin/rload-no_seccomp out/corpus --quiet
FAIL  restrict: a forbidden system call kills the guest (strict policy)   status 0, stdout 'about to call getpid\ngetpid worked\n', stderr ''
FAIL  restrict: write to descriptor 5 kills the guest (strict policy)   status 0, stdout 'writing to fd 5\nwrite to fd 5 failed\n', stderr ''
74 of 76 checks pass
FAILED
```

<!-- run[1]: python3 accept.py zig-out/bin/rload-skip_reloc out/corpus --quiet -->
```console
$ python3 accept.py zig-out/bin/rload-skip_reloc out/corpus --quiet
FAIL  run: relocations   status 0 (want 0), stdout 'relocated: pointer table ok\n' (want 'relocated: alpha\nbeta\ngamma\npointer table ok\n'), stderr ''
75 of 76 checks pass
FAILED
```

(`rload-no_rlimit` is rejected too, but one of its failures is a timeout: the endless loop really runs for as long as the test waits, 15 seconds. The test runs each loader in its own process group and kills the group, so that the guest does not outlive it.)

## 34.5 The documentation requirement

Your loader's directory needs a `README` with: **how to build and run it**; **the subset** (what is accepted, what is refused, one line per code, plus anything *you* added); **the design** (the order of the steps in the child and why); **the restrictions** and what each one does and does **not** protect against; **what is not done**; **how it was tested** and what the tests cannot see. The last two are the ones that are usually missing.

## 34.6 Rubric

| criterion | points |
|---|---|
| The acceptance test passes | 30 |
| At least one **control of your own**, and the test shown rejecting it | 10 |
| Each refusal is a **named** reason with a sentence, and there is a unit test for each rule | 15 |
| The child's order of steps is justified (limits first, filter last) | 10 |
| The assembly is limited to what Zig cannot express, and explained | 5 |
| The design note states the limits of the restrictions honestly (section 34.7) | 20 |
| A `strace` of your loader running a guest, with the order of the system calls explained | 10 |

## 34.7 The reference implementation

Four source files, 867 lines, plus the guests. `elf.zig` has no system calls at all: it takes bytes and returns a *plan* or a *refusal*, so that the judgement is a pure function that can be tested with bytes assembled in the test:

<!-- listing: src/elf.zig:148-171 -->
```zig
pub fn parse_with(bytes: []const u8, check_wx: bool) Result {
    if (bytes.len > MAX_FILE) return refuse(.E_SIZE, bytes.len);
    if (bytes.len < 64) return refuse(.E_TRUNC, bytes.len);
    if (!std.mem.eql(u8, bytes[0..4], "\x7fELF")) return refuse(.E_MAGIC, 0);
    if (bytes[4] != 2) return refuse(.E_CLASS, bytes[4]);
    if (bytes[5] != 1) return refuse(.E_DATA, bytes[5]);
    if (bytes[6] != 1 or rd32(bytes, 20) != 1) return refuse(.E_VERSION, bytes[6]);
    const etype = rd16(bytes, 16);
    if (etype != 2 and etype != 3) return refuse(.E_TYPE, etype);
    const machine = rd16(bytes, 18);
    if (machine != 62) return refuse(.E_MACHINE, machine);
    const entry = rd64(bytes, 24);
    const phoff = rd64(bytes, 32);
    const phentsize = rd16(bytes, 54);
    const phnum = rd16(bytes, 56);
    if (phentsize != 56) return refuse(.E_PHENT, phentsize);
    if (phnum < 1 or phnum > 16) return refuse(.E_PHNUM, phnum);
    if (phoff > bytes.len or phoff + @as(u64, phnum) * 56 > bytes.len) return refuse(.E_TRUNC, phoff);

    var plan = Plan{ .kind = if (etype == 2) .exec else .dyn, .entry = entry, .phoff = phoff, .phnum = phnum };
    var dyn_vaddr: ?u64 = null;
    var dyn_size: u64 = 0;
    var phdr_seen: ?u64 = null;

```

```text
   bytes of the file
        |
        v
   header:  magic, class, data, version, type, machine, phentsize, phnum, "are the headers inside the file?"
        |
        v   pass 1: each program header alone        pass 2: the segments together        pass 3: the dynamic section
   +-----------------------------------------+    +--------------------------------+   +------------------------------+
   | PT_INTERP, PT_TLS, unknown types: refuse |    | overlap, total span, the entry |   | only a relocation table and  |
   | PT_LOAD: file bytes, alignment, W^X,     | -> | is in an executable segment,   |-> | symbol tables; every entry   |
   |   range                                  |    | where the program headers are  |   | RELATIVE, inside rw segments |
   +-----------------------------------------+    +--------------------------------+   +--------------+---------------+
                                                                                                        |
                                                                                           Plan  (or the first Refusal)
```

It works in three passes: (1) each program header on its own, (2) the segments together (overlap, the whole span, the entry), (3) the dynamic section and the relocations. After the third, **everything the loader will do later has been checked**: the code that maps, relocates and jumps never has to ask whether an offset is inside the file.

The child does its work in a deliberate order:

```text
   parent (rload)                               child (after fork)
  +---------------------------+                +----------------------------------------------+
  | open + map the file       |                | 1. reset signal handlers to the defaults     |
  | elf.parse: plan or refuse |   fork         | 2. set the limits       (before anything    |
  |   refused -> status 3     | ------------>  |                          is mapped)         |
  | wait4(child)              |                | 3. map the segments, copy the file bytes     |
  |   exited  -> its status   |                | 4. apply the relocations (segments still rw) |
  |   signal  -> message, 4   | <------------  | 5. set the final protections (mprotect)      |
  +---------------------------+  status        | 6. build the stack                           |
                                               | 7. no_new_privs, then the seccomp filter     |
                                               | 8. jump                                      |
                                               +----------------------------------------------+
```

<!-- listing: src/launch.zig:176-197 -->
```zig
pub fn child(bytes: []const u8, plan: *const elf.Plan, args: []const [*:0]const u8, limits: Limits) noreturn {
    if (config.fault != .keep_handlers) reset_signals(); // (the control loader keeps the inherited handlers)
    set_limits(limits);
    const base: u64 = if (plan.kind == .dyn) DYN_BASE else 0;
    map_segments(bytes, plan, base);
    relocate(plan, base);
    protect_segments(plan, base);
    const sp = build_stack(args, plan, base);
    install_filter(limits.policy);
    // There is no Zig for "set rsp and jump".  A fresh process has zeroed registers (rdx too: the psABI says it holds a function
    // for atexit), the stack pointer at argc, and nothing else of ours; this is the one place of the loader that is assembly.
    asm volatile (
        \\ movq %%rcx, %%rsp
        \\ xorl %%edx, %%edx
        \\ xorl %%ebp, %%ebp
        \\ jmpq *%%rax
        :
        : [entry] "{rax}" (base + plan.entry),
          [sp] "{rcx}" (sp),
    );
    unreachable;
}
```

The order is a rule, not an accident (exercise 3 shows it in `strace`): **the limits first**, so that nothing the loader maps escapes them; the relocations **before** the final protections, because the segment they write to is read-only afterwards; and **the filter last**, because the loader itself needs `mmap`, `mprotect` and `getrandom`, which the filter forbids.

### The filter

A seccomp filter is a program for the kernel's classic-BPF interpreter. The kernel runs it on every system call; the program sees a small structure (`struct seccomp_data`: the call number, the architecture, the instruction pointer and six arguments) and returns a verdict. Ours is 14 instructions:

<!-- listing: src/policy.zig:30-58 -->
```zig
pub fn strict(out: *[14]Insn) []const Insn {
    const KILL = 8; // positions in the program below
    const WCHECK = 9;
    const ALLOW = 13;
    // a jump from position `from` to position `to` is `to - from - 1` instructions forward
    const j = struct {
        fn to(from: u8, target: u8) u8 {
            return target - from - 1;
        }
    }.to;
    out.* = .{
        .{ .code = BPF_LD_W_ABS, .jt = 0, .jf = 0, .k = OFF_ARCH }, // 0
        .{ .code = BPF_JEQ_K, .jt = 0, .jf = j(1, KILL), .k = AUDIT_ARCH_X86_64 }, // 1
        .{ .code = BPF_LD_W_ABS, .jt = 0, .jf = 0, .k = OFF_NR }, // 2
        .{ .code = BPF_JEQ_K, .jt = j(3, ALLOW), .jf = 0, .k = nr(.read) }, // 3
        .{ .code = BPF_JEQ_K, .jt = j(4, ALLOW), .jf = 0, .k = nr(.brk) }, // 4
        .{ .code = BPF_JEQ_K, .jt = j(5, ALLOW), .jf = 0, .k = nr(.exit) }, // 5
        .{ .code = BPF_JEQ_K, .jt = j(6, ALLOW), .jf = 0, .k = nr(.exit_group) }, // 6
        .{ .code = BPF_JEQ_K, .jt = j(7, WCHECK), .jf = 0, .k = nr(.write) }, // 7: write goes to the descriptor check
        .{ .code = BPF_RET_K, .jt = 0, .jf = 0, .k = RET_KILL_PROCESS }, // 8
        .{ .code = BPF_LD_W_ABS, .jt = 0, .jf = 0, .k = OFF_ARG0 }, // 9: the first argument of write: the descriptor
        .{ .code = BPF_JEQ_K, .jt = j(10, ALLOW), .jf = 0, .k = 1 }, // 10
        .{ .code = BPF_JEQ_K, .jt = j(11, ALLOW), .jf = 0, .k = 2 }, // 11
        .{ .code = BPF_RET_K, .jt = 0, .jf = 0, .k = RET_KILL_PROCESS }, // 12
        .{ .code = BPF_RET_K, .jt = 0, .jf = 0, .k = RET_ALLOW }, // 13
    };
    return out;
}

```

<!-- run: ./zig-out/bin/rload --dump-policy -->
```console
$ ./zig-out/bin/rload --dump-policy
00: code=0x20 jt=0 jf=0 k=0x4
01: code=0x15 jt=0 jf=6 k=0xc000003e
02: code=0x20 jt=0 jf=0 k=0x0
03: code=0x15 jt=9 jf=0 k=0x0
04: code=0x15 jt=8 jf=0 k=0xc
05: code=0x15 jt=7 jf=0 k=0x3c
06: code=0x15 jt=6 jf=0 k=0xe7
07: code=0x15 jt=1 jf=0 k=0x1
08: code=0x06 jt=0 jf=0 k=0x80000000
09: code=0x20 jt=0 jf=0 k=0x10
10: code=0x15 jt=2 jf=0 k=0x1
11: code=0x15 jt=1 jf=0 k=0x2
12: code=0x06 jt=0 jf=0 k=0x80000000
13: code=0x06 jt=0 jf=0 k=0x7fff0000
```

```text
   0  load arch ------------------ not x86-64 ----------------------------------------> 8 KILL
   1  arch == x86-64 ?
   2  load nr
   3  nr == read       --> 13 ALLOW
   4  nr == brk        --> 13 ALLOW
   5  nr == exit       --> 13 ALLOW
   6  nr == exit_group --> 13 ALLOW
   7  nr == write      --> 9
   8  KILL (everything else)
   9  load args[0]  (the file descriptor of write)
  10  fd == 1 --> 13 ALLOW
  11  fd == 2 --> 13 ALLOW
  12  KILL
  13  ALLOW
```

<!-- run: zig test src/policy.zig 2>&1 | tail -2 -->
```console
$ zig test src/policy.zig 2>&1 | tail -2
3/3 policy.test.every jump stays inside the program...OK
All 3 tests passed.
```

<!-- run: zig test src/elf.zig 2>&1 | tail -2 -->
```console
$ zig test src/elf.zig 2>&1 | tail -2
3/3 elf.test.each segment is checked...OK
All 3 tests passed.
```

Look at what the guests do under it:

<!-- run: ./zig-out/bin/rload zig-out/bin/forbidden 2>&1; echo "status=$?" -->
```console
$ ./zig-out/bin/rload zig-out/bin/forbidden 2>&1; echo "status=$?"
about to call getpid
rload: guest killed by signal 31 (SIGSYS): a system call that the policy does not allow
status=4
```

<!-- run: ./zig-out/bin/rload --policy=none zig-out/bin/forbidden 2>&1; echo "status=$?" -->
```console
$ ./zig-out/bin/rload --policy=none zig-out/bin/forbidden 2>&1; echo "status=$?"
about to call getpid
getpid worked
status=0
```

### A bug that the control found

The first version reported a segmentation fault of the guest as `SIGSYS`. A Zig program's start-up code installs signal handlers for `SIGSEGV`, `SIGBUS`, `SIGILL` and `SIGFPE` that print a stack trace and abort. The child was a copy of the loader (`fork` copies the handlers), so when the *guest* crashed the kernel ran the *loader's* handler, which made system calls (`write`, `rt_sigaction`, `tgkill`) that the filter forbids; the process died of `SIGSYS`, and the report named the wrong cause. `execve` avoids this by resetting every handler to the default; a loader that does not `exec` must do it itself:

<!-- listing: src/launch.zig:161-174 -->
```zig
fn reset_signals() void {
    var n: u32 = 1;
    while (n < 65) : (n += 1) {
        if (n == 9 or n == 19) continue; // SIGKILL and SIGSTOP cannot be changed
        const sig: linux.SIG = @enumFromInt(n);
        var old: linux.Sigaction = undefined;
        if (linux.errno(linux.sigaction(sig, null, &old)) != .SUCCESS) continue;
        const addr = @intFromPtr(old.handler.handler);
        if (addr == 0 or addr == 1) continue; // SIG_DFL or SIG_IGN
        var dfl: linux.Sigaction = .{ .handler = .{ .handler = linux.SIG.DFL }, .mask = linux.sigemptyset(), .flags = 0 };
        _ = linux.sigaction(sig, &dfl, null);
    }
}

```

`rload-keep_handlers` is the fault re-introduced, and the check `restrict: a crashing guest is reported as SIGSEGV` is the one that rejects it. The test existed *because* of this bug: it was added after the symptom was seen.

### What the restrictions are not

**This is not a security boundary against a hostile program.** Say so in your design note, with the reasons:

* The guest runs in a **copy of the loader's address space** (`fork` copies it; nothing unmaps the loader's code, data and the file it read). The guest cannot reach the *parent's* memory, but it can read the copy's, including the bytes of the file the loader mapped and its own stack. Unmapping the leftovers (reading `/proc/self/maps` and unmapping what is not the guest's) is the exercise-sized step that this project does not take.
* The limits count **virtual** address space (`RLIMIT_AS`) and CPU time. They do not limit disk, network or the number of processes (the filter, by forbidding `fork`, `clone` and `socket`, does that in this policy: `--policy=none` has none of it).
* The filter is an **allow-list of five calls**. It is easy to make it longer; every call added is attack surface. `write` to descriptors 1 and 2 is a policy about *this loader's* guests, not a general one.
* Nothing stops a guest from using the CPU (until the limit), or from the loader's own bugs: the parser is about 130 lines of integer arithmetic on attacker-controlled fields, tested here with a fixed corpus and unit tests, **not fuzzed**.

## 34.8 Guided exercises

Solutions: [`../../exercises/solutions/ch34/`](../../exercises/solutions/ch34/) (spoilers); `check_ch34.py` re-derives every answer.

1. **Ask the loader to explain.** Run `--explain` on `hello`, on `pie_rel_pie` and on `/bin/true`. What kind of file is each, how many segments, how many relocations? Why is `/bin/true` refused?
2. **Match refusals to causes.** For `writable-and-executable`, `interp`, `tls`, `misaligned` and `relocatable`, use `readelf` to find the field the refusal is about.
3. **The order of the steps.** Run the loader on `hello` under `strace -f` and list the child's system calls in order. Which are the resource limits? Which comes just before the guest's first `write`, and why must it be that one?
4. **Read the filter.** Decide by hand what the 14 instructions answer for `read`, `write(1)`, `write(2)`, `write(5)`, `getpid`, `exit_group`, and a call through the 32-bit convention; check against the loader's own `--dump-policy` and against the kernel (`forbidden`, `badwrite`).
5. **The address-space limit.** `hog` asks for 512 MiB of heap without touching it. For which `--mem` values is it refused? Why is the answer not "any limit below 512"?

## 34.9 Independent challenge: RELRO

Position-independent programs carry a **`PT_GNU_RELRO`** header: "this part of the writable segment may be made read-only once the relocations have been applied". Today the loader tolerates the header and ignores it. Make the loader **honour it**, and show that it works with the guest `relro_pie`, which writes into a table that the header covers: under the reference loader the write succeeds; under yours the guest must be killed with `SIGSEGV`. The acceptance test must still accept the loader.

## 34.10 Documentation exercise: when may a process install a seccomp filter?

Read `seccomp(2)` (Linux man-pages), the paragraph on `SECCOMP_SET_MODE_FILTER`, and state the condition for an unprivileged process. Then prove it with a program: install a filter that allows everything, with and without the precondition, and report the return value and `errno`.

## 34.11 What is and is not covered

- **Not done:** `PT_GNU_RELRO` (the challenge), the stack protections (`PT_GNU_STACK` is only checked for execute permission), 32-bit programs, shared libraries and a dynamic linker (that is [Chapter 9](../09-dynamic-linking-and-runtime/README.md)'s subject), a thread pointer (so no TLS), signals delivered to the guest in a useful way (it has no `rt_sigreturn` in the policy), `execve` of another program, `ptrace`, user namespaces.
- **Version-dependent:** the seccomp numbers are x86-64 Linux's (`read` is 0, `write` 1, `brk` 12, `exit` 60, `exit_group` 231). The man page is the one installed here (`man 2 seccomp`); Chapter 26's treatment of security (written alongside this chapter) is not relied on.
- **Machine-dependent:** timings. The CPU-limit check allows 10 seconds for a limit of 1.

## Summary

- A loader is a **parser with a jump at the end**. Write the parser as a pure function of bytes, give every refusal a **name**, and test each rule on its own with a file broken in exactly that one way.
- **Order matters** in the child: limits first, filter last, relocations before the final protections. Put the reason next to each step.
- A **seccomp filter** is a small program; read it as one, check the **architecture** before the call number, and allow as little as possible. It restricts what the guest can *ask the kernel*, not what it can *read from memory it already has*.
- **`fork` is not `exec`**: the child inherits handlers, mappings and descriptors. The loader had to reset the signals itself.
- A test is believed when it has **rejected** something: six loaders with one fault each, and the check that caught the real bug was added after the bug was seen.

## What to carry forward

[Chapter 35](../35-project-bootable-bare-metal-program/README.md) removes the operating system altogether: the loader there is the machine's firmware, and the program is a kernel. [Chapter 36](../36-project-reusable-systems-component/README.md) is about interfaces other people will depend on, where "refuse with a named reason" becomes "return a documented error".
