# Chapter 26 — Difficult Samples

<!-- diagrams: 7 -->

**Prerequisites:** [Chapter 3](../03-identifying-an-executable/README.md) (identifying a file, entropy, packers), [Chapter 4](../04-reading-disassembly/README.md) and [Chapter 5](../05-working-in-ghidra/README.md) (disassembly and Ghidra), [Chapter 7](../07-static-analysis/README.md) and [Chapter 8](../08-dynamic-analysis-with-gdb/README.md) (static and dynamic analysis, the guard of Chapter 8), [Chapter 12](../12-control-flow-and-program-state/README.md) (control flow, dispatch tables), and from Book 1 [Chapter 22](../../../book_001/chapters/22-debugging/README.md) (debugging). Chapter 25 used the same habit for firmware: say what is confirmed.

**By the end of this chapter you can:**
- Handle an unfamiliar program **safely**: with a record of what it is, without a network, with limits.
- Work with a **stripped, statically linked** program: find `main`, and name the library code with a reference build.
- Recognize a **packed** executable, unpack it with the packer's own tool or, when that refuses, by letting it unpack itself under a debugger.
- Recognize and get past three **anti-debugging** checks, and say what the checks cost you and what they cannot stop.
- Read **flattened** control flow, opaque predicates and encoded strings, and recover the original structure from a trace.
- Find code that is **generated at run time**, and read an interpreter's **bytecode**.
- Say where automated decompilation stops, and what you do then.

The programs of the earlier chapters were built to be read. These are built to be *expensive* to read. That is the honest summary of every technique in this chapter: none of them makes a program unreadable, because a program that runs can always be observed running. They raise the **cost**: more steps, more tools, more patience. The skill is to find the cheapest way through, and to know when a technique is just a tax and when it changes what you can conclude.

All the samples here were **written for this book**: they print text, and the only thing they "protect" is a harmless word. Real samples are harsher, and real *malicious* samples are a different category of risk (§26.1). Everything below is from this machine: `gcc 15.2.0`, UPX, gdb, Ghidra 12.2. What the chapter did not run, it says.

## 26.1 Handling an unfamiliar program

Before any technique, three rules that cost nothing.

