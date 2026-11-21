# Chapter 8 — Executable Loading

<!-- diagrams: 8 -->

You have typed `./program` thousands of times. This chapter does what the kernel does between pressing Enter and the first instruction of `main`: it takes a file, decides whether it is a program, puts its pieces into memory with the right permissions, builds the stack the program expects to find, and jumps. You will build `eload`, a loader of about 500 lines of Zig that runs real programs: a hand-made one-syscall program, a Zig program that uses the standard library, a static glibc program, and dynamically linked programs including `python3` and `gdb`, through their interpreter. It is a *restricted educational* loader. The last section says what a production loader does that this one does not, and which of those differences I could show by experiment.

**Prerequisites.** [Book 2, Chapter 15](../../../book_002/chapters/15-elf-internals/README.md) explains the file: ELF header, program headers, segments, the dynamic section. This chapter is the other side of that coin: the code that reads those structures and acts on them. [Book 1, Chapter 24](../../../book_001/chapters/24-linking/README.md) showed what the linker puts in the file. Chapter 6 (virtual memory) explains `mmap`, `mprotect` and page permissions; Chapter 7's allocators are not needed here. Chapter 9 continues with what the dynamic loader does after it starts.

**By the end of this chapter you can**

- list, in order, what happens between `execve` and the first user instruction;
- read the program headers of an executable and say what each `PT_LOAD` becomes in memory;
- build the initial stack, including `argv`, `envp` and the auxiliary vector, and say who needs which entry;
- write the one piece of assembly a loader needs, and say why it needs it;
- say what `execve` resets besides the memory, and observe each omission when you leave it out;
- explain why a production loader is considerably more complicated.

I did not read the kernel's loader (`fs/binfmt_elf.c`) for this chapter. What I say about the kernel's behaviour comes from the manual pages (`execve(2)`, `elf(5)`, `getauxval(3)`), the kernel header `linux/auxvec.h`, and from running the same programs both ways and comparing, which is also how you will check it. Everything builds with `make`; the Zig is 0.17.1:

<!-- expect: zig version => 0.17.1 -->
<!-- run: zig version -->
```console
$ zig version
0.17.1
```

## 8.1 What happens when a program starts

When a shell runs `./program`, it calls `execve("./program", argv, envp)`. The kernel then replaces the calling process's memory with the new program; the process keeps its identity (its pid, its open files, its parent) and gets a new image. The work, in order:

```text
 execve(path, argv, envp)
   |
   |  1. open the file, read its first bytes, recognise the format (for ELF: the four bytes 7f 'E' 'L' 'F')
   |  2. check it can be run: 64-bit, little-endian, the right machine, type ET_EXEC or ET_DYN
   |  3. throw away the old memory image (the caller's mappings are gone; see execve(2))
   |  4. map each PT_LOAD segment of the file at its address with the permissions it asks for
   |  5. if the file has a PT_INTERP header: map the named interpreter (the dynamic loader) too
   |  6. build the new stack: strings, then argc, argv[], envp[], and the AUXILIARY VECTOR
   |  7. set the registers (almost all zero), point the stack pointer at argc
   |  8. return to user space at the entry point: the program's, or the interpreter's if there is one
   v
 the first user instruction
```

```text
 eload (this chapter)                 steps of execve it performs
 +---------------------------+
 | main.zig: arguments, open |--- 1
 | elf64.parse   (checks)    |--- 2          the old memory image: not replaced, left in place (section 8.8)
 | loader.map_image          |--- 4, 5       once for the program, once for its interpreter
 | loader.build_stack        |--- 6
 | reset_signals, close fds  |--- 3 (what can be done from inside)
 | loader.jump  (assembly)   |--- 7, 8
 +---------------------------+
```

`execve` is the whole job. A loader is "just" a program that does steps 2 to 8 itself, so everything it needs is visible: the ELF structures, the memory system calls, and the data layout of the stack. We cannot do step 3 (we are the old image, and we are still running), so our loader keeps its own memory in the process; section 8.8 shows what that costs.

## 8.2 The file as the loader sees it

The loader does not care about sections (`.text`, `.data`), which are for linkers and debuggers. It reads the **program header table**: one entry per segment, with a type, the file offset and size, the virtual address and memory size, and the permissions. The first guest is `hello_raw`, a program with no standard library and no C library that writes one line and exits with status 7 (`src/guests/hello_raw.zig`). Its program headers:

<!-- run: readelf -lW zig-out/bin/hello_raw | sed -n 1,16p -->
```console
$ readelf -lW zig-out/bin/hello_raw | sed -n 1,16p
Elf file type is EXEC (Executable file)
Entry point 0x4011fc
There are 5 program headers, starting at offset 64

Program Headers:
  Type           Offset   VirtAddr           PhysAddr           FileSiz  MemSiz   Flg Align
  PHDR           0x000040 0x0000000000400040 0x0000000000400040 0x000118 0x000118 R   0x8
  LOAD           0x000000 0x0000000000400000 0x0000000000400000 0x0001fc 0x0001fc R   0x1000
  LOAD           0x0001fc 0x00000000004011fc 0x00000000004011fc 0x000043 0x000043 R E 0x1000
  GNU_EH_FRAME   0x000190 0x0000000000400190 0x0000000000400190 0x00001c 0x00001c R   0x4
  GNU_STACK      0x000000 0x0000000000000000 0x0000000000000000 0x000000 0x1000000 RW  0

 Section to Segment mapping:
  Segment Sections...
   00
```

