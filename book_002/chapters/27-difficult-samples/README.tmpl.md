# Chapter 27 — Difficult Samples

<!-- diagrams: 7 -->

**Prerequisites:** [Chapter 3](../03-identifying-an-executable/README.md) (identifying a file, entropy, packers), [Chapter 4](../04-reading-disassembly/README.md) and [Chapter 6](../06-working-in-ghidra/README.md) (disassembly and Ghidra), [Chapter 8](../08-static-analysis/README.md) and [Chapter 9](../09-dynamic-analysis-with-gdb/README.md) (static and dynamic analysis, the guard of Chapter 9), [Chapter 13](../13-control-flow-and-program-state/README.md) (control flow, dispatch tables), and from Book 1 [Chapter 22](../../../book_001/chapters/22-debugging/README.md) (debugging). Chapter 26 used the same habit for firmware: say what is confirmed.

**By the end of this chapter you can:**
- Handle an unfamiliar program **safely**: with a record of what it is, without a network, with limits.
- Work with a **stripped, statically linked** program: find `main`, and name the library code with a reference build.
- Recognize a **packed** executable, unpack it with the packer's own tool or, when that refuses, by letting it unpack itself under a debugger.
- Recognize and get past three **anti-debugging** checks, and say what the checks cost you and what they cannot stop.
- Read **flattened** control flow, opaque predicates and encoded strings, and recover the original structure from a trace.
- Find code that is **generated at run time**, and read an interpreter's **bytecode**.
- Say where automated decompilation stops, and what you do then.

The programs of the earlier chapters were built to be read. These are built to be *expensive* to read. That is the honest summary of every technique in this chapter: none of them makes a program unreadable, because a program that runs can always be observed running. They raise the **cost**: more steps, more tools, more patience. The skill is to find the cheapest way through, and to know when a technique is just a tax and when it changes what you can conclude.

All the samples here were **written for this book**: they print text, and the only thing they "protect" is a harmless word. Real samples are harsher, and real *malicious* samples are a different category of risk (§27.1). Everything below is from this machine: `gcc 15.2.0`, UPX, gdb, Ghidra 12.2. What the chapter did not run, it says.

## 27.1 Handling an unfamiliar program

Before any technique, three rules that cost nothing.

1. **Record what you have.** Take the file's hash before you do anything, and write it in your notes. `sha256sum` is enough. Everything else you write ("it packs with UPX", "it needs a key") is a claim about *this* file, and a different file will have a different hash.
2. **Do not run what you do not have to.** Look at it first (`file`, `strings`, entropy: Chapter 3). Most of what you want to know about a program you can read from its bytes.
3. **When you do run it, run it where it cannot hurt you.** A program you did not write can read your files, write them, and talk to the network. On a real unknown sample you use a **virtual machine** with no connection to anything you care about, and you take a **snapshot** before you start so that you can go back. (Appendix A and Chapter 2 describe the lab.) For the samples of this chapter, which are harmless, a lighter precaution is enough, and it is worth learning because it costs nothing:

{{listing: safe-run.sh:1-10}}

`unshare --net` puts the program in a **network namespace** that has only a loopback interface, and that interface is down: the program has no network at all. `--map-root-user` lets an ordinary user do this (on Ubuntu and in WSL it works without `sudo`; if your system forbids user namespaces, the command fails, and you must use a VM). `timeout` and `prlimit` stop a program that loops or eats memory. What a program in this box can do:

{{run: ./safe-run.sh ip -br addr 2>&1 | tail -1}}

{{run: ./safe-run.sh python3 -c "import socket; socket.create_connection(('127.0.0.1', 9), 1)" 2>&1 | tail -1}}

The loopback is down (`lo ... DOWN`) and a connection fails with `Network is unreachable`. It does **not** hide your files, and it does not stop a program that attacks the kernel: that is what the VM is for. A safe-handling plan is a list of what can still go wrong; ours is "files in the current user's reach", which is why the samples of this chapter only print.

```text
   what you have          what you do first             what you run, and where
   +------------+  hash  +-------------------+  only  +--------------------------------+
   | a file     |------->| file, strings,    |------->| VM with no network, snapshot,   |
   | you did    |        | entropy, readelf  |  if    | tracer attached (strace, gdb)   |
   | not write  |        | (never executes)  | needed | notes: hash, versions, commands |
   +------------+        +-------------------+        +--------------------------------+
```