1. **Record what you have.** Take the file's hash before you do anything, and write it in your notes. `sha256sum` is enough. Everything else you write ("it packs with UPX", "it needs a key") is a claim about *this* file, and a different file will have a different hash.
2. **Do not run what you do not have to.** Look at it first (`file`, `strings`, entropy: Chapter 3). Most of what you want to know about a program you can read from its bytes.
3. **When you do run it, run it where it cannot hurt you.** A program you did not write can read your files, write them, and talk to the network. On a real unknown sample you use a **virtual machine** with no connection to anything you care about, and you take a **snapshot** before you start so that you can go back. (Book 1's Appendix A and Chapter 2 describe the lab.) For the samples of this chapter, which are harmless, a lighter precaution is enough, and it is worth learning because it costs nothing:

<!-- listing: safe-run.sh:1-10 -->
```bash
#!/bin/sh
# safe-run.sh PROGRAM [ARGS...] - run a program you do not trust a little less dangerously (section 26.1). It
#   * prints the program's SHA-256 first (so your notes say exactly which file you ran),
#   * gives it no network: a new network namespace with only a loopback interface that is down (unshare --net, which needs --map-root-user to work without root),
#   * limits it to 10 seconds of wall-clock time and 1 GiB of memory.
# It does NOT hide your files, and a program that exploits the kernel is not stopped by it. Use a virtual machine for anything you really distrust.
set -e
[ $# -ge 1 ] || { echo "usage: safe-run.sh PROGRAM [ARGS...]" >&2; exit 2; }
echo "sha256 $(sha256sum "$1" | cut -d' ' -f1)  $1"
exec unshare --net --map-root-user timeout 10 prlimit --as=1073741824 -- "$@"
```

`unshare --net` puts the program in a **network namespace** that has only a loopback interface, and that interface is down: the program has no network at all. `--map-root-user` lets an ordinary user do this (on Ubuntu and in WSL it works without `sudo`; if your system forbids user namespaces, the command fails, and you must use a VM). `timeout` and `prlimit` stop a program that loops or eats memory. What a program in this box can do:

<!-- run: ./safe-run.sh ip -br addr 2>&1 | tail -1 -->
```text
$ ./safe-run.sh ip -br addr 2>&1 | tail -1
lo               DOWN
```

<!-- run: ./safe-run.sh python3 -c "import socket; socket.create_connection(('127.0.0.1', 9), 1)" 2>&1 | tail -1 -->
```text
$ ./safe-run.sh python3 -c "import socket; socket.create_connection(('127.0.0.1', 9), 1)" 2>&1 | tail -1
OSError: [Errno 101] Network is unreachable
```

The loopback is down (`lo ... DOWN`) and a connection fails with `Network is unreachable`. It does **not** hide your files, and it does not stop a program that attacks the kernel: that is what the VM is for. A safe-handling plan is a list of what can still go wrong; ours is "files in the current user's reach", which is why the samples of this chapter only print.

```text
   what you have          what you do first             what you run, and where
   +------------+  hash  +-------------------+  only  +--------------------------------+
   | a file     |------->| file, strings,    |------->| VM with no network, snapshot,   |
   | you did    |        | entropy, readelf  |  if    | tracer attached (strace, gdb)   |
   | not write  |        | (never executes)  | needed | notes: hash, versions, commands |
   +------------+        +-------------------+        +--------------------------------+
```

## 26.2 A stripped, statically linked program

Chapter 3 introduced both words. **Stripped**: the symbol table is gone, so no function has a name. **Statically linked**: the C library is part of the file, so the program has not 20 functions but hundreds, and the dynamic symbol table that names its imports is empty (`ltrace` is of no use, Chapter 13). This is how a lot of embedded and "single-file" software is shipped. `keycheck` is ours: a tiny licence check (the source is withheld until §26.3), built with `gcc -O1 -static -s`.

<!-- run: file out/keycheck | cut -c1-110 -->
```text
$ file out/keycheck | cut -c1-110
out/keycheck: ELF 64-bit LSB executable, x86-64, version 1 (SYSV), statically linked, BuildID[sha1]=a3ee9ad69c
```

<!-- run: ls -l out/keycheck | awk '{print $5, $9}' -->
```text
$ ls -l out/keycheck | awk '{print $5, $9}'
735512 out/keycheck
```

735,512 bytes for a program with three strings. The strings it prints are there, among thousands of others from the library:

<!-- run: strings -n 4 out/keycheck | wc -l -->
```text
$ strings -n 4 out/keycheck | wc -l
3825
```

<!-- run: strings out/keycheck | grep -n 'ember\|access\|usage' -->
```text
$ strings out/keycheck | grep -n 'ember\|access\|usage'
2162:@@usage: keycheck KEY
2163:ember-37
2164:access granted: vault opened
2165:access denied
2451:September
2453:November
2454:December
2904:Can not access a needed shared library
```

Four of them are ours (`usage:`, `ember-37`, `access granted` and `access denied`) and the rest is noise (some of it, like `September`, is the library's date names). Notice that `ember-37` sits between two of the program's messages: a licence key stored as a plain string, which a program that wanted to protect it would not do. Keep that in mind; we will first find the program the proper way. Ghidra's analysis finds this many functions:

<!-- run: wc -l < out/keycheck.functions -->
```text
$ wc -l < out/keycheck.functions
720
```

<!-- expect: wc -l < out/keycheck.functions => 720 -->

720 functions (this number belongs to this build and this C library), and **none of them is called `main`**. In fact Ghidra did not find `main` at all, as the next paragraphs show. Which of the 720 is the programmer's? Chapter 4 gave us the method: the C start-up code `_start` calls `__libc_start_main` with the address of `main` in `rdi`. `findmain.py` of Chapter 4 does that for a dynamically linked program, but it does not understand this build's `addr32 call` (the assembler's way of writing a call with a 32-bit address), so here is the manual version, which is two commands:

<!-- run: ./show.sh start -->
```text
$ ./show.sh start
  401798:       mov    rdi,0x4018a5
  40179f:       addr32 call 0x404260
```

The `mov rdi, 0x4018a5` just before the call is the address of `main`. (Ghidra's analysis does not follow this call because it goes through the library's start-up routine, so it did not make a function there; a helper in this chapter, `gh.sh`, runs a script that creates the function and decompiles it.) The answer key is the unstripped twin built from the same source with the same flags, `keycheck_sym`:

<!-- run: nm out/keycheck_sym | grep -w main -->
```text
$ nm out/keycheck_sym | grep -w main
00000000004018a5 T main
```

The addresses agree. This is the same device the curl case study used: the stripped and unstripped builds have the same code at the same addresses, so the unstripped one is an **answer key** for the tutorial and you never have one in real work. Run the decompiler on the address:

<!-- run: ./gh.sh out/keycheck ReDecompileAt 0x4018a5 -->
```text
$ ./gh.sh out/keycheck ReDecompileAt 0x4018a5
undefined4 FUN_004018a5(int param_1,long param_2)

{
  int iVar1;
  undefined4 uVar2;

  if (param_1 < 2) {
    FUN_00405080("usage: keycheck KEY");
    uVar2 = 2;
  }
  else {
    iVar1 = thunk_FUN_004130d0(*(undefined8 *)(param_2 + 8),"ember-37");
    if (iVar1 == 0) {
      FUN_00405080("access granted: vault opened");
      uVar2 = 0;
    }
    else {
      FUN_00405080("access denied");
      uVar2 = 1;
    }
  }
  return uVar2;
}
```

Compare this with Chapter 5's output: it reads fine, with one difference. Every call goes to `FUN_xxxxxxxx`, because there are no names. `FUN_00405080` is called with each message, so it is probably `puts` (or `printf`); `thunk_FUN_004130d0` is called with `argv[1]` and the key, so it compares two strings. These are **guesses from usage**. §26.3 turns them into evidence.

## 26.3 Naming the library

The library code in the file was compiled once, by the library's authors, and is the same in every program that links the same version of the same library. If you have **another** program with symbols that was linked against the same library, you can recognize the library functions by their bytes. This is the principle of IDA's FLIRT signatures and of Ghidra's **Function ID** databases (Chapter 10 discussed the latter), and it is small enough to do by hand. `ref.c` is a different program (it prints, allocates and compares strings), built in the same way with symbols (`ref_sym`):

<!-- run: nm out/ref_sym | wc -l -->
```text
$ nm out/ref_sym | wc -l
1927
```

`sigmatch.py` takes the stripped program, Ghidra's list of its functions, and the reference, and copies the name of every function whose bytes match:

<!-- listing: sigmatch.py:1-10 -->
```python
#!/usr/bin/env python3
"""sigmatch.py STRIPPED FUNCTIONS REFERENCE [MAPFILE] - name the library functions of a stripped static program by comparing their bytes with a reference
program built against the same library: the idea of Ghidra's Function ID and IDA's FLIRT, in 40 lines.

  STRIPPED    the stripped static program
  FUNCTIONS   Ghidra's list for it (address size name per line; `ghidra.sh STRIPPED functions`)
  REFERENCE   an UNSTRIPPED static program built from the same library (a different program is fine: only the library code is compared)
For each function (24 bytes or more) the instruction bytes are compared after the 4-byte operands of call/jmp (E8/E9) are zeroed (they point at other
functions, which are at different addresses in the two programs). Equal size and equal bytes: the name is copied. Prints a summary; MAPFILE gets 'address name'."""
import hashlib, re, subprocess, sys
```

<!-- run: python3 sigmatch.py out/keycheck out/keycheck.functions out/ref_sym out/keycheck.names -->
```text
$ python3 sigmatch.py out/keycheck out/keycheck.functions out/ref_sym out/keycheck.names
658 functions of 24 bytes or more; 299 named from the reference (45%)
```

45% of the functions of 24 bytes or more get a name from a different program that shares nothing with `keycheck` but its library. They do not all match, because the bytes of a function contain addresses (rip-relative data references and calls to other functions) that depend on where everything ended up: we mask the call operands, and the data references we leave alone, so functions that touch data usually differ. That is the usual trade-off: signatures are a **partial** answer. Real databases mask more carefully and bring thousands of signatures. Now apply the names to the decompiled `main` (`namefuncs.py` replaces `FUN_...` by the matched names):

<!-- run: ./gh.sh out/keycheck ReDecompileAt 0x4018a5 | python3 namefuncs.py out/keycheck.names -->
```text
$ ./gh.sh out/keycheck ReDecompileAt 0x4018a5 | python3 namefuncs.py out/keycheck.names
undefined4 FUN_004018a5(int param_1,long param_2)

{
  int iVar1;
  undefined4 uVar2;

  if (param_1 < 2) {
    _IO_puts("usage: keycheck KEY");
    uVar2 = 2;
  }
  else {
    iVar1 = strcmp_ifunc(*(undefined8 *)(param_2 + 8),"ember-37");
    if (iVar1 == 0) {
      _IO_puts("access granted: vault opened");
      uVar2 = 0;
    }
    else {
      _IO_puts("access denied");
      uVar2 = 1;
    }
  }
  return uVar2;
}
```

`FUN_00405080` is `_IO_puts`, which is what `puts` is called in this library (the public name is an alias). And the comparison is `strcmp_ifunc`: this is a detail worth stopping at. In a modern C library `strcmp` has several implementations (for different processors), and the program calls it through a small table that is filled at start-up by an **indirect function** (IFUNC): a resolver chooses the implementation. What we matched is the resolver. It is the right function; you only know it by understanding that name. The call goes to a stub at `0x401120`, which jumps through a slot in the **global offset table**, and the relocation table says what fills that slot when the program starts:

<!-- run: ./show.sh stub -->
```text
$ ./show.sh stub
  401120:       endbr64
  401124:       jmp    QWORD PTR [rip+0xaef56]        # 0x4b0080
```

<!-- run: readelf -rW out/keycheck | grep 4130d0 -->
```text
$ readelf -rW out/keycheck | grep 4130d0
00000000004b0080  0000000000000025 R_X86_64_IRELATIVE                        4130d0
```

`R_X86_64_IRELATIVE` with the value `4130d0` means: "at start-up, call the function at `0x4130d0` and store what it returns in the slot at `0x4b0080`". That function is the resolver `strcmp_ifunc`; the slot then holds the address of the chosen `strcmp`.

The program is then:

<!-- listing: samples/keycheck.c -->
```c
/* keycheck.c - a small "licence check" used to show packing and stripping. Written for this book; harmless.
   keycheck KEY   prints whether KEY is accepted. The right key is stored as a plain string: the point is how hard the program is to *reach*. */
#include <stdio.h>
#include <string.h>

static int check(const char *key) { return strcmp(key, "ember-37") == 0; }

int main(int argc, char **argv) {
    if (argc < 2) { puts("usage: keycheck KEY"); return 2; }
    if (check(argv[1])) { puts("access granted: vault opened"); return 0; }
    puts("access denied");
    return 1;
}
```

The answer key agrees with what the decompiler and the names gave: `usage` if there is no argument, `strcmp` of `argv[1]` with `"ember-37"`, then two messages. For the other 99% of the program, the library, you do not need names: **you read from `main` outwards and stop at the library**. A static binary of 720 functions is a program of one function plus a library; the cost is that you must recognize where the one ends.

## 26.4 A packed executable

A **packer** compresses (and sometimes encrypts) a program and wraps it in a small program, a **stub**, that restores the original in memory and jumps to it. The file you hold is the stub plus the compressed data. Chapter 3 met UPX, the most common open-source packer, in one example. Here is the whole path, with `keycheck` packed by `upx --lzma`:

```text
   on disk                                          in memory, after the stub has run
   +-----------------------+                        +-----------------------------+
   | ELF header            |                        | the ORIGINAL program:       |
   | stub  (a few hundred  |   the stub reads       |   .text   (code)            |
   |        bytes of code) | ---------------------> |   .rodata (strings)         |
   | compressed original   |   decompresses into    |   .data                     |
   | (looks random)        |   memory, then jumps   |   at its original addresses |
   +-----------------------+   to the original's    +-----------------------------+
                               entry point
```

<!-- run: ls -l out/keycheck out/keycheck_upx | awk '{print $5, $9}' -->
```text
$ ls -l out/keycheck out/keycheck_upx | awk '{print $5, $9}'
735512 out/keycheck
265500 out/keycheck_upx
```

The packed file is 265,500 bytes instead of 735,512. What gives it away? Everything Chapter 3 taught, in one place:

<!-- run: readelf -SW out/keycheck_upx 2>&1 | head -3 -->
```text
$ readelf -SW out/keycheck_upx 2>&1 | head -3
There are no sections in this file.
```

<!-- run: readelf -lW out/keycheck_upx | sed -n 6,12p -->
```text
$ readelf -lW out/keycheck_upx | sed -n 6,12p
Program Headers:
  Type           Offset   VirtAddr           PhysAddr           FileSiz  MemSiz   Flg Align
  LOAD           0x000000 0x0000000000400000 0x0000000000400000 0x001000 0x0b7268 RW  0x1000
  LOAD           0x000000 0x00000000004b8000 0x00000000004b8000 0x0406be 0x0406be R E 0x1000
  GNU_STACK      0x000000 0x0000000000000000 0x0000000000000000 0x000000 0x000000 RW  0x10
```

- **No section headers**, so no `.text` and no names for anything.
- **Two `LOAD` segments only.** The first has `FileSiz 0x001000` and `MemSiz 0x0b7268`: it takes 4 KiB from the file but asks the system for 750 KiB of writable memory. **That is the room the stub unpacks into.**
- An **entry point** (`0x4f72b0`) that is in the *second* segment, near the end of the file, not at the start of the code.
- Entropy near the maximum, and no strings (`strings` finds nothing of ours):

<!-- run: strings out/keycheck_upx | grep -c 'ember\|access' -->
```text
$ strings out/keycheck_upx | grep -c 'ember\|access'
0
```

<!-- run: python3 ../03-identifying-an-executable/identify.py --entropy out/keycheck_upx -->
```text
$ python3 ../03-identifying-an-executable/identify.py --entropy out/keycheck_upx
8.0
```

For UPX itself there is a direct test. The packer finds its own marker, and it can **undo** its work:

<!-- run: upx -t out/keycheck_upx -->
```text
$ upx -t out/keycheck_upx
                       Ultimate Packer for eXecutables
                          Copyright (C) 1996 - 2024
UPX 4.2.4       Markus Oberhumer, Laszlo Molnar & John Reiser    May 9th 2024

testing out/keycheck_upx [OK]

Tested 1 file.
```

<!-- run: upx -l out/keycheck_upx | tail -2 -->
```text
$ upx -l out/keycheck_upx | tail -2
   --------------------   ------   -----------   -----------
    735512 ->    265500   36.10%   linux/amd64   out/keycheck_upx
```

<!-- run: upx -d -q -o out/keycheck_unpacked out/keycheck_upx >/dev/null 2>&1; cmp out/keycheck_unpacked out/keycheck && echo identical to the file before packing -->
```text
$ upx -d -q -o out/keycheck_unpacked out/keycheck_upx >/dev/null 2>&1; cmp out/keycheck_unpacked out/keycheck && echo identical to the file before packing
identical to the file before packing
```

The unpacked file is **byte for byte** the file that was packed. For a packer that does not alter what it packs, unpacking is not an approximation: it restores the original. So with UPX the packed sample costs you one command.

### When the packer's own tool refuses

The people who write harmful programs know `upx -d`, so they destroy the packer's markers. The stub does not need them: it works on the data around them. `bend.py` overwrites the three signatures (`UPX!` and the two section names) of the packed file:

<!-- run: python3 bend.py out/keycheck_upx out/keycheck_bent -->
```text
$ python3 bend.py out/keycheck_upx out/keycheck_bent
bend.py: overwrote 3 signatures
```

<!-- run: upx -d -q -o out/keycheck_bent_unpacked out/keycheck_bent 2>&1 | tail -3 -->
```text
$ upx -d -q -o out/keycheck_bent_unpacked out/keycheck_bent 2>&1 | tail -3
upx: out/keycheck_bent: NotPackedException: not packed by UPX

Unpacked 0 files.
```

The tool says "not packed by UPX", and the file still runs:

<!-- run: ./safe-run.sh out/keycheck_bent ember-37 | tail -1 -->
```text
$ ./safe-run.sh out/keycheck_bent ember-37 | tail -1
access granted: vault opened
```

Now the only way left is **to let it unpack itself and look at memory**. The stub does its work before the original program does anything visible, so the plan is: stop the program *after* the stub and *before* the original finishes, and read the memory. The first system call that the **original** program makes (the `write` of its first line) is such a place. `unpack.gdb`:

<!-- listing: unpack.gdb:1-12 -->
```text
# unpack.gdb - let a packed program unpack itself, then dump its memory (section 26.4).
#   gdb -q -batch -x unpack.gdb --args out/keycheck_bent ember-37
# The packer's stub decompresses the original program into memory and jumps to it. The first system call the ORIGINAL program makes (here: write,
# for the first line it prints) comes after that, so we stop there and the original's code and data are in memory.
set pagination off
set confirm off
set debuginfod enabled off
catch syscall write
run
dump binary memory out/dump_text.bin 0x401000 0x486000
dump binary memory out/dump_rodata.bin 0x486000 0x4b0000
kill
```

<!-- run: gdb -q -batch -x unpack.gdb --args out/keycheck_bent ember-37 2>&1 | grep -c 'call to syscall write' -->
```text
$ gdb -q -batch -x unpack.gdb --args out/keycheck_bent ember-37 2>&1 | grep -c 'call to syscall write'
1
```

The script wrote two files: the memory of the original's code and of its read-only data, at the addresses where the original program has them (they are `LOAD` segments of the unpacked program: `0x401000` to `0x486000` for the code, `0x486000` to `0x4b0000` for the strings). Does the dump contain the original? Check it against the file we packed:

<!-- run: python3 compare_dump.py -->
```text
$ python3 compare_dump.py
.text     543805 bytes at 0x401180: identical
.rodata   116092 bytes at 0x486000: identical
```

Every byte of the original `.text` and `.rodata` is in the dump. **An unpacked program in memory is the original**, whatever the packer did to the file. And the strings are there to find:

<!-- run: strings -n 8 out/dump_rodata.bin | grep 'ember\|access granted\|usage' -->
```text
$ strings -n 8 out/dump_rodata.bin | grep 'ember\|access granted\|usage'
@@usage: keycheck KEY
ember-37
access granted: vault opened
September
November
December
```

The dump is a raw file with no headers: you load it into Ghidra as in Chapter 25, with the processor `x86:LE:64:default` and the base address of the segment (here `0x401000`). To get a **runnable, complete** file back (imports, the right headers) is what **dump and rebuild** tools do for Windows executables (the Windows chapters of this book); on Linux, for static programs, the memory image is usually all you want.

What a different packer would change, honestly: this stub does only decompression. A packer that *encrypts* with a key computed at run time, or that unpacks in several layers, or that unpacks only a function at a time and re-packs it, makes the "stop at the first `write`" trick insufficient; you look instead for the moments when memory becomes executable (`mprotect`, `mmap` with `PROT_EXEC`: §26.7 does exactly this).

## 26.5 Anti-debugging

A program can ask whether it is being watched, and change what it does. We saw one such check in Chapter 8 (`ptrace(PTRACE_TRACEME)` fails if you are already traced). `antidebug` has three, all small. The program (the answer key; its source stays withheld in the exercises of the stripped version):

<!-- listing: samples/antidebug.c:1-41 -->
```c
/* antidebug.c - three ways a program can notice that it is being watched. Written for this book; harmless: it prints text.
   (Chapter 8 showed the first one alone.)  Run normally it prints a token. Under a debugger or a tracer it refuses. */
#include <stdio.h>
#include <string.h>
#include <stdlib.h>
#include <unistd.h>
#include <sys/ptrace.h>

/* 1: a process can have only one tracer; if PTRACE_TRACEME fails, somebody already is one */
__attribute__((noinline)) int check_traceme(void) { return ptrace(PTRACE_TRACEME, 0, 0, 0) == -1; }

/* 2: the kernel says who traces us, in /proc/self/status: "TracerPid: 0" when nobody does */
__attribute__((noinline)) int check_tracerpid(void) {
    FILE *f = fopen("/proc/self/status", "r");
    char line[256];
    int pid = 0;
    if (!f) return 0;
    while (fgets(line, sizeof line, f))
        if (sscanf(line, "TracerPid: %d", &pid) == 1) break;
    fclose(f);
    return pid != 0;
}

/* 3: who started us? a debugger or tracer is often the parent process */
__attribute__((noinline)) int check_parent(void) {
    char path[64], name[64] = "";
    snprintf(path, sizeof path, "/proc/%d/comm", (int)getppid());
    FILE *f = fopen(path, "r");
    if (!f) return 0;
    if (fgets(name, sizeof name, f)) name[strcspn(name, "\n")] = 0;
    fclose(f);
    return !strcmp(name, "gdb") || !strcmp(name, "strace") || !strcmp(name, "ltrace") || !strcmp(name, "lldb");
}

int main(void) {
    /* the order matters: a successful PTRACE_TRACEME makes our parent our tracer, so asking /proc afterwards would always say "watched" */
    int b = check_tracerpid(), c = check_parent(), a = check_traceme();
    if (a || b || c) { printf("watched (%d%d%d): refusing to continue\n", a, b, c); return 99; }
    puts("clean: token=ZX-4711");
    return 0;
}
```

Run it three ways:

<!-- run: ./out/antidebug -->
```text
$ ./out/antidebug
clean: token=ZX-4711
```

<!-- run: strace -f -o /dev/null ./out/antidebug -->
```text
$ strace -f -o /dev/null ./out/antidebug
watched (111): refusing to continue
```

<!-- run: gdb -q -batch -ex 'set debuginfod enabled off' -ex run ./out/antidebug 2>&1 | grep watched -->
```text
$ gdb -q -batch -ex 'set debuginfod enabled off' -ex run ./out/antidebug 2>&1 | grep watched
watched (111): refusing to continue
```

The digits are the three checks (`traceme`, `tracerpid`, `parent`): under both `strace` and `gdb` all three fire. There was a mistake in an earlier draft of this sample worth recording, because it is the kind of thing that happens to protection authors too: it ran the `PTRACE_TRACEME` check first. A *successful* `PTRACE_TRACEME` makes the parent process the tracer of the child, so the second check (`TracerPid` in `/proc/self/status`) then said "watched" in **every** run, including the normal one. The order in `main` is the fix, and the explanation is the sentence to remember: a check that has a side effect can contaminate the next check.

| Check | What it asks | Why a debugger fails it | The counter |
|---|---|---|---|
| `ptrace(PTRACE_TRACEME)` | may I be traced? | a process has one tracer: yours | make the call return 0; or start the program as the tracer of a child (`gdb` attach after the call) |
| `TracerPid` in `/proc/self/status` | does anybody trace me? | the kernel says: your debugger | make the function return 0; or hide `/proc` from the program |
| the parent's name in `/proc/PPID/comm` | who started me? | the parent is `gdb` | start it by another path (`gdb` attaching to a running process, or through a launcher with another name) |

You do not have to **understand** every check to get past them; you have to put the function in a debugger, and make it say "nobody". `bypass.gdb` puts a breakpoint at each check, with `commands` that make the function return 0 at once:

<!-- listing: bypass.gdb:1-25 -->
```text
# bypass.gdb - make the three checks of antidebug report "nobody is watching", from inside the debugger (section 26.5).
#   gdb -q -batch -x bypass.gdb --args out/antidebug
# The addresses are those of the three functions (found with `nm` in the unstripped build, or with Ghidra in the stripped one: the two builds have
# identical code at identical addresses). A breakpoint with `commands` that makes the function return 0 at once skips its body.
set pagination off
set debuginfod enabled off
break check_traceme
commands
  silent
  return (int)0
  continue
end
break check_tracerpid
commands
  silent
  return (int)0
  continue
end
break check_parent
commands
  silent
  return (int)0
  continue
end
run
```

<!-- run: gdb -q -batch -x bypass.gdb --args out/antidebug 2>&1 | grep 'clean\|watched' -->
```text
$ gdb -q -batch -x bypass.gdb --args out/antidebug 2>&1 | grep 'clean\|watched'
clean: token=ZX-4711
```

With debug information (here, symbols), `return 0` is enough; without it, gdb asks for an explicit cast (`return (int)0`): a small thing that stops people at midnight. **If the program is stripped**, you find the three functions yourself: they are the three calls in `main`, in order, and `main` is found as in §26.2. The stripped twin `antidebug_s` has the same code at the same addresses (Exercise 4).

What these checks do and do not do. They cost you minutes, not hours, and a **real** protection piles up many more: timing (`rdtsc` before and after a block; a debugger's single-stepping makes it slow), a **self-check** that computes a checksum of its own code to detect software breakpoints (the `int3` byte), threads that watch each other, exceptions delivered on purpose to see whether the debugger swallows them. This chapter built three of the simplest; it did not build the rest. What none of them can stop: **the program is still a sequence of instructions that the machine executes**, so if you control the machine (an emulator, a hypervisor, a kernel module) you control what it asks. That path is costly and outside what this book covers.

## 26.6 Obfuscation: flattening, opaque predicates, hidden strings

Obfuscation changes *how a program is written*, not what it does. Two programs have the same behavior, and one is meant to be hard to read. `plain.c` is the readable one: it scores a string (3 points for a digit, 1 for a letter, stop at anything else, at most 100). `flat.c` is the same function after two transformations that tools do automatically, done here by hand so that you can see them. First, the plain version:

<!-- listing: samples/plain.c:1-22 -->
```c
/* plain.c - the same program as flat.c written the ordinary way. It is the answer key for the obfuscated version (section 26.6). */
#include <stdio.h>
#include <stdlib.h>

/* score: 3 points for every digit, 1 for every letter; stops at the first other character; the result is capped at 100 */
int score(const char *s) {
    int total = 0;
    for (int i = 0; s[i]; i++) {
        char c = s[i];
        if (c >= '0' && c <= '9') total += 3;
        else if ((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')) total += 1;
        else break;
        if (total > 100) total = 100;
    }
    return total;
}

int main(int argc, char **argv) {
    if (argc < 2) { puts("usage: plain TEXT"); return 2; }
    printf("score %d\n", score(argv[1]));
    return 0;
}
```

And the two behave identically: the four inputs below give the same scores in both.

<!-- run: for t in abc 12ab "ab cd" x1y2; do echo "$t: $(./out/plain "$t") / $(./out/flat "$t")"; done -->
```text
$ for t in abc 12ab "ab cd" x1y2; do echo "$t: $(./out/plain "$t") / $(./out/flat "$t")"; done
abc: score 3 / score 3
12ab: score 8 / score 8
ab cd: score 2 / score 2
x1y2: score 8 / score 8
```

### What Ghidra shows

The flattened version (`flat`, `-O0`; the source is withheld until we have looked at its behavior). The first lines of Ghidra's decompilation of `score`:

<!-- run: ../../tools/ghidra.sh out/flat decompile score | sed -n 3,28p -->
```text
$ ../../tools/ghidra.sh out/flat decompile score | sed -n 3,28p
{
  char local_15;
  int local_14;
  int local_10;
  uint local_c;

  local_14 = 0;
  local_10 = 0;
  local_c = 0;
  local_15 = '\0';
  while( true ) {
    do {
      while (local_c == 9) {
        local_14 = local_14 * 7 + 1;
        local_c = 8;
      }
    } while (9 < local_c);
    if (local_c == 8) break;
    if (local_c < 9) {
      if (local_c == 7) {
        local_10 = local_10 + 1;
        local_c = 1;
      }
      else if (local_c < 8) {
        if (local_c == 6) {
```

You see no loop over a string and no digits or letters tests in order: you see a variable (`local_c`) compared with numbers, and **assigned** a new number in each branch. This is **control-flow flattening**: the function's blocks (the real loop, the tests) have been put in one big `switch` inside one infinite loop, and the variable says which block runs next. The original structure (loops, ifs) is in the **values** that are assigned, not in the shape of the code. It defeats the decompiler's job, which is to recover structure from shape.

### What a debugger shows: the state graph

The structure is recoverable from a *run*. The state variable is a local of `score` (at `[rbp-4]`, the 4-byte value that is compared with 9, 8, 7... in the disassembly), and we watch every change of it. `states.gdb`:

<!-- listing: states.gdb:1-20 -->
```text
# states.gdb - print every new value of flat's state variable (section 26.6). Run:  gdb -q -batch -x states.gdb --args out/flat TEXT
# The state variable is the 4-byte local at [rbp-4] of score() (read off the disassembly: it is the one compared with 9, 8, 7 ...).
# The second breakpoint is score's final pop rbp, just before ret (also from the disassembly): there the watchpoint is deleted, so that nothing after score is shown.
set pagination off
set debuginfod enabled off
break score
run
watch *(int *)($rbp - 4)
commands
  silent
  printf "state %d\n", *(int *)($rbp - 4)
  continue
end
break *0x401342
commands
  silent
  delete 2
  continue
end
continue
```

<!-- run: ./statesrun.sh a1 "" -->
```text
$ ./statesrun.sh a1 ""
input 'a1':
0 1 2 4 5 6 7 1 2 3 6 7 1 8
input '':
0 1 8
```

For `"a1"` the machine goes 0, 1, 2, 4, 5, 6, 7, 1, 2, 3, 6, 7, 1, 8. Read it as a story. State 1 is run first for each character and last of all (it is the loop test: `s[i]` true or false). After 1 comes 2, which looks at the character. For the letter `a` it then goes through 4, 5, 6, 7 and back to 1; for the digit `1` through 3, 6, 7 and back to 1. For the empty string it goes 0, 1, 8: test, then done. Put the **edges** from many inputs together and you have the graph:

```text
                    +-------------------------------------------+
                    v                                           |
    0 --> 1 --(char?)--> 2 --(digit)--> 3 -----+                |
          |              |                     v                |
          |              +--(not digit)--> 4 --(letter)--> 5 --> 6 --> 7 --+
          |                                |                              |
          +--(end of string)--> 8 <--(other)+                              |
                                ^                                           |
                                +-------------------------------------------+ (7 goes back to 1)
                    9 (never reached)
```

(State 1 is entered from 0 and from 7.) That graph is `plain.c`: a loop (1 → 2 → ... → 7 → 1) with a test at the top and two exits, and a counter (state 6 is the cap at 100; 3 adds 3, 5 adds 1). **No state 9 ever appears**, though the code assigns it: 9 is the **opaque predicate's** dead branch: `c * (c + 1) % 2 == 0` is true for *every* integer (the product of two consecutive integers is even), but a decompiler cannot easily know that and shows both branches. A trace tells you which branch is dead without any algebra. A small script, `flatgraph.py`, does this for a list of inputs and prints the edges:

<!-- run: python3 flatgraph.py -->
```text
$ python3 flatgraph.py
edges: 0->1 1->2 1->8 2->3 2->4 3->6 4->5 4->8 5->6 6->7 7->1
states never seen: [9]
```

The flat program has a pleasant property for the analyst: **the trace is the unflattening**. The cost is that a trace shows only the paths the inputs took, so you choose inputs to cover the code (here, a letter, a digit, a cap, a stop) and you say, in your report, that state 9 was **not reached by any of the inputs tried**: a claim of absence from tests is weaker than a proof, and the proof here is the arithmetic of the opaque predicate.

### Strings that are not there

`flat.c` also hides its text. The messages `usage:` and `score %d` are not in the file:

<!-- expect: strings out/flat | grep -c 'usage:' => 0 -->

`strings` finds no `usage:` (it does find the *name* `usage_enc`, because this build keeps its symbols; the stripped build `flat_s` does not have even that). They are stored as byte arrays, each byte XORed with a **rolling key**, and decoded at run time by a small function (`unmask`). You can find the decoder, and the key, in its disassembly. The two lines that matter:

<!-- run: objdump -d -M intel --no-show-raw-insn out/flat --disassemble=unmask | grep -E '0x37|0x11|xor' | expand -->
```text
$ objdump -d -M intel --no-show-raw-insn out/flat --disassemble=unmask | grep -E '0x37|0x11|xor' | expand
  401357:       mov    BYTE PTR [rbp-0x5],0x37
  401374:       xor    al,BYTE PTR [rbp-0x5]
  40138a:       add    BYTE PTR [rbp-0x5],0x11
```

The key starts at `0x37`, each byte is XORed with it (`xor al, [rbp-5]`), and the key grows by `0x11` (`add [rbp-5], 0x11`) after every byte. With that, the table decodes; `decode_strings.py` reads it from the binary (the table is the symbol `usage_enc`; in a stripped file you find it from the decoder's arguments) and prints the text:

<!-- run: python3 decode_strings.py out/flat -->
```text
$ python3 decode_strings.py out/flat
fmt_enc     9 bytes at 0x402020: b'score %d\n'
usage_enc  16 bytes at 0x402010: b'usage: flat TEXT'
```

This is a typical hidden-strings scheme: not strong (the key is in the program, as it has to be), but enough to defeat `strings` and a first look. **The way through is always the decoder**: find the function that is called before every use of a message, read what it does, and decode the table yourself, or let the program decode it in a debugger (break after `unmask`, `x/s` the buffer).

The answer key, `flat.c`, is in the repository (it is the file the checker reads). One caution about *reading this chapter's result at other optimization levels*: `flat` is built with `-O0` on purpose. An optimizing compiler removes some of this by itself (it can prove the dead branch dead, and shorten the state transitions), so obfuscation tools work on the compiler's intermediate form and at the machine level, not on source like this. We did not measure this here.

## 26.7 Code that does not exist until it runs

`selfmod` stores a function as **data**. The function that checks the key is not in the file as code at all: it is a 20-byte array, masked with a single byte, decoded at run time into a new page of memory, made executable, and called through a pointer. A debugger knows nothing about it before it runs, and Ghidra cannot disassemble data that looks like data. First what is visible: the file and Ghidra's decompilation of `main`:

<!-- run: ./out/selfmod nothing; strings out/selfmod | grep selfmod -->
```text
$ ./out/selfmod nothing; strings out/selfmod | grep selfmod
selfmod: key refused
usage: selfmod KEY
selfmod: key accepted
selfmod: key refused
selfmod.c
```

<!-- run: ../../tools/ghidra.sh out/selfmod decompile main | sed -n 3,30p -->
```text
$ ../../tools/ghidra.sh out/selfmod decompile main | sed -n 3,30p
{
  int iVar1;
  code *__addr;
  long lVar2;
  size_t sVar3;
  undefined8 uVar4;

  if (param_1 < 2) {
    puts("usage: selfmod KEY");
    uVar4 = 2;
  }
  else {
    __addr = mmap((void *)0x0,0x1000,3,0x22,-1,0);
    if (__addr == (code *)0xffffffffffffffff) {
      uVar4 = 3;
    }
    else {
      lVar2 = 0;
      do {
        __addr[lVar2] = (code)((&blob)[lVar2] ^ 0x5c);
        lVar2 = lVar2 + 1;
      } while (lVar2 != 0x14);
      mprotect(__addr,0x1000,5);
      iVar1 = (*__addr)(*(undefined8 *)(param_2 + 8));
      if ((iVar1 == -0x70958501) && (sVar3 = strlen(*(char **)(param_2 + 8)), sVar3 == 8)) {
        puts("selfmod: key accepted");
        return 0;
```

Read it: `mmap` a page (flags 3 = read and write, never execute); a loop `page[i] = blob[i] ^ 0x5c` (decode); `mprotect(page, 4096, 5)`, where 5 is `PROT_READ | PROT_EXEC` (now it can run, and cannot be written); then the page is **called** through a pointer. The comparison value and the length are in the program, and the **hash function** is in the page. Two ways in.

**Statically**, decode the array yourself. The array is the program's `blob` (a data symbol in this build, an address you find from the loop in a stripped one) and the key is `0x5c`:

<!-- run: python3 decode_blob.py out/selfmod -->
```text
$ python3 decode_blob.py out/selfmod
blob: 20 bytes at 0x402050
masked : 6d 9c 53 ea 4b d8 8e 28 56 37 9c 43 5d 8c 14 a3 9b b7 b3 9f
decoded: 31 c0 0f b6 17 84 d2 74 0a 6b c0 1f 01 d0 48 ff c7 eb ef c3
```

**Dynamically**, let the program decode itself and catch the moment it becomes executable, with `page.gdb`:

<!-- listing: page.gdb:1-12 -->
```text
# page.gdb - catch the moment selfmod makes its freshly decoded page executable and dump that page (section 26.7).
#   gdb -q -batch -x page.gdb --args out/selfmod KEY
# (The dynamic loader calls mprotect too, for its own reasons; the condition keeps only our call,
# whose protection is 5 = PROT_READ|PROT_EXEC.)
# mprotect(addr, len, prot): the first argument, the page's address, is in rdi when the system call starts.
set pagination off
set debuginfod enabled off
catch syscall mprotect
condition 1 $rdx == 5
run
printf "mprotect: length %ld, protection %ld (5 = read+execute)\n", $rsi, $rdx
dump binary memory out/page.bin $rdi $rdi+20
```

<!-- run: gdb -q -batch -x page.gdb --args out/selfmod lotus-12 2>&1 | grep 'mprotect:' -->
```text
$ gdb -q -batch -x page.gdb --args out/selfmod lotus-12 2>&1 | grep 'mprotect:'
mprotect: length 4096, protection 5 (5 = read+execute)
```

<!-- run: objdump -D -b binary -m i386:x86-64 -M intel out/page.bin | tail -n +8 | expand -->
```text
$ objdump -D -b binary -m i386:x86-64 -M intel out/page.bin | tail -n +8 | expand
   0:   31 c0                   xor    eax,eax
   2:   0f b6 17                movzx  edx,BYTE PTR [rdi]
   5:   84 d2                   test   dl,dl
   7:   74 0a                   je     0x13
   9:   6b c0 1f                imul   eax,eax,0x1f
   c:   01 d0                   add    eax,edx
   e:   48 ff c7                inc    rdi
  11:   eb ef                   jmp    0x2
  13:   c3                      ret
```

(The `mprotect` that is caught has protection 5: the dynamic loader calls `mprotect` too, for its own reasons, with other protections; the condition in the script keeps only ours.) The page is the same code both ways. It is a loop: `eax = 0`; for each byte `edx` of the string, `eax = eax * 31 + edx`; at the end of the string return. **A multiply by `0x1f` (31) and an add: the hash that Java's `String.hashCode` uses.** The program compares the result with the constant in `main` and checks the length is 8. That is everything the program does with your key, and you could write a program that finds a key (Exercise 6).

```text
   static view (the file)          what runs
   +-----------------+             +------------------------------+
   | blob: 5c 5c ... |  XOR 0x5c   | page (anonymous memory):     |
   | (looks like     | ----------> |   xor eax,eax                |
   |  random data)   |  mmap,      |   movzx edx,[rdi] ...        |
   +-----------------+  mprotect   |   imul eax,eax,31 ; add ...  |
                                   +------------------------------+
   Ghidra sees data               gdb sees code at 0x7fff... that no file contains
```

The general lesson: any program that creates code (a JIT compiler, a packer, an exploit, a protection) must at some point ask the kernel for memory that is **executable**. The calls `mmap` and `mprotect` with `PROT_EXEC` (value 4) are the moment to look. That is a more reliable signal than any property of the file.

## 26.8 A virtual machine: when the program is data

The strongest of the simple techniques is to stop having machine code for the secret part at all: write it as a program for a tiny **virtual machine** (a bytecode interpreter), and ship the interpreter. The machine code in the file is the *interpreter*, the same for every protected program; the *protected* logic is a table of bytes. The decompiler shows you an interpreter. Run it on `vm1`, which accepts an 8-character key:

<!-- run: ./out/vm1 mosaic-5; ./out/vm1 mosaic-6; ./out/vm1 short -->
```text
$ ./out/vm1 mosaic-5; ./out/vm1 mosaic-6; ./out/vm1 short
vm: key accepted
vm: key refused
usage: vm KEY   (8 characters)
```

The interpreter's main loop, in Ghidra (`vm1` has symbols, so we can follow the names; the stripped `vm2` of the challenge is the same program without them):

<!-- run: ../../tools/ghidra.sh out/vm1 decompile main | sed -n 3,40p -->
```text
$ ../../tools/ghidra.sh out/vm1 decompile main | sed -n 3,40p
{
  size_t sVar1;
  long lVar2;
  int *piVar3;
  char *pcVar4;
  long in_FS_OFFSET;
  byte bVar5;
  undefined1 *local_58;
  int local_50 [2];
  int local_48;
  int local_44;
  char *local_20;
  long local_10;

  bVar5 = 0;
  local_10 = *(long *)(in_FS_OFFSET + 0x28);
  if (1 < param_1) {
    pcVar4 = *(char **)(param_2 + 8);
    sVar1 = strlen(pcVar4);
    if (sVar1 == 8) {
      piVar3 = local_50;
      for (lVar2 = 0xc; lVar2 != 0; lVar2 = lVar2 + -1) {
        *piVar3 = 0;
        piVar3 = piVar3 + (ulong)bVar5 * -2 + 1;
      }
      local_58 = bytecode;
      local_20 = pcVar4;
      do {
        lVar2 = (long)local_50[0];
        local_50[0] = local_50[0] + 1;
        (*(code *)(&handlers)[(byte)local_58[lVar2]])(&local_58);
      } while (local_44 == 0);
      if (local_48 == 0) {
        pcVar4 = "vm: key accepted";
      }
      else {
        pcVar4 = "vm: key refused";
```

Read the loop. A `vm_t` structure has a pointer to the code, a program counter, a stack. `main` loops: fetch the byte at `code[pc]`, increment `pc`, and call the handler that the table `handlers` holds for that byte, passing it a pointer to the machine: an **indirect call through a table of function pointers**, the dispatch that Chapter 12 introduced. Each handler is a small function. The way to read the program is the way to read any interpreter:

1. **Find the table of handlers**, and the bytecode. `vmtools.py find` reads them from the `lea` instructions before the indirect call, which works on a stripped file:

<!-- run: python3 vmtools.py find out/vm1 -->
```text
$ python3 vmtools.py find out/vm1
bytecode at 0x402060, handler table at 0x403de0
```

<!-- run: python3 vmtools.py table out/vm1 -->
```text
$ python3 vmtools.py table out/vm1
opcode 0 -> 0x401176 op_loadin
opcode 1 -> 0x4011a7 op_xori
opcode 2 -> 0x4011cb op_addi
opcode 3 -> 0x4011fb op_eq
opcode 4 -> 0x40122c op_end
```

2. **Work out what each handler does**, from its code. The first argument, `rdi`, is a pointer to the machine. Three handlers (a typical one, the one that can fail, and the shortest):

<!-- run: ./vmhandlers.sh -->
```text
$ ./vmhandlers.sh
00000000004011a7 <op_xori>:
  4011a7:       endbr64
  4011ab:       mov    rcx,QWORD PTR [rdi]
  4011ae:       mov    edx,DWORD PTR [rdi+0x8]
  4011b1:       lea    eax,[rdx+0x1]
  4011b4:       mov    DWORD PTR [rdi+0x8],eax
  4011b7:       mov    eax,DWORD PTR [rdi+0xc]
  4011ba:       sub    eax,0x1
  4011bd:       cdqe
  4011bf:       movsxd rdx,edx
  4011c2:       movzx  edx,BYTE PTR [rcx+rdx*1]
  4011c6:       xor    DWORD PTR [rdi+rax*4+0x18],edx
  4011ca:       ret
00000000004011fb <op_eq>:
  4011fb:       endbr64
  4011ff:       mov    eax,DWORD PTR [rdi+0xc]
  401202:       sub    eax,0x1
  401205:       mov    DWORD PTR [rdi+0xc],eax
  401208:       cdqe
  40120a:       mov    edx,DWORD PTR [rdi+rax*4+0x18]
  40120e:       mov    rcx,QWORD PTR [rdi]
  401211:       mov    eax,DWORD PTR [rdi+0x8]
  401214:       lea    esi,[rax+0x1]
  401217:       mov    DWORD PTR [rdi+0x8],esi
  40121a:       cdqe
  40121c:       movzx  eax,BYTE PTR [rcx+rax*1]
  401220:       cmp    edx,eax
  401222:       je     40122b <op_eq+0x30>
  401224:       mov    DWORD PTR [rdi+0x10],0x1
  40122b:       ret
000000000040122c <op_end>:
  40122c:       endbr64
  401230:       mov    DWORD PTR [rdi+0x14],0x1
  401237:       ret
```

Read `op_xori`. `[rdi]` is a pointer, which the code uses as `[rcx+rdx]` to read a byte: the **bytecode**; `[rdi+8]` is the **program counter** (`lea eax,[rdx+1]` and a store back: it moves on by one after the operand is read); `[rdi+0xc]` is a **stack depth** (`sub eax,1`: the top of the stack is at depth minus one), and the stack itself is the array at `[rdi+0x18+4*i]`. The handler XORs the top of the stack with the operand byte. `op_eq` pops the top, compares it with the operand, and if they differ writes 1 to `[rdi+0x10]`: a **fail flag**. `op_end` writes 1 to `[rdi+0x14]`: a **done flag**, the one the main loop tests. The two others read the same way: `op_addi` adds the operand (an `add dl, ...`, modulo 256, because it works on a byte) and `op_loadin` pushes a byte of the string at `[rdi+0x38]`, the key. Ghidra, which does not know this structure, shows the same facts as `param_1[1]` and `(long)param_1 + 0xc`; **defining the structure** as in Chapter 11 makes it say `vm->pc`. Opcode numbers are the position in the table: `loadin` = 0, `xori` = 1, `addi` = 2, `eq` = 3, `end` = 4.

3. **Write a disassembler** for the bytecode. It is five lines once you know the table (`vmtools.py dis BINARY MAP`):

<!-- run: python3 vmtools.py dis out/vm1 0=loadin,1=xori,2=addi,3=eq,4=end | head -12 -->
```text
$ python3 vmtools.py dis out/vm1 0=loadin,1=xori,2=addi,3=eq,4=end | head -12
  0  loadin  0
  2  xori    220
  4  addi    9
  6  eq      186
  8  loadin  1
 10  xori    215
 12  addi    153
 14  eq      81
 16  loadin  2
 18  xori    228
 20  addi    80
 22  eq      231
```

Every group of four instructions is the same shape: `loadin i; xori a; addi b; eq t`: the program checks that `((key[i] ^ a) + b) mod 256 == t` for each of 8 positions. There are no loops and no tests between characters: it is a list of **eight independent equations**, and each has one unknown. Solve each by undoing the operations in reverse: `key[i] = ((t - b) mod 256) ^ a`.

<!-- run: python3 vmsolve.py out/vm1 -->
```text
$ python3 vmsolve.py out/vm1
mosaic-5
```

<!-- expect: python3 vmsolve.py out/vm1 => mosaic-5 -->

And the program says what we said it would: `vm1 mosaic-5` printed `vm: key accepted` above. A reverse engineer's result here is the **table of equations**, which is more useful than the key: it is the program's specification.

**The limit of the decompiler is visible here.** It decompiled the interpreter perfectly, and told us nothing about what the key must be. The program the machine runs is *data*, and no decompiler of machine code reads data as a program. You need a tool that you write for this one machine, and the investigation is a small translation project (as in Chapter 29, where you write what you found as a specification). The independent challenge is the same task on a machine with different opcode numbers and an extra operation.

## 26.9 Where automatic tools stop

| Technique | What the tool shows | What actually works | Cost |
|---|---|---|---|
| stripped, static | 720 anonymous functions; `main` not found | find `main` from `_start`; sign the library with a reference build; read from `main` outwards | minutes |
| packed (UPX) | one stub, no sections, high entropy | `upx -d`; if it refuses, run to a point after the stub and dump memory | minutes |
| anti-debugging | the program changes behavior | breakpoints that make each check pass; or find the checks and patch | minutes to hours (grows with the number of checks) |
| flattening, opaque predicates | a ladder of `if`s on a number | trace the state variable, build the graph, drop the unreached states | an hour per function; scales badly |
| encoded strings | no strings at all | find the decoder, decode the table (or let it run) | minutes |
| runtime code | data where code should be | catch `mmap`/`mprotect` with `PROT_EXEC`; dump the page | minutes |
| bytecode VM | a perfect decompilation of the interpreter | reverse the handlers, write a disassembler for the bytecode | hours; once per VM |

The recurring pattern: *the cheap move is not to read the protected code, but to find the moment it has to reveal itself*: when memory is made executable, when a string is used, when a check returns. The expensive cases are those where the revealing moment is hidden too (a different VM for every program, many layers). **Say in the report what you did not do**: "unpacked in memory; the original's `.text` matches the unpacked file; I did not analyze the packer's stub" is a complete and honest sentence.

A note on **automated decompilation** in general. It assumes the program was produced by a compiler from structured code. Everything in this chapter either breaks that assumption (flattening, VMs, runtime code) or removes the information it needs (names, structure). When the decompiler's output stops making sense, stop reading it and go back to **observation**: a trace, a dump, a table. The decompiler is a tool for a class of programs, not for programs.

## 26.10 Guided exercises

Everything is built by `make` (the strip-and-pack products are in `out/`). Write your finding in a few lines with the command that shows it, then compare with [the solutions](../../exercises/solutions/README.md).

1. **`main` and the comparison.** In `out/keycheck` (stripped, static), find the address of `main`, the string that `argv[1]` is compared with, and say which library function does the comparison (and why it is called through a stub).
2. **A better reference.** Run `sigmatch.py` with `keycheck_sym` itself as the reference instead of `ref_sym`. What percentage is named, and why is it so different?
3. **Is it packed?** `out/keycheck_bent` has had its signatures overwritten. Give four independent observations that it is packed, unpack it **without** `upx`, and find the key.
4. **The stripped guard.** Make `out/antidebug_s` (stripped) print its token **under gdb**. Find the three check functions without symbols.
5. **The state graph.** Collect the transitions of `flat` for inputs of your choice. Which states are reachable, which is not, and what is the loop?
6. **A key for `selfmod`.** Write a program that finds an 8-letter lowercase key that `selfmod` accepts (not `lotus-12`: a different one), and show that the program accepts it. (Hint: 26^8 is too many to try; split the key in two halves.)
7. **A bytecode.** Disassemble the bytecode of `vm1`, write the equation for position 0, and solve all eight positions.

## 26.11 Independent challenge: `vm2`

`out/vm2` is the same interpreter, **stripped**, with a **different numbering** of the opcodes and **one more operation**. It accepts one 8-character key. Find the key by reverse engineering: locate the bytecode and the handler table, work out what each handler does, write the disassembler and the solver, and test your key on the program. Write your **investigation report** with the table *claim, evidence, status* of Chapter 25, and say what you did **not** check. The answer key is `samples/vm.c` plus `answer-key/mkvm.py` (it generates both bytecode headers); read it only after you have an answer.

## 26.12 Documentation exercise

1. In `man 2 ptrace` find what `PTRACE_TRACEME` does, and what happens if the process already has a tracer. Verify by experiment that a **successful** call makes the parent the tracer (`TracerPid` in `/proc/self/status`, `man 5 proc`): write a six-line C program that calls `PTRACE_TRACEME` and then prints that line, and say why `antidebug` calls it **last**.
2. In the UPX documentation (`man upx`, or `upx --help`) find the option that lists a packed file's sizes (`-l`) and the one that tests a packed file (`-t`). Run both on `out/keycheck_upx` and on `out/keycheck_bent`, and say what the difference tells you.
3. In the gdb manual find `catch syscall` and `dump binary memory`, and `commands`. Say which of the three `.gdb` scripts of this chapter uses which.

## 26.13 Summary

- A difficult program is an expensive one, never an unreadable one. Learn the cost of each technique and the cheapest way through.
- Record the hash of every sample, look before you run, run in a box with no network (or a VM with a snapshot), and write what you did *not* do.
- A stripped static program is one function plus a library: find `main` from `_start`, name the library by comparing with a reference build, and read outwards.
- A packer wraps the program; `upx -d` undoes UPX exactly, and when it refuses you let the stub run and dump the memory. The unpacked image is the original.
- Anti-debugging checks are questions the program asks the operating system; you answer them. A check can have side effects on the next check.
- Flattening hides structure in a state variable: the trace is the unflattening. An opaque predicate has a branch no input reaches.
- Code made at run time must ask for executable memory: watch `mprotect` and `mmap`.
- A virtual machine turns the secret part into data: reverse the handlers, then write your own disassembler. The decompiler's perfect output of the interpreter is not progress by itself.

**Carry forward.** Chapter 27 starts the clean-room part of the book: how to turn what you learned about a program into a specification that someone else can implement without ever looking at the program. The vocabulary of this chapter (claims, evidence, status) is the vocabulary of that specification.