Two `PT_LOAD` segments carry everything: the first (read-only) maps file bytes `0x0..0x1fc` at `0x400000`, the second (read and execute) maps `0x1fc..0x23f` at `0x4011fc`. Look at the second: file offset `0x1fc`, virtual address `0x4011fc`. The two numbers have the same remainder modulo the page size (4096): `0x1fc`. That is not a coincidence, it is a rule, because the kernel maps *pages* of the file at *pages* of memory, so a page-aligned piece of the file can only land on a page-aligned address if offset and address agree modulo 4096. The loader checks it (`SegmentUnaligned`).

```text
 the file (hello_raw)                          the process after loading
 file offset                                   address
 0x0000 +--------------------+                0x400000 +----------------------+  R    page 0
        | ELF header, phdrs, |  segment 0 --> 0x4001fc | .rodata ends here    |
        | .rodata, .eh_frame |                         |   (rest of the page  |
 0x01fc +--------------------+                         |    is zero)          |
        | .text, 0x43 bytes  |                0x401000 +----------------------+  R X  page 1
 0x023f +--------------------+  segment 1 --> 0x4011fc | .text starts here    |
                                               0x40123f| (the rest is zero)   |
                                               0x402000+----------------------+
 Segments are mapped over whole pages, from the page that holds the first byte to the page that
 holds the last.  Segment 1 begins at file offset 0x1fc and address 0x4011fc: the same low 12 bits.
```

**Look it up.** `elf(5)` describes the program header fields (`p_type`, `p_offset`, `p_vaddr`, `p_filesz`, `p_memsz`, `p_flags`, `p_align`). Find the sentence about `p_memsz` being larger than `p_filesz`; section 8.4 depends on it.

## 8.3 Deciding whether to run it: the parser and the refusals

A loader that runs whatever it is given will one day run a text file. The first job is to validate. This is `elf64.parse`: it reads the header and the program header table from the first bytes of the file, applies a short list of checks, and returns what the rest of the loader needs.

<!-- listing: src/elf64.zig:79-122 -->
```zig
pub fn parse(head: []const u8, file_size: u64) Error!Image {
    if (head.len < @sizeOf(Ehdr)) return error.TooShort;
    const eh: Ehdr = std.mem.bytesToValue(Ehdr, head[0..@sizeOf(Ehdr)]);
    if (!std.mem.eql(u8, eh.ident[0..4], "\x7fELF")) return error.BadMagic;
    if (eh.ident[4] != 2) return error.Not64Bit; // EI_CLASS
    if (eh.ident[5] != 1) return error.NotLittleEndian; // EI_DATA
    if (eh.machine != EM_X86_64) return error.WrongMachine;
    if (eh.type != ET_EXEC and eh.type != ET_DYN) return error.NotExecutableOrDyn;
    if (eh.phentsize != @sizeOf(Phdr) or eh.phoff < @sizeOf(Ehdr) or eh.phoff + @as(u64, eh.phnum) * @sizeOf(Phdr) > head.len)
        return error.BadPhdrTable;
    if (eh.phnum > 48) return error.BadPhdrTable;
    var img: Image = .{ .ehdr = eh };
    for (0..eh.phnum) |i| { // copy each entry out of the byte buffer: the buffer is not aligned for Phdr
        img.phdr_buf[i] = std.mem.bytesToValue(Phdr, head[eh.phoff + i * @sizeOf(Phdr) ..][0..@sizeOf(Phdr)]);
    }
    img.nphdr = eh.phnum;
    for (img.phdrs()) |p| {
        if (p.type == PT_INTERP) {
            if (p.offset + p.filesz > head.len or p.filesz < 2) return error.BadPhdrTable;
            img.interp = head[p.offset..][0 .. p.filesz - 1];
        }
        if (p.type != PT_LOAD) continue;
        if (img.nloads == img.loads.len) return error.TooManyLoads;
        if (p.memsz < p.filesz) return error.MemSmallerThanFile;
        if (p.offset + p.filesz > file_size) return error.SegmentPastEndOfFile;
        if (p.vaddr % page != p.offset % page) return error.SegmentUnaligned; // the file offset and the address must agree modulo the page size
        if (eh.type == ET_EXEC and p.vaddr < min_vaddr) return error.SegmentBelowMinimum;
        img.loads[img.nloads] = .{ .vaddr = p.vaddr, .offset = p.offset, .filesz = p.filesz, .memsz = p.memsz, .flags = p.flags };
        img.nloads += 1;
    }
    if (img.nloads == 0) return error.NoLoads;
    // two segments may not touch the same page: the loader gives each page one set of permissions
    for (img.loads[0..img.nloads], 0..) |a, i| {
        for (img.loads[i + 1 .. img.nloads]) |b| {
            if (down(a.vaddr) < up(b.vaddr + b.memsz) and down(b.vaddr) < up(a.vaddr + a.memsz)) return error.SharedPage;
        }
    }
    var in_code = false;
    for (img.loads[0..img.nloads]) |l| {
        if (l.flags & PF_X != 0 and eh.entry >= l.vaddr and eh.entry < l.vaddr + l.memsz) in_code = true;
    }
    if (!in_code) return error.EntryOutsideCode;
    return img;
}
```

Every `return error.X` is a way in which a file can fail to be a program this loader can run, and each has a test file made by `mkbad.py`: a copy of a good guest with one field changed. Here is what `eload` says about each (the exit status of a refusal is 2):

