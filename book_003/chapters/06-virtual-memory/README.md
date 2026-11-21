# Chapter 6 — Virtual Memory

<!-- diagrams: 6 -->

**Prerequisites:** [Book 1, Chapter 14](../../../book_001/chapters/14-dynamic-memory/README.md) (memory from the operating system), [Book 2, Chapter 15](../../../book_002/chapters/15-elf-internals/README.md) (ELF segments), [Chapter 5](../05-processes-and-threads/README.md) of this book (`fork`, `wait4`, signals, `/proc`). Zig 0.17.1, Linux x86-64, no libc.

**By the end of this chapter you can:**
- Explain what a virtual address is, how the processor turns it into a physical one, and what the kernel puts in the tables.
- Read `/proc/PID/maps` and say what each mapping is, and find which mapping holds a given address.
- Show that memory is promised first and provided on first touch (demand paging), by counting pages and page faults.
- Change page permissions with `mprotect`, take the resulting fault in a handler, and explain write-xor-execute.
- Show copy-on-write, step by step, from the page table's point of view.
- Share memory between processes (`MAP_SHARED`, `memfd`) and map a file.
- Reserve address space without using memory, and commit it as a program grows.
- Build a memory-inspection tool (`vmmap`) that reads the kernel's own account of a process.

## 6.1 Two kinds of address

The addresses a program uses are not the addresses of the memory chips. Every load, store and instruction fetch uses a **virtual address**; the processor's memory-management unit (MMU) translates it, on every access, to a **physical address** using tables the kernel builds and the processor reads. Each process has its own tables, so each has its own address space: the same virtual address `0x1000000` means different memory (or nothing) in two different processes.

```text
     process A                         the kernel's tables                  physical memory
   virtual addresses                   (one set per process)                (shared by everyone)
   +---------------------+                                                 +-------------------+
   | 0x0000  (unmapped)  |                                                 |  frame 0          |
   | 0x1000  code        |--->  page table A:  0x1000 -> frame 9    ---->   |  ...              |
   | 0x4000  data        |--->                 0x4000 -> frame 3    ---->   |  frame 3  (A data)|
   | 0x7ff.. stack       |--->                 ...                          |  ...              |
   +---------------------+                                                  |  frame 9  (A code)|
                                                                            |  ...              |
     process B                                                              |  frame 17 (B data)|
   +---------------------+                                                  |  frame 21 (libc)  | <--- A and B both
   | 0x4000  data        |--->  page table B:  0x4000 -> frame 17   ---->   |  ...              |      map it
   | 0x9000  libc        |--->                 0x9000 -> frame 21   ---->   +-------------------+
   +---------------------+      A's libc page is also frame 21: one copy in memory, in both address spaces
```

Memory is managed in fixed units called **pages**: 4,096 bytes on x86-64 Linux. The tables map whole pages: a virtual page to a physical **frame**, with permissions (read, write, execute, user/kernel). A virtual page with no entry is **unmapped**: touching it raises a **page fault**, the processor's way of saying "I cannot translate this" and handing control to the kernel.

On x86-64 the translation is a walk through four levels of tables. A 48-bit virtual address is cut into four 9-bit indexes and a 12-bit offset:

```text
   bits 47..39    38..30     29..21     20..12      11..0
   +----------+----------+----------+----------+------------+
   | PML4 idx | PDPT idx |  PD idx  |  PT idx  |   offset   |   the 12-bit offset is the byte inside the 4 KiB page
   +-----+----+-----+----+-----+----+-----+----+------------+
         |          |          |          |
   CR3 --> PML4 ---> PDPT ---> PD ---> PT ---> frame number  + offset = physical address
          (512 entries of 8 bytes each: one table is exactly one page)
```

The processor caches recent translations in the TLB, so the walk is rare in practice. I do not build page tables in this chapter; it works with what a user process can observe of them.

> **Look it up.** Intel SDM volume 3A, chapter 4, "Paging" ([`reference/manuals/vendor/intel-sdm.pdf`](../../../reference/manuals/vendor/intel-sdm.pdf), a preservation copy; the four-level walk for 4 KiB pages is described there). `man 5 proc` describes `/proc/PID/maps`, `smaps`, `pagemap`; the kernel's own account of `pagemap` is `Documentation/admin-guide/mm/pagemap.rst` in the Linux source tree (not in this repository).