## 27.2 A stripped, statically linked program

Chapter 3 introduced both words. **Stripped**: the symbol table is gone, so no function has a name. **Statically linked**: the C library is part of the file, so the program has not 20 functions but hundreds, and the dynamic symbol table that names its imports is empty (`ltrace` is of no use, Chapter 14). This is how a lot of embedded and "single-file" software is shipped. `keycheck` is ours: a tiny licence check (the source is withheld until §27.3), built with `gcc -O1 -static -s`.

{{run: file out/keycheck | cut -c1-110}}

{{run: ls -l out/keycheck | awk '{print $5, $9}'}}

735,512 bytes for a program with three strings. The strings it prints are there, among thousands of others from the library:

{{run: strings -n 4 out/keycheck | wc -l}}

{{run: strings out/keycheck | grep -n 'ember\|access\|usage'}}

Four of them are ours (`usage:`, `ember-37`, `access granted` and `access denied`) and the rest is noise (some of it, like `September`, is the library's date names). Notice that `ember-37` sits between two of the program's messages: a licence key stored as a plain string, which a program that wanted to protect it would not do. Keep that in mind; we will first find the program the proper way. Ghidra's analysis finds this many functions:

{{run: wc -l < out/keycheck.functions}}

<!-- expect: wc -l < out/keycheck.functions => 720 -->

720 functions (this number belongs to this build and this C library), and **none of them is called `main`**. In fact Ghidra did not find `main` at all, as the next paragraphs show. Which of the 720 is the programmer's? Chapter 4 gave us the method: the C start-up code `_start` calls `__libc_start_main` with the address of `main` in `rdi`. `findmain.py` of Chapter 4 does that for a dynamically linked program, but it does not understand this build's `addr32 call` (the assembler's way of writing a call with a 32-bit address), so here is the manual version, which is two commands:

{{run: ./show.sh start}}

The `mov rdi, 0x4018a5` just before the call is the address of `main`. (Ghidra's analysis does not follow this call because it goes through the library's start-up routine, so it did not make a function there; a helper in this chapter, `gh.sh`, runs a script that creates the function and decompiles it.) The answer key is the unstripped twin built from the same source with the same flags, `keycheck_sym`:

{{run: nm out/keycheck_sym | grep -w main}}

The addresses agree. This is the same device the curl case study used: the stripped and unstripped builds have the same code at the same addresses, so the unstripped one is an **answer key** for the tutorial and you never have one in real work. Run the decompiler on the address:

{{run: ./gh.sh out/keycheck ReDecompileAt 0x4018a5}}

Compare this with Chapter 6's output: it reads fine, with one difference. Every call goes to `FUN_xxxxxxxx`, because there are no names. `FUN_00405080` is called with each message, so it is probably `puts` (or `printf`); `thunk_FUN_004130d0` is called with `argv[1]` and the key, so it compares two strings. These are **guesses from usage**. §27.3 turns them into evidence.

## 27.3 Naming the library

The library code in the file was compiled once, by the library's authors, and is the same in every program that links the same version of the same library. If you have **another** program with symbols that was linked against the same library, you can recognize the library functions by their bytes. This is the principle of IDA's FLIRT signatures and of Ghidra's **Function ID** databases (Chapter 11 discussed the latter), and it is small enough to do by hand. `ref.c` is a different program (it prints, allocates and compares strings), built in the same way with symbols (`ref_sym`):

{{run: nm out/ref_sym | wc -l}}

`sigmatch.py` takes the stripped program, Ghidra's list of its functions, and the reference, and copies the name of every function whose bytes match:

{{listing: sigmatch.py:1-10}}

{{run: python3 sigmatch.py out/keycheck out/keycheck.functions out/ref_sym out/keycheck.names}}

45% of the functions of 24 bytes or more get a name from a different program that shares nothing with `keycheck` but its library. They do not all match, because the bytes of a function contain addresses (rip-relative data references and calls to other functions) that depend on where everything ended up: we mask the call operands, and the data references we leave alone, so functions that touch data usually differ. That is the usual trade-off: signatures are a **partial** answer. Real databases mask more carefully and bring thousands of signatures. Now apply the names to the decompiled `main` (`namefuncs.py` replaces `FUN_...` by the matched names):

{{run: ./gh.sh out/keycheck ReDecompileAt 0x4018a5 | python3 namefuncs.py out/keycheck.names}}

`FUN_00405080` is `_IO_puts`, which is what `puts` is called in this library (the public name is an alias). And the comparison is `strcmp_ifunc`: this is a detail worth stopping at. In a modern C library `strcmp` has several implementations (for different processors), and the program calls it through a small table that is filled at start-up by an **indirect function** (IFUNC): a resolver chooses the implementation. What we matched is the resolver. It is the right function; you only know it by understanding that name. The call goes to a stub at `0x401120`, which jumps through a slot in the **global offset table**, and the relocation table says what fills that slot when the program starts:

{{run: ./show.sh stub}}

{{run: readelf -rW out/keycheck | grep 4130d0}}

`R_X86_64_IRELATIVE` with the value `4130d0` means: "at start-up, call the function at `0x4130d0` and store what it returns in the slot at `0x4b0080`". That function is the resolver `strcmp_ifunc`; the slot then holds the address of the chosen `strcmp`.

The program is then:

{{listing: samples/keycheck.c}}

The answer key agrees with what the decompiler and the names gave: `usage` if there is no argument, `strcmp` of `argv[1]` with `"ember-37"`, then two messages. For the other 99% of the program, the library, you do not need names: **you read from `main` outwards and stop at the library**. A static binary of 720 functions is a program of one function plus a library; the cost is that you must recognize where the one ends.

## 27.4 A packed executable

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

{{run: ls -l out/keycheck out/keycheck_upx | awk '{print $5, $9}'}}

The packed file is 265,500 bytes instead of 735,512. What gives it away? Everything Chapter 3 taught, in one place:

{{run: readelf -SW out/keycheck_upx 2>&1 | head -3}}

{{run: readelf -lW out/keycheck_upx | sed -n 6,12p}}

- **No section headers**, so no `.text` and no names for anything.
- **Two `LOAD` segments only.** The first has `FileSiz 0x001000` and `MemSiz 0x0b7268`: it takes 4 KiB from the file but asks the system for 750 KiB of writable memory. **That is the room the stub unpacks into.**
- An **entry point** (`0x4f72b0`) that is in the *second* segment, near the end of the file, not at the start of the code.
- Entropy near the maximum, and no strings (`strings` finds nothing of ours):

{{run: strings out/keycheck_upx | grep -c 'ember\|access'}}

{{run: python3 ../03-identifying-an-executable/identify.py --entropy out/keycheck_upx}}

For UPX itself there is a direct test. The packer finds its own marker, and it can **undo** its work:

{{run: upx -t out/keycheck_upx}}

{{run: upx -l out/keycheck_upx | tail -2}}

{{run: upx -d -q -o out/keycheck_unpacked out/keycheck_upx >/dev/null 2>&1; cmp out/keycheck_unpacked out/keycheck && echo identical to the file before packing}}

The unpacked file is **byte for byte** the file that was packed. For a packer that does not alter what it packs, unpacking is not an approximation: it restores the original. So with UPX the packed sample costs you one command.

### When the packer's own tool refuses

The people who write harmful programs know `upx -d`, so they destroy the packer's markers. The stub does not need them: it works on the data around them. `bend.py` overwrites the three signatures (`UPX!` and the two section names) of the packed file:

{{run: python3 bend.py out/keycheck_upx out/keycheck_bent}}

{{run: upx -d -q -o out/keycheck_bent_unpacked out/keycheck_bent 2>&1 | tail -3}}

The tool says "not packed by UPX", and the file still runs:

{{run: ./safe-run.sh out/keycheck_bent ember-37 | tail -1}}

Now the only way left is **to let it unpack itself and look at memory**. The stub does its work before the original program does anything visible, so the plan is: stop the program *after* the stub and *before* the original finishes, and read the memory. The first system call that the **original** program makes (the `write` of its first line) is such a place. `unpack.gdb`:

{{listing: unpack.gdb:1-12}}

{{run: gdb -q -batch -x unpack.gdb --args out/keycheck_bent ember-37 2>&1 | grep -c 'call to syscall write'}}

The script wrote two files: the memory of the original's code and of its read-only data, at the addresses where the original program has them (they are `LOAD` segments of the unpacked program: `0x401000` to `0x486000` for the code, `0x486000` to `0x4b0000` for the strings). Does the dump contain the original? Check it against the file we packed:

{{run: python3 compare_dump.py}}

Every byte of the original `.text` and `.rodata` is in the dump. **An unpacked program in memory is the original**, whatever the packer did to the file. And the strings are there to find:

{{run: strings -n 8 out/dump_rodata.bin | grep 'ember\|access granted\|usage'}}

The dump is a raw file with no headers: you load it into Ghidra as in Chapter 26, with the processor `x86:LE:64:default` and the base address of the segment (here `0x401000`). To get a **runnable, complete** file back (imports, the right headers) is what **dump and rebuild** tools do for Windows executables (the Windows chapters of this book); on Linux, for static programs, the memory image is usually all you want.

What a different packer would change, honestly: this stub does only decompression. A packer that *encrypts* with a key computed at run time, or that unpacks in several layers, or that unpacks only a function at a time and re-packs it, makes the "stop at the first `write`" trick insufficient; you look instead for the moments when memory becomes executable (`mprotect`, `mmap` with `PROT_EXEC`: §27.7 does exactly this).

## 27.5 Anti-debugging

A program can ask whether it is being watched, and change what it does. We saw one such check in Chapter 9 (`ptrace(PTRACE_TRACEME)` fails if you are already traced). `antidebug` has three, all small. The program (the answer key; its source stays withheld in the exercises of the stripped version):

{{listing: samples/antidebug.c:1-41}}

Run it three ways:

{{run: ./out/antidebug}}

{{run: strace -f -o /dev/null ./out/antidebug}}

{{run: gdb -q -batch -ex 'set debuginfod enabled off' -ex run ./out/antidebug 2>&1 | grep watched}}

The digits are the three checks (`traceme`, `tracerpid`, `parent`): under both `strace` and `gdb` all three fire. There was a mistake in an earlier draft of this sample worth recording, because it is the kind of thing that happens to protection authors too: it ran the `PTRACE_TRACEME` check first. A *successful* `PTRACE_TRACEME` makes the parent process the tracer of the child, so the second check (`TracerPid` in `/proc/self/status`) then said "watched" in **every** run, including the normal one. The order in `main` is the fix, and the explanation is the sentence to remember: a check that has a side effect can contaminate the next check.

| Check | What it asks | Why a debugger fails it | The counter |
|---|---|---|---|
| `ptrace(PTRACE_TRACEME)` | may I be traced? | a process has one tracer: yours | make the call return 0; or start the program as the tracer of a child (`gdb` attach after the call) |
| `TracerPid` in `/proc/self/status` | does anybody trace me? | the kernel says: your debugger | make the function return 0; or hide `/proc` from the program |
| the parent's name in `/proc/PPID/comm` | who started me? | the parent is `gdb` | start it by another path (`gdb` attaching to a running process, or through a launcher with another name) |

You do not have to **understand** every check to get past them; you have to put the function in a debugger, and make it say "nobody". `bypass.gdb` puts a breakpoint at each check, with `commands` that make the function return 0 at once:

{{listing: bypass.gdb:1-25}}

{{run: gdb -q -batch -x bypass.gdb --args out/antidebug 2>&1 | grep 'clean\|watched'}}

With debug information (here, symbols), `return 0` is enough; without it, gdb asks for an explicit cast (`return (int)0`): a small thing that stops people at midnight. **If the program is stripped**, you find the three functions yourself: they are the three calls in `main`, in order, and `main` is found as in §27.2. The stripped twin `antidebug_s` has the same code at the same addresses (Exercise 4).

What these checks do and do not do. They cost you minutes, not hours, and a **real** protection piles up many more: timing (`rdtsc` before and after a block; a debugger's single-stepping makes it slow), a **self-check** that computes a checksum of its own code to detect software breakpoints (the `int3` byte), threads that watch each other, exceptions delivered on purpose to see whether the debugger swallows them. This chapter built three of the simplest; it did not build the rest. What none of them can stop: **the program is still a sequence of instructions that the machine executes**, so if you control the machine (an emulator, a hypervisor, a kernel module) you control what it asks. That path is costly and outside what this book covers.

## 27.6 Obfuscation: flattening, opaque predicates, hidden strings

Obfuscation changes *how a program is written*, not what it does. Two programs have the same behavior, and one is meant to be hard to read. `plain.c` is the readable one: it scores a string (3 points for a digit, 1 for a letter, stop at anything else, at most 100). `flat.c` is the same function after two transformations that tools do automatically, done here by hand so that you can see them. First, the plain version:

{{listing: samples/plain.c:1-22}}

And the two behave identically: the four inputs below give the same scores in both.

{{run: for t in abc 12ab "ab cd" x1y2; do echo "$t: $(./out/plain "$t") / $(./out/flat "$t")"; done}}

### What Ghidra shows

The flattened version (`flat`, `-O0`; the source is withheld until we have looked at its behavior). The first lines of Ghidra's decompilation of `score`:

{{run: ../../tools/ghidra.sh out/flat decompile score | sed -n 3,28p}}

You see no loop over a string and no digits or letters tests in order: you see a variable (`local_c`) compared with numbers, and **assigned** a new number in each branch. This is **control-flow flattening**: the function's blocks (the real loop, the tests) have been put in one big `switch` inside one infinite loop, and the variable says which block runs next. The original structure (loops, ifs) is in the **values** that are assigned, not in the shape of the code. It defeats the decompiler's job, which is to recover structure from shape.

### What a debugger shows: the state graph

The structure is recoverable from a *run*. The state variable is a local of `score` (at `[rbp-4]`, the 4-byte value that is compared with 9, 8, 7... in the disassembly), and we watch every change of it. `states.gdb`:

{{listing: states.gdb:1-20}}

{{run: ./statesrun.sh a1 ""}}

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

{{run: python3 flatgraph.py}}

The flat program has a pleasant property for the analyst: **the trace is the unflattening**. The cost is that a trace shows only the paths the inputs took, so you choose inputs to cover the code (here, a letter, a digit, a cap, a stop) and you say, in your report, that state 9 was **not reached by any of the inputs tried**: a claim of absence from tests is weaker than a proof, and the proof here is the arithmetic of the opaque predicate.

### Strings that are not there

`flat.c` also hides its text. The messages `usage:` and `score %d` are not in the file:

<!-- expect: strings out/flat | grep -c 'usage:' => 0 -->

`strings` finds no `usage:` (it does find the *name* `usage_enc`, because this build keeps its symbols; the stripped build `flat_s` does not have even that). They are stored as byte arrays, each byte XORed with a **rolling key**, and decoded at run time by a small function (`unmask`). You can find the decoder, and the key, in its disassembly. The two lines that matter:

{{run: objdump -d -M intel --no-show-raw-insn out/flat --disassemble=unmask | grep -E '0x37|0x11|xor' | expand}}

The key starts at `0x37`, each byte is XORed with it (`xor al, [rbp-5]`), and the key grows by `0x11` (`add [rbp-5], 0x11`) after every byte. With that, the table decodes; `decode_strings.py` reads it from the binary (the table is the symbol `usage_enc`; in a stripped file you find it from the decoder's arguments) and prints the text:

{{run: python3 decode_strings.py out/flat}}

This is a typical hidden-strings scheme: not strong (the key is in the program, as it has to be), but enough to defeat `strings` and a first look. **The way through is always the decoder**: find the function that is called before every use of a message, read what it does, and decode the table yourself, or let the program decode it in a debugger (break after `unmask`, `x/s` the buffer).

The answer key, `flat.c`, is in the repository (it is the file the checker reads). One caution about *reading this chapter's result at other optimization levels*: `flat` is built with `-O0` on purpose. An optimizing compiler removes some of this by itself (it can prove the dead branch dead, and shorten the state transitions), so obfuscation tools work on the compiler's intermediate form and at the machine level, not on source like this. We did not measure this here.

## 27.7 Code that does not exist until it runs

`selfmod` stores a function as **data**. The function that checks the key is not in the file as code at all: it is a 20-byte array, masked with a single byte, decoded at run time into a new page of memory, made executable, and called through a pointer. A debugger knows nothing about it before it runs, and Ghidra cannot disassemble data that looks like data. First what is visible: the file and Ghidra's decompilation of `main`:

{{run: ./out/selfmod nothing; strings out/selfmod | grep selfmod}}

{{run: ../../tools/ghidra.sh out/selfmod decompile main | sed -n 3,30p}}

Read it: `mmap` a page (flags 3 = read and write, never execute); a loop `page[i] = blob[i] ^ 0x5c` (decode); `mprotect(page, 4096, 5)`, where 5 is `PROT_READ | PROT_EXEC` (now it can run, and cannot be written); then the page is **called** through a pointer. The comparison value and the length are in the program, and the **hash function** is in the page. Two ways in.

**Statically**, decode the array yourself. The array is the program's `blob` (a data symbol in this build, an address you find from the loop in a stripped one) and the key is `0x5c`:

{{run: python3 decode_blob.py out/selfmod}}

**Dynamically**, let the program decode itself and catch the moment it becomes executable, with `page.gdb`:

{{listing: page.gdb:1-12}}

{{run: gdb -q -batch -x page.gdb --args out/selfmod lotus-12 2>&1 | grep 'mprotect:'}}

{{run: objdump -D -b binary -m i386:x86-64 -M intel out/page.bin | tail -n +8 | expand}}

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

## 27.8 A virtual machine: when the program is data

The strongest of the simple techniques is to stop having machine code for the secret part at all: write it as a program for a tiny **virtual machine** (a bytecode interpreter), and ship the interpreter. The machine code in the file is the *interpreter*, the same for every protected program; the *protected* logic is a table of bytes. The decompiler shows you an interpreter. Run it on `vm1`, which accepts an 8-character key:

{{run: ./out/vm1 mosaic-5; ./out/vm1 mosaic-6; ./out/vm1 short}}

The interpreter's main loop, in Ghidra (`vm1` has symbols, so we can follow the names; the stripped `vm2` of the challenge is the same program without them):

{{run: ../../tools/ghidra.sh out/vm1 decompile main | sed -n 3,40p}}

Read the loop. A `vm_t` structure has a pointer to the code, a program counter, a stack. `main` loops: fetch the byte at `code[pc]`, increment `pc`, and call the handler that the table `handlers` holds for that byte, passing it a pointer to the machine: an **indirect call through a table of function pointers**, the dispatch that Chapter 13 introduced. Each handler is a small function. The way to read the program is the way to read any interpreter:

1. **Find the table of handlers**, and the bytecode. `vmtools.py find` reads them from the `lea` instructions before the indirect call, which works on a stripped file:

{{run: python3 vmtools.py find out/vm1}}

{{run: python3 vmtools.py table out/vm1}}

2. **Work out what each handler does**, from its code. The first argument, `rdi`, is a pointer to the machine. Three handlers (a typical one, the one that can fail, and the shortest):

{{run: ./vmhandlers.sh}}

Read `op_xori`. `[rdi]` is a pointer, which the code uses as `[rcx+rdx]` to read a byte: the **bytecode**; `[rdi+8]` is the **program counter** (`lea eax,[rdx+1]` and a store back: it moves on by one after the operand is read); `[rdi+0xc]` is a **stack depth** (`sub eax,1`: the top of the stack is at depth minus one), and the stack itself is the array at `[rdi+0x18+4*i]`. The handler XORs the top of the stack with the operand byte. `op_eq` pops the top, compares it with the operand, and if they differ writes 1 to `[rdi+0x10]`: a **fail flag**. `op_end` writes 1 to `[rdi+0x14]`: a **done flag**, the one the main loop tests. The two others read the same way: `op_addi` adds the operand (an `add dl, ...`, modulo 256, because it works on a byte) and `op_loadin` pushes a byte of the string at `[rdi+0x38]`, the key. Ghidra, which does not know this structure, shows the same facts as `param_1[1]` and `(long)param_1 + 0xc`; **defining the structure** as in Chapter 12 makes it say `vm->pc`. Opcode numbers are the position in the table: `loadin` = 0, `xori` = 1, `addi` = 2, `eq` = 3, `end` = 4.

3. **Write a disassembler** for the bytecode. It is five lines once you know the table (`vmtools.py dis BINARY MAP`):

{{run: python3 vmtools.py dis out/vm1 0=loadin,1=xori,2=addi,3=eq,4=end | head -12}}

Every group of four instructions is the same shape: `loadin i; xori a; addi b; eq t`: the program checks that `((key[i] ^ a) + b) mod 256 == t` for each of 8 positions. There are no loops and no tests between characters: it is a list of **eight independent equations**, and each has one unknown. Solve each by undoing the operations in reverse: `key[i] = ((t - b) mod 256) ^ a`.

{{run: python3 vmsolve.py out/vm1}}

<!-- expect: python3 vmsolve.py out/vm1 => mosaic-5 -->

And the program says what we said it would: `vm1 mosaic-5` printed `vm: key accepted` above. A reverse engineer's result here is the **table of equations**, which is more useful than the key: it is the program's specification.

**The limit of the decompiler is visible here.** It decompiled the interpreter perfectly, and told us nothing about what the key must be. The program the machine runs is *data*, and no decompiler of machine code reads data as a program. You need a tool that you write for this one machine, and the investigation is a small translation project (as in Chapter 30, where you write what you found as a specification). The independent challenge is the same task on a machine with different opcode numbers and an extra operation.

## 27.9 Where automatic tools stop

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

## 27.10 Guided exercises

Everything is built by `make` (the strip-and-pack products are in `out/`). Write your finding in a few lines with the command that shows it, then compare with [the solutions](../../exercises/solutions/README.md).

1. **`main` and the comparison.** In `out/keycheck` (stripped, static), find the address of `main`, the string that `argv[1]` is compared with, and say which library function does the comparison (and why it is called through a stub).
2. **A better reference.** Run `sigmatch.py` with `keycheck_sym` itself as the reference instead of `ref_sym`. What percentage is named, and why is it so different?
3. **Is it packed?** `out/keycheck_bent` has had its signatures overwritten. Give four independent observations that it is packed, unpack it **without** `upx`, and find the key.
4. **The stripped guard.** Make `out/antidebug_s` (stripped) print its token **under gdb**. Find the three check functions without symbols.
5. **The state graph.** Collect the transitions of `flat` for inputs of your choice. Which states are reachable, which is not, and what is the loop?
6. **A key for `selfmod`.** Write a program that finds an 8-letter lowercase key that `selfmod` accepts (not `lotus-12`: a different one), and show that the program accepts it. (Hint: 26^8 is too many to try; split the key in two halves.)
7. **A bytecode.** Disassemble the bytecode of `vm1`, write the equation for position 0, and solve all eight positions.

## 27.11 Independent challenge: `vm2`

`out/vm2` is the same interpreter, **stripped**, with a **different numbering** of the opcodes and **one more operation**. It accepts one 8-character key. Find the key by reverse engineering: locate the bytecode and the handler table, work out what each handler does, write the disassembler and the solver, and test your key on the program. Write your **investigation report** with the table *claim, evidence, status* of Chapter 26, and say what you did **not** check. The answer key is `samples/vm.c` plus `answer-key/mkvm.py` (it generates both bytecode headers); read it only after you have an answer.

## 27.12 Documentation exercise

1. In `man 2 ptrace` find what `PTRACE_TRACEME` does, and what happens if the process already has a tracer. Verify by experiment that a **successful** call makes the parent the tracer (`TracerPid` in `/proc/self/status`, `man 5 proc`): write a six-line C program that calls `PTRACE_TRACEME` and then prints that line, and say why `antidebug` calls it **last**.
2. In the UPX documentation (`man upx`, or `upx --help`) find the option that lists a packed file's sizes (`-l`) and the one that tests a packed file (`-t`). Run both on `out/keycheck_upx` and on `out/keycheck_bent`, and say what the difference tells you.
3. In the gdb manual find `catch syscall` and `dump binary memory`, and `commands`. Say which of the three `.gdb` scripts of this chapter uses which.

## 27.13 Summary

- A difficult program is an expensive one, never an unreadable one. Learn the cost of each technique and the cheapest way through.
- Record the hash of every sample, look before you run, run in a box with no network (or a VM with a snapshot), and write what you did *not* do.
- A stripped static program is one function plus a library: find `main` from `_start`, name the library by comparing with a reference build, and read outwards.
- A packer wraps the program; `upx -d` undoes UPX exactly, and when it refuses you let the stub run and dump the memory. The unpacked image is the original.
- Anti-debugging checks are questions the program asks the operating system; you answer them. A check can have side effects on the next check.
- Flattening hides structure in a state variable: the trace is the unflattening. An opaque predicate has a branch no input reaches.
- Code made at run time must ask for executable memory: watch `mprotect` and `mmap`.
- A virtual machine turns the secret part into data: reverse the handlers, then write your own disassembler. The decompiler's perfect output of the interpreter is not progress by itself.

**Carry forward.** Chapter 28 starts the clean-room part of the book: how to turn what you learned about a program into a specification that someone else can implement without ever looking at the program. The vocabulary of this chapter (claims, evidence, status) is the vocabulary of that specification.