<!-- run: for f in out/bad/*; do ./zig-out/bin/eload $f 2>&1 | head -1; done -->
```console
$ for f in out/bad/*; do ./zig-out/bin/eload $f 2>&1 | head -1; done
eload: out/bad/32-bit: refused: not a 64-bit ELF file (EI_CLASS)
eload: out/bad/arm: refused: not x86-64 (e_machine)
eload: out/bad/big-endian: refused: not little-endian (EI_DATA)
eload: out/bad/empty: refused: the file is shorter than an ELF header
eload: out/bad/entry-in-data: refused: the entry point is not inside an executable segment
eload: out/bad/low-address: refused: a segment would be mapped below 0x10000 (vm.mmap_min_addr)
eload: /lib64/ld-linux-x86-64.so.X: cannot open the interpreter
eload: out/bad/not-elf: refused: not an ELF file (the first four bytes are not 7f 'E' 'L' 'F')
eload: out/bad/object-file: refused: neither ET_EXEC nor ET_DYN (a relocatable object or a core file?)
eload: out/bad/shared-page: refused: two segments share a page: this loader gives a page one set of permissions
eload: out/bad/stamp: refused: the file is shorter than an ELF header
eload: out/bad/truncated: refused: a segment reads past the end of the file
eload: out/bad/unaligned: refused: a segment's file offset and address differ modulo the page size
```

Two of the refusals are worth a second look. `shared-page` exists because the loader maps whole pages and gives each page one set of permissions: two segments that touch the same page, one writable and one executable, would force it to choose (the kernel solves this by mapping the file page twice, which a copying loader cannot). And `no-interpreter` is not a parser error at all: the file is fine, the *interpreter it names* does not exist, which is the same failure as running a dynamic program on a system without its loader (`No such file or directory`, famously unhelpful).

<!-- expect: ./zig-out/bin/eload out/bad/shared-page => share a page -->
<!-- expect: ./zig-out/bin/eload out/bad/truncated => reads past the end of the file -->

## 8.4 Mapping the segments

For each `PT_LOAD` the loader does four things, and the order matters:

1. `mmap` anonymous read-write memory over every page the segment touches, at the exact address (`MAP_FIXED_NOREPLACE`: fail rather than silently overwrite something that is already there);
2. copy `p_filesz` bytes of the file into it, at `p_vaddr`;
3. leave the rest (`p_memsz - p_filesz`) alone: anonymous memory is zero, and those bytes are the **bss**, the variables that start at zero and take no space in the file;
4. `mprotect` the pages to the permissions the segment asks for.

<!-- listing: src/loader.zig:61-84 -->
```zig
pub fn map_image(fd: i32, img: *const elf.Image, base: u64) MapError!Mapped {
    var lo: u64 = std.math.maxInt(u64);
    var hi: u64 = 0;
    var phdr_addr: u64 = 0;
    for (img.loads[0..img.nloads]) |l| {
        const seg_lo = elf.down(base + l.vaddr);
        const seg_hi = elf.up(base + l.vaddr + l.memsz);
        const rc = linux.mmap(@ptrFromInt(seg_lo), seg_hi - seg_lo, .{ .READ = true, .WRITE = true }, .{ .TYPE = .PRIVATE, .ANONYMOUS = true, .FIXED_NOREPLACE = true }, -1, 0);
        if (linux.errno(rc) != .SUCCESS or rc != seg_lo) return error.MapFailed;
        var done: u64 = 0;
        while (done < l.filesz) {
            const n = linux.pread(fd, @ptrFromInt(base + l.vaddr + done), l.filesz - done, @intCast(l.offset + done));
            if (linux.errno(n) != .SUCCESS or n == 0) return error.ReadFailed;
            done += n;
        }
        if (linux.errno(linux.mprotect(@ptrFromInt(seg_lo), seg_hi - seg_lo, prot_of(l.flags))) != .SUCCESS) return error.ProtectFailed;
        lo = @min(lo, seg_lo);
        hi = @max(hi, seg_hi);
        const phoff = img.ehdr.phoff;
        if (phoff >= l.offset and phoff + @as(u64, img.ehdr.phnum) * @sizeOf(elf.Phdr) <= l.offset + l.filesz) phdr_addr = base + l.vaddr + (phoff - l.offset);
    }
    if (phdr_addr == 0) return error.NoProgramHeaders;
    return .{ .base = base, .entry = base + img.ehdr.entry, .phdr_addr = phdr_addr, .lo = lo, .hi = hi };
}
```

```text
 PT_LOAD  p_offset  p_vaddr  p_filesz  p_memsz  (a data segment with a bss)

 file:     |<------- p_filesz ------->|
 memory:   |<------- p_filesz ------->|<--- p_memsz - p_filesz --->|
            copied from the file         zero (fresh anonymous pages)
 pages:    |  whole pages from down(p_vaddr) up to up(p_vaddr + p_memsz)  |

   mmap(RW, anonymous) -> pread the file bytes -> mprotect(R|W|X as asked)
   (a read-only code segment is first writable, then sealed: the copy needs write access)
```

The kernel does something cleverer: it maps the *file* itself with `MAP_PRIVATE`, so the pages arrive from the page cache on demand and untouched pages cost nothing. We copy, which touches every byte at load time and shows up in the process's maps as anonymous memory. It is the same bytes at the same addresses; it is not the same process (section 8.8 shows the difference in `/proc/self/maps`).

The `eload --plan` mode prints what will happen without doing it, which is how you can read a program the way the loader does:

<!-- expect: ./zig-out/bin/eload --plan zig-out/bin/hello_raw => entry        0x4011fc -->
<!-- run: ./zig-out/bin/eload --plan zig-out/bin/hello_raw | head -8 -->
```console
$ ./zig-out/bin/eload --plan zig-out/bin/hello_raw | head -8
file         zig-out/bin/hello_raw
type         ET_EXEC: fixed addresses
entry        0x4011fc
interpreter  none (statically linked)
segments     PT_LOAD, in file order
  0  R--  address 0x00400000  file offset 0x00000  file bytes 0x001fc  memory bytes 0x001fc  pages 0x400000-0x401000
  1  R-X  address 0x004011fc  file offset 0x001fc  file bytes 0x00043  memory bytes 0x00043  pages 0x401000-0x402000
auxiliary vector given to the program: AT_PHDR AT_PHENT AT_PHNUM AT_BASE AT_FLAGS AT_ENTRY (computed here);
```

And running it, with the exit status the program chose (7, which is what the program does when started by the kernel too):

<!-- run: python3 runstatus.py ./zig-out/bin/eload zig-out/bin/hello_raw -->
```console
$ python3 runstatus.py ./zig-out/bin/eload zig-out/bin/hello_raw
hello from a program that nobody linked a runtime into
-> exit status 7
```

The permissions are real. `perms` is a guest that, when told to, writes into its own code page or jumps into its stack. The loader mapped the code read-execute and the stack read-write, and the processor enforces it, exactly as when the kernel loads the program:

<!-- run: python3 runstatus.py ./zig-out/bin/eload zig-out/bin/perms write -->
```console
$ python3 runstatus.py ./zig-out/bin/eload zig-out/bin/perms write
writing into my own code...
-> killed by SIGSEGV
```

<!-- run: python3 runstatus.py ./zig-out/bin/eload zig-out/bin/perms stack -->
```console
$ python3 runstatus.py ./zig-out/bin/eload zig-out/bin/perms stack
jumping into my stack...
-> killed by SIGSEGV
```

## 8.5 The initial stack and the auxiliary vector

The program starts with its stack pointer at **argc**. Above it, in ascending addresses, the kernel has laid out a fixed structure that every startup routine on Linux knows how to read:

```text
 high addresses
 +------------------------------------------+
 | strings: the file name, the platform name |   AT_EXECFN and AT_PLATFORM point here
 |          16 random bytes                  |   AT_RANDOM points here
 |          environment strings "NAME=value" |
 |          argument strings                 |
 +------------------------------------------+
 | (padding to a multiple of 16)             |
 +------------------------------------------+
 | AT_NULL, 0                                |   <- end of the auxiliary vector
 | ...                                       |
 | AT_PHDR, address of the program headers   |
 +------------------------------------------+
 | NULL                                      |   <- end of envp
 | envp[n-1] ... envp[0]  (pointers)         |
 +------------------------------------------+
 | NULL                                      |   <- end of argv
 | argv[argc-1] ... argv[0]  (pointers)      |
 +------------------------------------------+
 | argc                                      |   <- rsp when the first instruction runs (16-byte aligned)
 +------------------------------------------+
 low addresses
```

The **auxiliary vector** is a list of (type, value) pairs through which the kernel tells the new program things it cannot learn any other way: where its own program headers are (`AT_PHDR`, `AT_PHENT`, `AT_PHNUM`), the page size, the entry point, where the interpreter was loaded (`AT_BASE`, zero without one), 16 random bytes for stack-protector and pointer-guard secrets (`AT_RANDOM`), the path it was run as (`AT_EXECFN`), the address of the kernel's `vdso` (`AT_SYSINFO_EHDR`), hardware capability bits. The constants are in `linux/auxvec.h` on your machine:

<!-- expect: grep -h -E 'define AT_(PHDR|PHNUM|RANDOM|ENTRY)' /usr/include/linux/auxvec.h /usr/include/x86_64-linux-gnu/asm/auxvec.h | sort => define AT_ENTRY  9 -->
<!-- run: grep -h -E 'define AT_(PHDR|PHNUM|RANDOM|ENTRY|BASE)' /usr/include/linux/auxvec.h /usr/include/x86_64-linux-gnu/asm/auxvec.h | sort -->
```console
$ grep -h -E 'define AT_(PHDR|PHNUM|RANDOM|ENTRY|BASE)' /usr/include/linux/auxvec.h /usr/include/x86_64-linux-gnu/asm/auxvec.h | sort
#define AT_BASE   7	/* base address of interpreter */
#define AT_BASE_PLATFORM 24	/* string identifying real platform, may
#define AT_ENTRY  9	/* entry point of program */
#define AT_PHDR   3	/* program headers for program */
#define AT_PHNUM  5	/* number of program headers */
#define AT_RANDOM 25	/* address of 16 random bytes */
```

Our loader computes the entries that depend on the file it loaded (`AT_PHDR`, `AT_PHENT`, `AT_PHNUM`, `AT_BASE`, `AT_FLAGS`, `AT_ENTRY`), points three at fresh data on the new stack (`AT_PLATFORM`, `AT_RANDOM`, `AT_EXECFN`), and **copies** the rest from the vector the kernel gave the loader itself, because those describe the machine and the process, which have not changed. This is the part that writes the words:

<!-- listing: src/loader.zig:157-186 -->
```zig
    const words = 1 + spec.argv.len + 1 + spec.envp.len + 1 + 2 * (n + 1);
    var sp = (top - words * 8) & ~@as(usize, 15);
    sp -= 16; // room for the entry word below the final sp and to keep sp 16-byte aligned
    const w: [*]usize = @ptrFromInt(sp);
    var i: usize = 0;
    w[i] = spec.argv.len;
    i += 1;
    for (spec.argv, 0..) |_, k| {
        w[i] = argv_addrs[k];
        i += 1;
    }
    w[i] = 0;
    i += 1;
    for (spec.envp, 0..) |_, k| {
        w[i] = envp_addrs[k];
        i += 1;
    }
    w[i] = 0;
    i += 1;
    for (aux[0..n]) |a| {
        w[i] = a.key;
        w[i + 1] = a.value;
        i += 2;
    }
    w[i] = AT.NULL;
    w[i + 1] = 0;
    const entry_slot: *usize = @ptrFromInt(sp - 8);
    entry_slot.* = spec.entry;
    return sp;
}
```

To see the result from the other side, `showstack` is a guest that parses its own initial stack (its own `_start`; no runtime). Started with a clean environment of two variables and two arguments under our loader:

<!-- run: env -i LAB_ONE=1 LAB_TWO=two ./zig-out/bin/eload zig-out/bin/showstack a 'b c' | grep -v 'auxiliary vector types' -->
```console
$ env -i LAB_ONE=1 LAB_TWO=two ./zig-out/bin/eload zig-out/bin/showstack a 'b c' | grep -v 'auxiliary vector types'
argc = 3
argv[0] = zig-out/bin/showstack
argv[1] = a
argv[2] = b c
environment: 2 variables; the ones starting LAB_:
  LAB_ONE=1
  LAB_TWO=two