This chapter's code is a small library, `src/vm.zig`, and five programs:

| Program | Sections | What it shows |
|---|---|---|
| `vmmap` | 6.2, 6.3, 6.15 | the inspection tool: mappings, summaries, one address, page flags |
| `layout` | 6.4 | where the program's own code, constants, variables, heap, mappings and stack live |
| `demand` | 6.5 to 6.8 | demand paging, `mprotect`, a page-fault handler, write-xor-execute |
| `cow` | 6.9 | copy-on-write, step by step |
| `shared` | 6.10 to 6.11 | shared and private mappings, `memfd`, a mapped file |

## 6.2 The map of an address space: `/proc/PID/maps`

The kernel keeps, for each process, a list of **mappings** (called VMAs, virtual memory areas): ranges of addresses with one set of permissions and one backing (a file, or nothing). `/proc/PID/maps` prints that list. A line looks like

```text
   1029000-1254000  r-xp  0002c6000  fd:01 1234  /path/to/program
   ^start    ^end   ^perms ^offset into the file  ^device, inode      ^name (empty for anonymous memory)
```

The four permission letters are read, write, execute, and `p` (private: a write is copied) or `s` (shared: a write goes to the same memory for everyone who maps it, §6.10). The parser is the first function of the library:

<!-- listing: src/vm.zig:34-54 -->
```zig
/// One line of /proc/PID/maps:  `5589b5e00000-5589b5e22000 r-xp 00001000 fd:01 1234   /path/to/file`
pub fn parseLine(line: []const u8) !Region {
    var it = std.mem.tokenizeScalar(u8, line, ' ');
    const range = it.next() orelse return error.BadMaps;
    const dash = std.mem.indexOfScalar(u8, range, '-') orelse return error.BadMaps;
    const perms = it.next() orelse return error.BadMaps;
    if (perms.len != 4) return error.BadMaps;
    const offset = it.next() orelse return error.BadMaps;
    _ = it.next() orelse return error.BadMaps; // device
    const inode = it.next() orelse return error.BadMaps;
    // the name is the rest of the line after the inode, and may contain spaces
    const rest = line[it.index..];
    return .{
        .start = try std.fmt.parseInt(usize, range[0..dash], 16),
        .end = try std.fmt.parseInt(usize, range[dash + 1 ..], 16),
        .perms = perms[0..4].*,
        .offset = try std.fmt.parseInt(u64, offset, 16),
        .inode = try std.fmt.parseInt(u64, inode, 10),
        .name = std.mem.trim(u8, rest, " "),
    };
}
```

The name can contain spaces, which is why the parser takes everything after the inode. A mapping's **kind** is not a kernel concept: the kernel does not know "text" from "data". `kindOf` is the usual reading: executable means code, `[heap]` and `[stack]` are named by the kernel, a writable file-backed region is initialized data, a read-only file-backed region is constants, and no name means anonymous memory:

<!-- listing: src/vm.zig:78-89 -->
```zig
/// What a region is for, from its permissions and name (the kernel does not label text and data: this is the usual reading).
pub fn kindOf(r: Region) Kind {
    if (std.mem.eql(u8, r.name, "[heap]")) return .heap;
    if (std.mem.eql(u8, r.name, "[stack]")) return .stack;
    if (std.mem.eql(u8, r.name, "[vdso]") or std.mem.eql(u8, r.name, "[vvar]") or std.mem.eql(u8, r.name, "[vsyscall]")) return .vdso;
    if (r.name.len > 0 and r.name[0] == '[') return .other;
    if (r.executable()) return .text;
    if (r.name.len == 0) return .anon;
    if (r.writable()) return .data;
    if (r.readable()) return .rodata;
    return .other;
}
```

## 6.3 `vmmap`: the inspection tool

`vmmap` is the chapter's milestone (§6.15 completes it). It prints every mapping of a process (itself by default, or a pid):

<!-- expect: ./zig-out/bin/vmmap self | head -1 => SIZE-KB -->

<!-- run: ./zig-out/bin/vmmap self | head -1 -->
```console
$ ./zig-out/bin/vmmap self | head -1
START        END          PERM  SIZE-KB  KIND   NAME
```