AT_PHENT 56, AT_PHNUM 6, AT_PAGESZ 4096, AT_BASE 0
AT_ENTRY is inside this program: true
AT_RANDOM bytes are not all zero: true
AT_PHDR points at the program headers (first entry is PT_PHDR, type 6): true
stack pointer at entry was 16-byte aligned: true
```

Run it directly (the kernel builds the stack) and under `eload`, and compare. `compare.py` does that and prints only the differences; on this machine (kernel 7.0; the set of types depends on your kernel and CPU, which is why this block is not pinned) it said:

```text
$ python3 compare.py zig-out/bin/showstack a "b c"
12 of 13 lines are identical
kernel:  auxiliary vector types present: 3 4 5 6 7 8 9 11 12 13 14 15 16 17 23 25 26 27 28 31 33 51
eload:   auxiliary vector types present: 3 4 5 6 7 8 9 11 12 13 14 15 16 17 23 25 26 31 33 51
```

The kernel gave two types we do not: 27 and 28, which `auxvec.h` names `AT_RSEQ_FEATURE_SIZE` and `AT_RSEQ_ALIGN` (restartable sequences, which a C library registers per thread). We do not forward them, so a C library that looks for them concludes that the kernel does not support what it supports. The loader is correct for the programs here and incomplete in the way that matters most to future-proofing: *the set of auxiliary entries is an interface that grows*.

## 8.6 The jump, and the only assembly

After the stack is built there remains one operation that Zig, or any high-level language, cannot express: *set the stack pointer to an arbitrary address and transfer control to an arbitrary address, with every other register zero*. A function call would push a return address on the *old* stack and would leave our registers behind. This is the whole assembly of the loader:

<!-- listing: src/loader.zig:206-232 -->
```zig
/// There is no Zig for "set rsp and jump", so this is assembly, and it is the only assembly in the loader.  Setting rsp to the
/// spare word below the real stack pointer and executing `ret` jumps to the entry address stored there *and* leaves rsp at argc,
/// so no register has to be kept for the jump and all of them can be cleared first.
pub fn jump(sp: usize) noreturn {
    asm volatile (
        \\ movq %[slot], %%rsp
        \\ xorl %%eax, %%eax
        \\ xorl %%ebx, %%ebx
        \\ xorl %%ecx, %%ecx
        \\ xorl %%edx, %%edx
        \\ xorl %%esi, %%esi
        \\ xorl %%edi, %%edi
        \\ xorl %%ebp, %%ebp
        \\ xorl %%r8d, %%r8d
        \\ xorl %%r9d, %%r9d
        \\ xorl %%r10d, %%r10d
        \\ xorl %%r11d, %%r11d
        \\ xorl %%r12d, %%r12d
        \\ xorl %%r13d, %%r13d
        \\ xorl %%r14d, %%r14d
        \\ xorl %%r15d, %%r15d
        \\ ret
        :
        : [slot] "r" (sp - 8),
    );
    unreachable;
}
```

```text
 before the jump                                 after  movq slot, %rsp ; ret

   high                                            high
   | argc, argv..., auxv          |                | argc, argv..., auxv          |   <- rsp: where a program expects it
   +------------------------------+                +------------------------------+
   | entry address   (slot)       |   <- slot      | entry address   (popped)     |
   +------------------------------+                +------------------------------+
   low                                             low           rip = the entry address