The rest of the table depends on the machine, the path and the address-space randomization, so I do not pin it. From one run on this machine, the first rows were the program's own file, mapped in pieces:

```text
START        END          PERM  SIZE-KB  KIND   NAME
1000000      1001000      r--p        4  rodata .../zig-out/bin/vmmap
1001000      1029000      r--p      160  rodata .../zig-out/bin/vmmap
1029000      1254000      r-xp     2220  text   .../zig-out/bin/vmmap
1254000      12bb000      rw-p      412  data   .../zig-out/bin/vmmap
12bb000      12bc000      rw-p        4  anon
7c3d55ec0000 7c3d55ec8000 rw-p       32  anon
...
7ffcf942a000 7ffcf9472000 rw-p      288  stack  [stack]
```

(That was a Debug build. The chapter builds with `ReleaseSafe` by default; the numbers differ, the shape is the same.) Two things to see: the file is mapped **once per segment**, with the permissions of the ELF program headers (Book 2, Chapter 15: read-only headers and constants, code, writable data), and the last mapping is the stack, 288 kB here although the limit is 8 MB: it grows on demand (§6.8).

`--where ADDR` answers "what is this address?", a question you ask constantly when debugging. Address 0 is never mapped, which is why a null pointer faults:

<!-- expect: ./zig-out/bin/vmmap --where 0 self => 0x0: not mapped -->

<!-- run: ./zig-out/bin/vmmap --where 0 self -->
```console
$ ./zig-out/bin/vmmap --where 0 self
0x0: not mapped
```

## 6.4 Where things live: `layout`

`layout` prints one address from each kind of memory of the running program and asks `/proc/self/maps` which mapping holds it:

<!-- run: ./zig-out/bin/layout -->
```console
$ ./zig-out/bin/layout
WHAT      KIND   PERM  MAPPING NAME
code      text   r-xp  layout
rodata    rodata r--p  layout
data      data   rw-p  layout
bss       anon   rw-p
brk heap  heap   rw-p  [heap]
mmap      anon   rw-p
stack     stack  rw-p  [stack]
program image < heap < mmap < stack: true
```

Read it top to bottom. The code is in an executable, read-only mapping. The constant table is in a read-only mapping. The initialized variable is in a writable mapping backed by the file. The `bss` (variables that start as zeros) has no bytes in the file at all: the kernel supplies zeroed pages, so it shows up as an **anonymous** mapping. The heap (`[heap]`) is what `brk` manages: the kernel keeps one "program break", and moving it up by a page created the `[heap]` mapping you see (the program called `brk` for that). The `mmap` row is an anonymous mapping of the kind `malloc` and Zig's page allocator ask for. The stack is last and highest. The final line says the order of the groups is program image, heap, mapped memory, stack:

<!-- expect: ./zig-out/bin/layout => program image < heap < mmap < stack: true -->

```text
   high addresses
   +------------------------------+ 0x7ffc.......000
   | stack   (grows down)         |  [stack]    rw-p   a local variable is here
   +------------------------------+
   | mmap region (grows down)     |  anonymous / libraries / files
   +------------------------------+
   | ... unmapped (huge gap) ...  |
   +------------------------------+
   | heap    (grows up, brk)      |  [heap]     rw-p
   +------------------------------+
   | bss     zero-filled          |  anon       rw-p
   | data    initialized          |  file       rw-p
   | rodata  constants            |  file       r--p
   | code                         |  file       r-xp
   +------------------------------+ 0x1000000 (a non-position-independent program: where the linker put it)
   low addresses, then the unmapped page 0
```

> **Look it up / what I measured.** Zig 0.17.1's Debug build did *not* put the constant table in `.rodata`: `nm` listed `layout.table` as `d` (writable data) and `/proc/self/maps` put it in an `rw-p` region. The `ReleaseSafe` build puts it in `.rodata` (`r--p`), and the zeroed array in `.bss`. That is why this chapter's `build.zig` defaults to `ReleaseSafe`: I wanted the layout the book describes, with the safety checks left on. (In Zig 0.17.1, `standardOptimizeOption(.{ .preferred_optimize_mode = ... })` only takes effect with `-Drelease`, so the build file chooses the default itself.)