```

The trick is the last instruction. The loader stored the entry address in the word just below the new stack pointer. Setting `rsp` to that word and executing `ret` pops it into `rip` (the jump) and leaves `rsp` at argc, where the program expects it, so no register has to be kept for the jump and every register can be cleared first: a new process starts with zeroed registers, and a program that accidentally depends on a leftover value of ours would work here and fail under the kernel. This is the only place in the loader where C or assembly appears, and the reason is the one in the outline: *an instruction sequence that cannot be written in the language*. The three guests that have no runtime also need a little assembly, for the same reason on the other side: their entry point has no stack frame yet, so no Zig function can be it (`_start` is `callconv(.naked)` and aligns the stack before calling a Zig function).

## 8.7 Real programs

Everything so far was our own guest. The point of the exercise is that the same loader runs programs it has never seen:

<!-- run: ./zig-out/bin/eload zig-out/bin/zigstd x y -->
```console
$ ./zig-out/bin/eload zig-out/bin/zigstd x y
hello from the Zig standard library; 2 argument(s): [x] [y]
thread-local counter: 42
```

`zigstd` is an ordinary Zig program with `main` and the standard library, built statically without libc. Its start-up code reads the auxiliary vector, finds its own program headers through `AT_PHDR` and `AT_PHNUM` and sets up thread-local storage from them (I read `lib/std/start.zig` near line 616 to check; the thread-local counter in the output is what proves the setup worked). Now the same C program three ways, built by the machine's gcc against glibc, which is the "legacy implementation" the outline asks us to compare with:

<!-- expect: ./zig-out/bin/eload out/hello_static a b => 2 argument(s) -->
<!-- run: ./zig-out/bin/eload out/hello_static a b -->
```console
$ ./zig-out/bin/eload out/hello_static a b
hello from glibc; 2 argument(s), malloc says yes
```

<!-- run: ./zig-out/bin/eload out/hello_dyn_nopie a b -->
```console
$ ./zig-out/bin/eload out/hello_dyn_nopie a b
hello from glibc; 2 argument(s), malloc says yes
```

<!-- run: ./zig-out/bin/eload out/hello_dyn a b -->
```console
$ ./zig-out/bin/eload out/hello_dyn a b
hello from glibc; 2 argument(s), malloc says yes
```

The first is static: nothing else to load. The other two are **dynamically linked**: their `PT_INTERP` header names `/lib64/ld-linux-x86-64.so.2`, the dynamic loader. Neither the kernel nor `eload` resolves a single symbol of such a program. They load the interpreter into memory next to the program, tell it where everything is (`AT_PHDR`, `AT_ENTRY` of the *program*; `AT_BASE`, the interpreter's load address) and start the *interpreter's* entry point; it loads the libraries, relocates, and jumps to the program's entry. Chapter 9 is about that second stage. The plan shows the shape (`hello_dyn` is position-independent, `ET_DYN`, so the loader chooses its address, as the kernel would, but a fixed one):

<!-- expect: ./zig-out/bin/eload --plan out/hello_dyn => interpreter  /lib64/ld-linux-x86-64.so.2 -->
<!-- run: ./zig-out/bin/eload --plan out/hello_dyn | grep -E '^(type|interpreter)' -->
```console
$ ./zig-out/bin/eload --plan out/hello_dyn | grep -E '^(type|interpreter)'
type         ET_DYN: positions are relative; this loader puts it at 0x100000000000
interpreter  /lib64/ld-linux-x86-64.so.2, to be loaded at 0x200000000000; it will do the dynamic linking
```

```text
 one process after  eload out/hello_dyn  (addresses from the loader's fixed choices)

 0x100000000000   the program, ET_DYN:   4 PT_LOAD segments       (main_base)
 0x200000000000   ld-linux-x86-64.so.2:  its PT_LOAD segments     (interp_base)   <- the entry point we jump to
 0x7f..           libc.so.6, mapped LATER by the interpreter, at addresses it picks
 [vdso]           mapped by the kernel at the loader's start; its address is forwarded in AT_SYSINFO_EHDR
 [stack]          the new 8 MiB stack from build_stack: argc, argv, envp, auxv
 0x55..           eload itself (position-independent, at the kernel's random address), still mapped and unused
```

The same loader also runs `/bin/echo`, `/usr/bin/ls`, `python3 -c 'print(6*7)'` (it prints 42) and `gdb --version`. I tried those by hand and do not pin them: their layout belongs to your distribution's build.

## 8.8 What `execve` does that we had to imitate

The first version of `eload` ran `gdb --version` and gdb printed warnings:

```text
warning: Found custom handler for signal 4 (Illegal instruction) preinstalled.
warning: Found custom handler for signal 11 (Segmentation fault) preinstalled.
...
Some signal dispositions inherited from the environment (SIG_DFL/SIG_IGN)
won't be propagated to spawned programs.
```

The loader is a Zig program, and Zig's start-up code had installed handlers for these signals, which a freshly `exec`ed program never has: `execve(2)` resets *the dispositions of any signals that are being caught* to the default. The guest inherited the handlers of a program that no longer exists. The fix is the function `reset_signals_like_exec` (ignored signals stay ignored, as `execve` leaves them). That one list in the manual page is a checklist for what an in-process loader must imitate; the page says that all attributes are preserved *except*: caught-signal dispositions, the alternate signal stack, memory mappings, shared memory attachments, POSIX message queues and semaphores and timers, directory streams, memory locks, exit handlers, the floating-point environment; and, on Linux, the dumpable flag, the process name, a few capability and parent-death-signal flags. Some of these cannot be undone from inside (the old memory is still there), some do not apply to this loader (it creates none of them) and some are one system call. The loader also closes the file descriptors it opened for the program and the interpreter: before I added that, `ls /proc/self/fd` under `eload` listed `0 1 2 3 4 5`: descriptor 3 was the program's file and 4 the interpreter's, which no program should find. (I removed the two `close` calls to make sure of this; `check_ch08.py` repeats it.) Now:

<!-- expect: ./zig-out/bin/eload /usr/bin/ls /proc/self/fd | tr '\n' ' ' => 0 1 2 3 -->
<!-- run: ./zig-out/bin/eload /usr/bin/ls /proc/self/fd | tr '\n' ' ' -->
```console
$ ./zig-out/bin/eload /usr/bin/ls /proc/self/fd | tr '\n' ' '
0 1 2 3
```

(0, 1 and 2 are the standard streams; 3 is the directory `ls` itself opened to list.) And there are differences we can see but not fix from inside. The process still has our name and our executable:

<!-- expect: ./zig-out/bin/eload /bin/cat /proc/self/comm => eload -->
<!-- run: ./zig-out/bin/eload /bin/cat /proc/self/comm -->
```console
$ ./zig-out/bin/eload /bin/cat /proc/self/comm
eload
```

<!-- run: /bin/cat /proc/self/comm -->
```console
$ /bin/cat /proc/self/comm
cat
```

The kernel sets the process name (`comm`) to the new file's name and `/proc/self/exe` to the new executable; for a program run under `eload` both still say `eload`. A program that finds its own resources through `/proc/self/exe` (many do) would look in the wrong place. And its memory map shows anonymous mappings where the kernel would show the file, because we copied instead of mapping:

```text
$ ./zig-out/bin/eload /bin/cat /proc/self/maps | head -4
100000000000-100000002000 r--p 00000000 00:00 0
100000002000-100000007000 r-xp 00000000 00:00 0
100000007000-10000000a000 r--p 00000000 00:00 0
10000000a000-10000000b000 rw-p 00000000 00:00 0
```

(One run on this machine; the kernel shows `/usr/bin/cat` and a real file offset on every line of the native run.)

## 8.9 Which auxiliary entries matter: an experiment

`eload --drop N` leaves the entry of type N out of the vector. A loader that does not know which entries a program needs can only find out by testing, so `dropscan.py` starts each of three guests with each of eleven entries missing, one at a time, and records how it died (`ok` means it printed its greeting):

<!-- run: python3 dropscan.py -->
```console
$ python3 dropscan.py
dropped           hello_static    zigstd          hello_dyn
AT_PHDR (3)       ok              SIGSEGV         SIGSEGV
AT_PHENT (4)      ok              ok              ok
AT_PHNUM (5)      SIGSEGV         SIGSEGV         exit 127
AT_PAGESZ (6)     ok              ok              ok
AT_BASE (7)       ok              ok              ok
AT_ENTRY (9)      ok              ok              exit 1
AT_HWCAP (16)     ok              ok              ok
AT_SECURE (23)    ok              ok              ok
AT_RANDOM (25)    SIGSEGV         ok              SIGSEGV
AT_EXECFN (31)    ok              ok              ok
AT_SYSINFO_EHDR (33)ok              ok              ok
```

```text
 entry left out      the program that notices                  how it shows (from the table above)
 -----------------   ---------------------------------------   ------------------------------------
 AT_PHNUM  (5) ----> glibc static: TLS set-up                  SIGSEGV in _dl_allocate_tls_init
               +---> ld.so: finding the program's headers      assertion in rtld_setup_main_map
 AT_PHDR   (3) ----> Zig start code: tls.initStatic(phdrs)     SIGSEGV before main
               +---> ld.so                                     SIGSEGV
 AT_RANDOM (25) ---> glibc (static and dynamic)                SIGSEGV on a load in start-up
 AT_ENTRY  (9) ----> ld.so: "was I run as a command?"          "missing program name", exit 1
 PHENT, PAGESZ, BASE, HWCAP, SECURE, EXECFN, SYSINFO_EHDR: nothing in these three programs notices
```

Four facts in the table surprised me, and I checked each with the debugger or the error message instead of guessing:

- **glibc without `AT_PHNUM`** (static) crashes in `_dl_allocate_tls_init` (I looked the faulting address up with `nm`): thread-local storage is set up from the program headers, and with a count of zero there is nothing to read. Without `AT_RANDOM` it crashes in `__libc_start_main_impl`, on a load through a register; the standard explanation is that glibc reads its stack-protector canary and pointer-guard secrets from those 16 bytes, which fits but which I did not trace.
- **Zig without `AT_PHDR`** crashes in its start-up code: `lib/std/start.zig` reads `AT_PHNUM` and `AT_PHDR` and passes them to `tls.initStatic`, which agrees. It does not need `AT_RANDOM`.
- **Dynamic glibc without `AT_ENTRY`**: `hello_dyn: missing program name`. The interpreter prints this because it believes it was *run as a command* (`ld.so prog`), not loaded as an interpreter; the entry point of the program is how it can tell. I verified the symptom; that `AT_ENTRY` is how it decides is what the message implies, not something I checked in its source.
- **Dynamic glibc without `AT_PHNUM`** stops with `Inconsistency detected by ld.so: rtld.c: 1236: rtld_setup_main_map: Assertion '_dl_rtld_map.l_libname' failed!`.

The table says what to take away: a loader must be *tested against the programs it will run*, not written from the specification alone, and every entry the kernel provides is a promise that some program somewhere relies on.

## 8.10 Why a production loader is considerably more complex

`eload` is about 500 lines and runs `python3`. The kernel's loader, together with the system calls and memory manager it uses, does a great deal more, and the places where the gap is visible in the experiments above are these:

| what the kernel does | what `eload` does instead | how I know |
|---|---|---|
| maps the *file* with demand paging, shares the pages between processes running the same program | copies every segment into anonymous memory | the `maps` listing above; I did not measure the cost |
| replaces the process image, so `comm`, `/proc/self/exe` and the maps belong to the new program | the old image stays; names and `exe` still say `eload` | `cat /proc/self/comm` above |
| randomizes the load address and the stack (ASLR) | fixed bases `0x100000000000` and `0x200000000000`, no stack randomization | the `--plan` output |
| honours `PT_GNU_STACK` (a stack that may be executable) and sets up the stack guard gap and growth | an 8 MiB read-write stack, never executable | `perms stack` dies; the header was not consulted |
| rejects or treats specially set-uid programs, applies capabilities and the security module's policy, sets `AT_SECURE` | forwards the loader's own `AT_SECURE`; a set-uid `eload` is a bad idea | not tested |
| handles `#!` scripts, `binfmt_misc` formats and other executable formats | ELF only | the `not-elf` refusal |
| places the vDSO and the vvar pages, passes the address | forwards the address of the one already mapped for the loader | `AT_SYSINFO_EHDR` is in the forwarded list |
| handles errors in the middle without destroying the caller (a failed `execve` returns to the old program) | a failure after the first `mmap` can leave a half-loaded image: it just reports and exits | by construction |
| supports `PT_INTERP` chains, `PT_GNU_PROPERTY`, `PT_NOTE` ABI tags, huge alignments, `MAP_DENYWRITE` and text-file-busy | none of these | not tested |

The right conclusion is not that loaders are hard but that **the interface between the kernel and a new program is wide**: file format, memory layout, a data structure on the stack, a vector that grows, process state to reset, and security policy. A small loader is easy to write and easy to get *almost* right.

## 8.11 Milestone: `eload`

`src/elf64.zig` (the parser), `src/loader.zig` (map, stack, jump) and `src/main.zig` (the command line) are the milestone. It is a tool to keep: Chapter 9 uses it to watch the interpreter start, Chapter 17's bootloader does the same job without an operating system underneath (the program's `PT_LOAD` segments again, but reading from a disk image and entering at its entry point), and the restricted executable loader of the capstone projects begins here.

## 8.12 Guided exercises

Solutions are in [`book_003/exercises/solutions/ch08/`](../../exercises/solutions/ch08/); `check_ch08.py` re-runs every one.

1. **Read a plan.** From `eload --plan zig-out/bin/hello_raw` and `readelf -lW`: how many bytes of the file does each segment map, which pages does each occupy, and why does the second segment's page contain bytes that belong to the first? What is the permission of the page that holds file bytes `0x0..0x1fc`?
2. **Kernel against loader.** Run `showstack` directly and under `eload` (`compare.py`). Explain every line that differs, and every line that is the same although you might have expected a difference.
3. **The refusals.** For each of the twelve files in `out/bad/`, find the line of `elf64.parse` that refuses it (or, for `no-interpreter`, the place in `main.zig`). Then make a *thirteenth* broken copy that is refused with `MemSmallerThanFile` and show it.
4. **Missing auxiliary entries.** Re-run `dropscan.py` on `out/hello_static`. For one failing entry, find the faulting instruction with `gdb` and the function with `nm`, and write two sentences about what that function needs the entry for. Say what you verified and what you assumed.
5. **Leave something out.** Remove `reset_signals_like_exec` (comment out the call), rebuild, and run `gdb --version` under `eload`. Then put it back. What do you see, and why is the guest the one that notices?

## 8.13 Independent challenge

Section 8.4 said that the kernel maps the *file* and that `eload` copies it, and section 8.8 showed the visible consequence: under `eload`, `/proc/self/maps` shows anonymous memory, not the program's file. Change `map_image` so that it **maps the file**: for each `PT_LOAD`, one `MAP_PRIVATE` file mapping over the pages the file bytes occupy, with the segment's final permissions; zero the tail of the last file page when the segment is writable and has a bss; and one anonymous mapping for the pages of the bss that lie beyond. Then show, with `cat /proc/self/maps` under your loader, that the program's own file name and real offsets now appear, and that every guest of this chapter still runs. Say what you do about a read-only segment with `p_memsz > p_filesz` (is it legal? does it occur?).

## 8.14 Documentation exercise

`getauxval(3)` lists the auxiliary vector entries. Find the entry that says whether the process was started with elevated privileges, say what `AT_SECURE` is for, and find in `execve(2)` the sentence about the circumstances in which the kernel sets it. Then, with an experiment: start `showstack` under the loader and say whether `AT_SECURE` (type 23) is present and what value `eload` gives it (hint: look at how `forwarded` treats a zero in `loader.zig`).

## 8.15 Summary

- `execve` validates the file, maps its `PT_LOAD` segments with the right permissions, optionally maps an interpreter, builds the stack and enters the program; a loader in user space does the same through `open`, `pread`, `mmap`, `mprotect` and one `ret`.
- Segments are mapped over whole pages: a file offset and its virtual address must agree modulo the page size, and `p_memsz > p_filesz` is the bss, zero-filled.
- The initial stack is a fixed layout: argc, argv, envp, then the auxiliary vector. The vector is an interface that grows, and different programs need different entries; the only way to know is to test.
- Setting `rsp` and jumping needs assembly; a `ret` to an address stored below the new stack pointer does both and leaves every register free to be zeroed.
- `execve` also resets process state: signal handlers, descriptors, names. A loader that skips it produces guests that behave differently, sometimes visibly (gdb's warnings).
- A production loader is a wider interface than a program can see: demand paging, ASLR, security policy, error recovery.

## 8.16 What to carry forward

- The ELF structures you read in Book 2 are now code; the parser and the refusal list are reusable for any tool that handles untrusted binaries (Chapter 26 on security).
- The stack layout and the auxiliary vector are the contract between the kernel and every runtime; Chapter 9 depends on `AT_BASE`, `AT_PHDR` and `AT_ENTRY`, and Chapter 24's runtime study on the start-up code of a language that has its own `_start`.
- Controls again: every refusal has a file that provokes it, and every claim about "what the guest needs" has a run that shows it. When a statement in a systems book cannot be turned into a command, treat it as a hypothesis.