**Address-space layout randomization (ASLR).** Run the program three times and print the address of a stack variable: with ASLR (the kernel's `randomize_va_space` is 2 on Ubuntu) the stack, the `mmap` region and the heap start at a random place each time, so an attacker cannot hard-code them. Under `setarch -R` (which turns randomization off for one program) the three runs agree:

<!-- expect: for i in 1 2 3; do ./zig-out/bin/layout --stack; done | sort -u | wc -l => 3 -->
<!-- expect: for i in 1 2 3; do setarch x86_64 -R ./zig-out/bin/layout --stack; done | sort -u | wc -l => 1 -->

<!-- run: for i in 1 2 3; do ./zig-out/bin/layout --stack; done | sort -u | wc -l -->
```console
$ for i in 1 2 3; do ./zig-out/bin/layout --stack; done | sort -u | wc -l
3
```
<!-- run: for i in 1 2 3; do setarch x86_64 -R ./zig-out/bin/layout --stack; done | sort -u | wc -l -->
```console
$ for i in 1 2 3; do setarch x86_64 -R ./zig-out/bin/layout --stack; done | sort -u | wc -l
1
```

The first line is the number of *different* stack addresses in three runs; the second is the same with randomization off. (The first says 3 because the kernel randomizes on this machine; on a machine with randomization disabled it would say 1.) The program image above did not move in either case: this program is linked at a fixed address (not position-independent), which is why it is at `0x1000000` in every run. A position-independent program is moved too.

## 6.5 Memory is promised first: demand paging

`mmap` of 16 pages of anonymous memory returns at once, whatever the size, and uses essentially no memory. The kernel only records "this range is read-write and zero-filled". The first touch of each page faults; the kernel finds a free frame, fills it with zeros, fills in the page-table entry, and the instruction runs again. All of that is invisible to the program, except in two counters: **`getrusage`'s page-fault count** and the **pagemap** flags.

```text
   mmap(16 pages)        write m[0]                 write m[4096]               ...
   +----------------+    +----------------+         +----------------+
   | page 0  absent |    | page 0 PRESENT | <-- 1   | page 0 present |
   | page 1  absent | -> | page 1  absent | ----->  | page 1 PRESENT | <-- 2
   | ...            |    | ...            |         | ...            |
   +----------------+    +----------------+         +----------------+
   resident pages: 0     resident: 1                resident: 2        each first touch = one minor page fault
```

`demand` does it and counts:

<!-- listing: src/demand.zig:62-72 -->
```zig
    const pages = 16;
    const m = try sys.mmap(pages * ps, .{ .READ = true, .WRITE = true }, .{ .TYPE = .PRIVATE, .ANONYMOUS = true }, -1, 0);
    defer sys.munmap(m);
    const base = @intFromPtr(m.ptr);
    try out.print("1. mapped {d} pages ({d} bytes); pages in memory: {d}\n", .{ pages, m.len, try vm.residentPages(base, m.len) });
    const f0 = vm.faults();
    for (0..4) |i| m[i * ps] = 1; // touch four different pages
    const f1 = vm.faults();
    try out.print("   wrote one byte in each of 4 pages: pages in memory: {d}; page faults taken: at least 4: {}\n", .{ try vm.residentPages(base, m.len), f1.minor - f0.minor >= 4 });
    try out.print("   all of them minor faults (no disk): {}\n", .{f1.major == f0.major});

```

<!-- expect: ./zig-out/bin/demand => mapped 16 pages (65536 bytes); pages in memory: 0 -->

<!-- run: ./zig-out/bin/demand | sed -n 1,3p -->
```console
$ ./zig-out/bin/demand | sed -n 1,3p
1. mapped 16 pages (65536 bytes); pages in memory: 0
   wrote one byte in each of 4 pages: pages in memory: 4; page faults taken: at least 4: true
   all of them minor faults (no disk): true
```

The "pages in memory" count comes from `pagemap` (`vm.residentPages`): one 64-bit word per page of the address space, read from `/proc/self/pagemap`; bit 63 says "present". The page-fault count is not pinned to a number because a real program takes faults for other reasons; the test checks "at least 4". All four are **minor** faults, meaning no disk was involved; a **major** fault reads from storage (a file page that is not in the page cache, or swap).

The flags in a pagemap entry that a process may read about itself are: present, swapped, "file page or shared anonymous", **exclusively mapped** (only this process maps the page: §6.9 uses it), soft-dirty. The physical frame number is there too, but the kernel reads it as zero unless the reader has privilege (`CAP_SYS_ADMIN`): I read the entry on an unprivileged account and it was zero. A process can see *whether* a page is in memory but not *where*.

## 6.6 Permissions: `mprotect`

Every page has permissions in its page-table entry, and the processor checks them on every access. `mprotect` changes them for a range. Making one page in the middle of a mapping `PROT_NONE` splits the single mapping into three (the kernel can have only one set of permissions per mapping):

```text
   before:   [ 16 pages, rw-p                                           ]   1 mapping
   after:    [ pages 0-1 rw-p ][ page 2 ---p ][ pages 3-15 rw-p        ]   3 mappings
```

<!-- expect: ./zig-out/bin/demand => after mprotect(page 2, PROT_NONE): 3 -->

<!-- run: ./zig-out/bin/demand | sed -n 4p -->
```console
$ ./zig-out/bin/demand | sed -n 4p
2. mappings covering the 16 pages: 1; after mprotect(page 2, PROT_NONE): 3
```

That is also why a program that makes many small `mprotect` changes can run into the kernel's limit on the number of mappings per process (`vm.max_map_count`, 1,048,576 on this machine).

## 6.7 A page-fault handler of your own

Touching a `PROT_NONE` page raises a fault the kernel cannot resolve. It turns it into the signal `SIGSEGV` for the process. If the program has a handler (installed with `SA_SIGINFO`), the kernel passes the **faulting address** in the signal information. A handler that fixes the cause and returns makes the faulting instruction run again, this time successfully:

<!-- listing: src/demand.zig:11-16 -->
```zig
// Runs when the CPU reports a page fault the kernel cannot resolve by itself. The kernel tells us the faulting address in
// siginfo; we open the page (mprotect is a plain system call, safe in a handler) and return: the instruction that faulted runs again.
fn onSegv(_: linux.SIG, info: *const linux.siginfo_t, _: ?*anyopaque) callconv(.c) void {
    fault_addr.store(@intFromPtr(info.fields.sigfault.addr), .monotonic);
    _ = linux.mprotect(@ptrFromInt(guard_page), sys.pageSize(), .{ .READ = true, .WRITE = true });
}
```

The main program protects page 5, writes to it, and the handler opens it:

<!-- expect: ./zig-out/bin/demand => the handler saw address page-base+100 -->

<!-- run: ./zig-out/bin/demand | sed -n 5p -->
```console
$ ./zig-out/bin/demand | sed -n 5p
3. a write to a PROT_NONE page: the handler saw address page-base+100 (we wrote at +100); the retried write gave 77
```

This is a toy of how real runtimes use faults: a garbage collector that write-protects old objects to find out which were modified, a database that maps a file and loads pages on first access, a "guard page" below a thread stack. The rules are strict. The handler runs in the middle of whatever the program was doing: it may call only functions that are safe in a signal handler (Chapter 5, §5.11). `mprotect` is a plain system call, so it is.

> **What I noticed.** Zig's start-up code installs its own handlers for `SIGSEGV` and `SIGBUS` (in a safe build): without one of mine, a bad access prints a message and a stack trace and ends the process with `SIGABRT`, not `SIGSEGV`. The child processes below put the default action back first, so that the kernel's signal reaches the parent unchanged.

## 6.8 Write xor execute, and the stack

Three children, three outcomes:

<!-- expect: ./zig-out/bin/demand => write a ret, make it read-exec, call it: the child exited with status 0 -->

<!-- run: ./zig-out/bin/demand | sed -n 6,8p -->
```console
$ ./zig-out/bin/demand | sed -n 6,8p
4. write to PROT_NONE: the child was killed by signal 11 (SEGV)
   jump into a read-write page: the child was killed by signal 11 (SEGV)
   write a ret, make it read-exec, call it: the child exited with status 0
```

1. **A write to a `PROT_NONE` page**: killed by signal 11.
2. **A jump into a page that is readable and writable but not executable**: the processor refuses the instruction fetch (the page-table entry's "no-execute" bit, NX), and the kernel delivers `SIGSEGV`: the same signal for a different reason. A buffer overflow that puts machine code in a buffer then cannot run it.
3. **Write a `ret` instruction (byte `0xC3`), switch the page to read-and-execute, call it**: it works, and returns. Code generators (JIT compilers) do exactly this. The rule they follow is **W xor X**: a page is writable *or* executable, never both at once, switching with `mprotect` in between.

The **stack** is the one mapping that grows by itself. The kernel maps a small region below the top; when the stack pointer goes lower and touches an unmapped page just below the stack, the kernel extends the mapping (up to the `RLIMIT_STACK` limit, 8 MB by default) and continues. Beyond the limit the fault becomes `SIGSEGV`: a stack overflow. Exercise 2 catches one, which needs a trick: the handler cannot run on the stack that just overflowed, so it needs an **alternate signal stack** (`sigaltstack`, with `SA_ONSTACK`).

## 6.9 Copy-on-write

A `fork` has to give the child a copy of the parent's whole address space. Copying 64 MiB at every `fork` would be absurd, since the child usually calls `execve` and throws it away. So the kernel copies **the page tables, not the pages**: parent and child point at the same frames, and every writable page is marked read-only in both. The first write to a shared page faults; the kernel allocates a new frame, copies the 4 KiB, and points the writer's entry at the copy, writable again.

```text
   before fork           after fork (nothing copied)            after the child writes to the page
   +--------+            +--------+   +--------+                +--------+   +--------+
   | parent |            | parent |   | child  |                | parent |   | child  |
   | page ---->frame F   | page ----+ | page ----+              | page ---->F  | page ---->F'
   +--------+  (value 42)+--------+ |  +--------+ |              +--------+ 42  +--------+ 99
                                     v             v                      (copy made at the write)
                                  frame F   <------+
                                  both entries read-only; F is mapped by two processes
```

`cow` shows it with the pagemap's "exclusively mapped" flag. The parent and the child take turns (two pipes pass a token so the output order is fixed):

<!-- run: ./zig-out/bin/cow -->
```console
$ ./zig-out/bin/cow
parent before fork     : value 42, page mapped only by this process: true
child  after fork      : value 42, page mapped only by this process: false
parent after fork      : value 42, page mapped only by this process: false
child  after its write : value 99, page mapped only by this process: true
child  the write caused a page fault: true
parent after child wrote: value 42, page mapped only by this process: true
```

Read the lines in order. **Before the fork** the page is mapped by one process: exclusive. **After the fork** both processes see value 42 and the flag says the page is *not* exclusive: it is mapped twice. **The child writes 99**: the write faulted (the program checks the fault counter), the child now has its own copy, so for the child the page is exclusive again, and the parent still reads 42. And in the last line the parent's page is exclusive again too, because the child's mapping of the original frame is gone: only the parent maps it now. (The kernel therefore does not even need to copy for the parent: if the parent writes after the child has left, there is nothing to copy.)

The numbers that make copy-on-write worth it come from exercise 4: a parent that has touched 64 MiB (16,384 pages), forks a child that writes to a tenth of the pages, and the child takes at least 1,638 page faults and far fewer than 16,384; the pages it does not write are never copied.

## 6.10 Shared memory

`MAP_PRIVATE` gives copy-on-write. `MAP_SHARED` gives the same memory to everyone who maps it: a write by any of them is visible to all. The first experiment in `shared` makes one page each way, forks, lets the child write 2 where the parent wrote 1, and asks the parent what it sees:

<!-- run: ./zig-out/bin/shared | sed -n 1,2p -->
```console
$ ./zig-out/bin/shared | sed -n 1,2p
1. MAP_PRIVATE: the parent wrote 1, the child wrote 2; the parent now reads 1
1. MAP_SHARED : the parent wrote 1, the child wrote 2; the parent now reads 2
```

A private mapping is isolated (the parent still reads 1); a shared one is not (2). Shared memory is the fastest way to move data between processes: no copy, no system call per message; the price is that the processes must synchronize themselves (a futex in the shared page works across processes, if it is not marked "private": Chapter 5, §5.8 used the private form).

An anonymous shared mapping can only be shared with descendants (the mapping is inherited by `fork`). To share between unrelated processes, map a **file**, or an anonymous file made with `memfd_create`, whose descriptor can be passed to another process (a Unix-domain socket can carry a descriptor to another process; a later chapter on interprocess communication covers it). The second experiment maps one `memfd` twice in the same process. The two mappings are at different virtual addresses and show the same byte, which is exactly what happens between processes:

<!-- run: ./zig-out/bin/shared | sed -n 3p -->
```console
$ ./zig-out/bin/shared | sed -n 3p
2. two mappings of one memfd are at different addresses (true) and show the same byte: Z
```

```text
   process A                   page cache / memfd page            process B
   +------------------+        +--------------------+        +------------------+
   | 0x7f10..000  ----+------> |  "Z..."  (one      | <------+---- 0x7f90..000   |   different virtual
   +------------------+        |   physical frame)  |        +------------------+   addresses, one frame
                               +--------------------+
```

## 6.11 Mapping a file

`mmap` of a file makes the file's bytes memory: the page cache page that holds the data is mapped into the address space, and reads fault it in from disk as needed. A **shared** mapping writes to that page: the file changes, with no `write` call. A **private** mapping copies on the first write, so the file does not change:

<!-- run: ./zig-out/bin/shared | sed -n 4p -->
```console
$ ./zig-out/bin/shared | sed -n 4p
3. file says "hello"; after sh[0] = 'J' through MAP_SHARED it says "Jello"; the private mapping still shows Pe (its own copy)
```

Three consequences worth knowing. A mapped file is read with no copy through the kernel's buffer, which is why `mmap` is a fast way to read a large file in place (exercise 5 counts the lines of a file that way). Memory that the kernel can re-read from a file is **clean**: it can be dropped under memory pressure and re-faulted later, unlike anonymous memory, which needs swap. And a mapped file that is shortened by someone else while mapped makes access past the new end raise `SIGBUS`, not `SIGSEGV`; the documentation exercise tests that.

## 6.12 Reserving without using: address space is not memory

On a 64-bit machine the address space is vast (128 TiB for user space on x86-64 with 4-level tables) and memory is not. A program can **reserve** a large range of addresses without any memory behind it: `mmap` with `PROT_NONE`, and `MAP_NORESERVE` so that the kernel does not count it against the memory it has promised. Then **commit** pieces by changing the permissions as needed. That is how some allocators and language runtimes keep a growing heap contiguous without knowing its final size. The challenge (§6.17) builds an arena that way, and its output shows the difference clearly: 1,073,741,824 bytes reserved, 0 pages in memory; after writing 5 MiB, 1,280 pages in memory.

## 6.13 Observing memory behaviour

Three views of the same facts, from coarse to fine:

- `/proc/PID/smaps_rollup` has the totals: `Rss` (resident), `Pss` (proportional: shared pages divided among their sharers), `Shared_Clean`, `Private_Dirty`... `vmmap --rollup` prints the main ones. `Pss` is the fair answer to "how much memory does this process use?" when libraries are shared.
- `/proc/PID/smaps` has the same per mapping.
- `/proc/PID/pagemap` has one word per page: `vmmap --pages ADDR N`.

A fault is cheaper than a disk read but not free: a program that touches a lot of new memory spends part of its time in the kernel handling page faults, which shows up as `sys` time (I did not measure the cost of one fault here). `getrusage`'s fault counters, which `vm.faults()` reads, are the quick check.

## 6.14 Why a process can fail to allocate

Four different limits give four different symptoms, and a systems programmer has to tell them apart. **Address space exhausted** (rare on 64-bit): `mmap` fails with `ENOMEM` for a huge request; the challenge's 2 GiB request fails inside its own arena for the same reason in miniature. **Overcommit**: Linux by default promises more memory than exists (`vm.overcommit_memory`), on the bet that programs do not touch it all; when they do, the **OOM killer** chooses a process to kill, and the program sees `SIGKILL`, not an error. **The stack limit** (8 MB here: `ulimit -s` says 8192 kB): a recursion that is too deep gets `SIGSEGV` (exercise 2). **A resource limit** (`RLIMIT_AS`, `RLIMIT_DATA`, a cgroup's memory limit): allocation fails with `ENOMEM`, or the process is killed when it grows past a cgroup limit.

## 6.15 Milestone: `vmmap`, complete

`vmmap` has five modes, all built on `vm.zig`:

| Command | What it prints |
|---|---|
| `vmmap [PID\|self]` | every mapping: range, permissions, size, kind, name |
| `vmmap --summary [PID\|self]` | the totals by kind |
| `vmmap --where ADDR [PID\|self]` | the mapping that holds an address and the offset in it |
| `vmmap --pages ADDR N [PID\|self]` | present / swapped / file-or-shared / exclusive / soft-dirty for N pages |
| `vmmap --rollup [PID\|self]` | `Rss`, `Pss`, shared and private totals |

Pointing it at a *different* process works for your own processes (the kernel requires permission to read another process's maps and pagemap). Pointing it at a program that uses the C library shows how much more is mapped than in a static one (exercise 1). The unit tests in `vm.zig` parse a name with spaces, classify each kind, find a local variable of the test itself in `[stack]`, and check the pagemap flags of an untouched and a touched page.

## 6.16 Guided exercises

Every solution is in [`book_003/exercises/solutions/ch06/`](../../exercises/solutions/ch06/); `check_ch06.py` builds and runs them.

1. **A static and a dynamic program.** Start `sleep 30` in the background and run `vmmap` on its pid. Which libraries are mapped, in how many pieces each, and what are the pieces? Compare with `layout`'s own table.
2. **Survive a stack overflow.** Write a program that recurses until the stack runs out, catches the `SIGSEGV` on an alternate signal stack, and says so. Check that the handler really ran on the alternate stack.
3. **Read, then write.** Does reading an untouched anonymous page cost a page fault? Does writing to it afterwards cost another? Measure, with `getrusage`, over 64 pages. What does the pagemap say about the pages after the reads?
4. **The cost of fork.** Touch 64 MiB, `fork`, have the child write to a tenth of the pages, and count the child's page faults with `wait4`'s resource usage.
5. **`wc -l` with no `read`.** Count the lines of a file by mapping it.

## 6.17 Independent challenge: a lazy arena

Reserve 1 GiB of address space with `PROT_NONE`; hand out memory from it with a bump pointer; commit pages (1 MiB at a time) by `mprotect` only as the pointer advances. Show the reserved size, the committed size, and the number of pages in memory before and after allocating and writing 5 MiB; show that a request beyond the reservation fails. The solution is `challenge_arena.zig`.

## 6.18 Documentation exercise

`man 2 mmap` says that for a file whose size is not a multiple of the page size, the rest of the last page reads as zeros and writes there are not written to the file, and that touching a page wholly beyond the end of the file gives `SIGBUS`. Verify all three on this machine. The solution is `doc_mmap_tail.zig`; note that Zig's start-up handler turns the `SIGBUS` into `SIGABRT` unless the program restores the default.

## 6.19 Summary

- A virtual address is translated by the MMU through page tables the kernel owns: four levels of 512 entries on x86-64, 4 KiB pages. A page without a valid entry, or with the wrong permissions, raises a fault.
- `/proc/PID/maps` lists the mappings; `smaps_rollup` has the totals; `pagemap` has one word per page (present, exclusive, file/shared; the frame number only for the privileged).
- Memory is promised first: `mmap` costs nothing until the first touch. A minor fault resolves without disk I/O.
- `mprotect` changes permissions per page and splits mappings; faults can be handled in user space; W xor X is a discipline for code generators.
- Copy-on-write: `fork` copies page tables, not pages; the first write to a shared page copies it. `MAP_SHARED` is the opposite: one page, many mappers.
- A mapped file is the page cache made addressable; a shared mapping writes the file, a private one does not.
- Address space can be reserved without memory and committed as needed.

**What to carry forward.** `vm.zig` (`parseLine`, `findRegion`, `pageInfo`, `residentPages`, `faults`) and `vmmap` are reusable observation tools for later chapters: an allocator chapter can use `residentPages` to prove it returns memory; an executable-loading chapter can use `vmmap` to show what a loader built. Chapter 5's fork and signals, and this chapter's faults, are the machinery under every runtime that manages its own memory.
