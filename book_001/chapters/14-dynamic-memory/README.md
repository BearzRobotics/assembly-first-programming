# Chapter 14 — Dynamic Memory

**Prerequisites:** Chapters 7 (arrays), 9 (the stack and functions), 12 (records), and 13 (counting cost).

**By the end of this chapter you can:**
- Say where a program's memory comes from, and compare the **static**, **stack**, and **heap** lifetimes.
- Request memory from the kernel with the `mmap` and `brk` system calls, and handle the failure case.
- Read and use a small **allocator** (`mem_alloc`, `mem_free`, `mem_resize`), and state its **contract**.
- Explain **ownership**, and recognize the classic memory bugs: leak, use after free, double free, and the stale pointer.
- Grow an array safely, and explain why **doubling** beats growing by one.
- Move the OSE party onto the heap, so it can grow when you add a character.

## 14.1 When you do not know how much you need

Every array so far had a size fixed by the source file: `.skip 32` for a name, `.long` × 6 for scores, four records for the party. That is fine until the program has to deal with something whose size is not known when you write it: how many characters will the user add? How long is the file?

Data can live in three places, and they differ in **lifetime**: how long the memory stays valid.

| Place | Created by | Lives until | Size known when | Example in this book |
|---|---|---|---|---|
| **Static** (`.data`, `.bss`) | the assembler | the program ends | you assemble | `hero`, the menu text, `choice` |
| **Stack** | `sub rsp, N` / `push` | the function returns | you write the function | the 48-byte line buffer in `ask_number` |
| **Heap** | a request to the system at run time | **you** give it back | the program runs | the subject of this chapter |

The stack is automatic: when a function returns, its locals are gone, and a pointer to them is dead (Chapter 9). Static memory never goes away, but it never grows. The **heap** is the memory a program asks for while it runs, in whatever size it needs, and keeps for as long as it needs. The price is that *you* decide when it ends. Forget, and the program wastes memory; decide too early, and the program uses memory that is no longer yours.

## 14.2 Where memory comes from

A program does not own memory; the kernel lends it. Each process has its own **address space**, a range of addresses the CPU can use, divided into **pages** of 4096 bytes (`getconf PAGESIZE` prints it). Only pages the kernel has **mapped** can be used; touching an unmapped address is a **segmentation fault**, the crash you have seen. The debugger can show the map. In LLDB, `memory region ADDRESS` describes the mapping that contains one address (here the program's code, and the stack). In GDB, `info proc mappings` lists them all, as below:

```console
(lldb) memory region 0x401000
[0x0000000000401000-0x0000000000402000) r-x .../after_free PT_LOAD[1]
(lldb) memory region $rsp
[0x00007ffffffdd000-0x00007ffffffff000) rw- [stack]

(gdb) info proc mappings
          Start Addr           End Addr       Size     Offset  Perms  objfile
            0x400000           0x401000     0x1000        0x0  r--p   .../after_free
            0x401000           0x402000     0x1000     0x1000  r-xp   .../after_free
            0x402000           0x403000     0x1000     0x2000  rw-p   .../after_free
      0x7ffff7ff6000     0x7ffff7ff7000     0x1000        0x0  rw-p
      ...
      0x7ffffffdd000     0x7ffffffff000    0x22000        0x0  rw-p   [stack]
```

(From a shell, `cat /proc/PID/maps` shows the same list for any running process.) The first three lines are the executable: its headers (read-only), its code (`r-xp`, executable, not writable), and its data (`rw-p`). The last line is the stack. The line in between, one page of `rw-p` with no name, is memory the program *asked for*. (This output is from the `after_free` program of Section 14.5. Debuggers switch off address randomization, so your addresses outside the debugger differ from run to run.)

Linux gives a program two ways to ask. (Appendix D §D.2 lists the numbers and arguments.)

### `brk`: move the end of the data area

The older way. The **program break** is the end of the process's data area. `brk(address)` asks the kernel to move it; everything between the old and new break becomes usable. [`brk_demo.asm`](brk_demo.asm) does that:

<!-- run: ./brk_demo -->
```console
$ ./brk_demo
the break moved up by 8192 bytes
wrote 42 at the first and last new byte; read back 42 and 42
after giving it back, the break is the original again: yes
asking for an absurd amount: the kernel keeps the old break (request refused): yes
```

`brk(0)` is a way to ask where the break is, because 0 is never a valid new break and the kernel answers with the current one. One detail about the raw system call is easy to get wrong, because the C library's `brk` behaves differently:

> "…the actual Linux system call returns the new program break on success. On failure, the system call returns the current break."
> — `man 2 brk`, *C library/kernel differences*

So to see whether the request worked, **compare** the answer with what you asked for (the demo does). A single moving boundary is simple, but it can only grow and shrink at the end: you cannot return a block from the middle.

### `mmap`: map a fresh block of pages

The newer and more flexible way: ask for any number of pages, anywhere, and return them independently.

```gas
    xor   edi, edi        # addr  = 0: let the kernel choose where
    mov   rsi, 8192       # length in bytes
    mov   edx, 3          # prot  = PROT_READ | PROT_WRITE
    mov   r10d, 0x22      # flags = MAP_PRIVATE | MAP_ANONYMOUS
    mov   r8, -1          # fd    = -1: not backed by a file
    xor   r9d, r9d        # offset = 0
    mov   eax, 9          # mmap
    syscall               # rax = the address of the new block, or -errno
```

(The fourth argument goes in `r10`, not `rcx`, because `syscall` itself overwrites `rcx`; Appendix D §D.1.) `munmap(address, length)`, system call 11, gives the block back. Two facts from the manual page matter for what follows:

- A `MAP_ANONYMOUS` mapping is "not backed by any file; its contents are initialized to zero." Fresh memory is **zeroed**, so a new block never contains another program's old data.
- Errors come back as `-errno` in `rax`. Since a valid address is never in the top 4095 values of the address space, "`rax` is above `-4096` as an unsigned number" means *error*. The check is `cmp rax, -4095` and `ja`.

> **Cheat sheet.** Appendix D §D.2 (system-call numbers and arguments), §D.3 (constants), §D.4 (errors).

> **Look it up.** [`mmap(2)`](https://man7.org/linux/man-pages/man2/mmap.2.html), [`munmap(2)`](https://man7.org/linux/man-pages/man2/munmap.2.html), and [`brk(2)`](https://man7.org/linux/man-pages/man2/brk.2.html) (or `man 2 mmap` on your machine). Appendix D §D.2 has the numbers; §D.3 has the constants.

## 14.3 An allocator

Asking the kernel for a page for every 52-byte record would be absurd, so programs use an **allocator**: a layer that obtains memory in bulk and hands it out in the sizes the program asks for. Its interface is nearly the same in every language: `allocate(size)`, `free(block)`, and often `resize(block, new size)`.

Writing a *good* allocator is a large subject. I wrote a *small, honest* one, in [`lib/heap_functions.inc`](../../projects/ose-character-manager/lib/heap_functions.inc), whose design fits in one paragraph: **every block is its own `mmap`**, with a 16-byte header in front that remembers the mapping's length. Here is the core of it:

<!-- listing: ../../projects/ose-character-manager/lib/heap_functions.inc:26-49 -->
```gas
# mem_alloc(rdi = size in bytes) -> rax = pointer to `size` zeroed bytes, or 0 if out of memory
mem_alloc:
    mov   rax, 1 << 46              # refuse absurd sizes now, so the arithmetic below cannot overflow
    cmp   rdi, rax
    ja    .Lmem_alloc_fail
    lea   rsi, [rdi + 16 + 4095]    # header + request, rounded UP to a whole number of pages
    and   rsi, -4096
    push  rsi                       # the syscall does not change rsi, but keep it explicit
    xor   edi, edi                  # addr = 0: let the kernel choose
    mov   edx, 3                    # prot = PROT_READ | PROT_WRITE
    mov   r10d, 0x22                # flags = MAP_PRIVATE | MAP_ANONYMOUS
    mov   r8, -1                    # fd = -1 (no file)
    xor   r9d, r9d                  # offset = 0
    mov   eax, 9                    # mmap
    syscall
    pop   rsi
    cmp   rax, -4095
    ja    .Lmem_alloc_fail          # -4095 .. -1 as unsigned: an error
    mov   [rax], rsi                # header: the length of the mapping
    add   rax, 16
    ret
.Lmem_alloc_fail:
    xor   eax, eax
    ret
```

```text
   [ header: 8 bytes length | 8 bytes unused ][ your bytes ........................... ]
   ^ mapping start (page aligned)             ^ the pointer returned to the caller (mapping + 16)
```

`mem_free(p)` subtracts 16 to find the header, reads the length, and calls `munmap`. `mem_resize(p, n)` allocates a block of the new size, copies the old contents, frees the old block, and returns the new one. `mem_usable(p)` says how many bytes the block really holds (the system hands out whole pages, so a request for 100 bytes gives 4080 usable ones).

This allocator is **correct and slow**: every call is a system call, and every block costs at least a page. A production allocator such as the C library's `malloc` obtains big regions from the kernel and carves small blocks out of them without a system call; it uses `brk` for the main heap and `mmap` for big blocks ("for allocations greater than or equal to [128 KiB, by default] … the memory-allocation functions employ `mmap(2)` instead of increasing the program break", [`mallopt(3)`](https://man7.org/linux/man-pages/man3/mallopt.3.html)). Section 14.12 compares it with the real ones. I chose the simple design because you can read every line, and it makes the bugs of Section 14.5 *crash* instead of hiding.

### The contract

An allocator is a promise between its code and its callers. Writing it down is what makes the bugs findable:

1. **`mem_alloc` returns a pointer, or 0.** Zero means no memory. Every call site must check. (This is the `NULL` of C.) A program that does not check will one day write to address 0 and die.
2. The block is **zeroed**, **16-byte aligned**, and at least as big as requested.
3. The caller **owns** the block from the return of `mem_alloc` until it passes the block to `mem_free` (or to `mem_resize`, which takes ownership of the old one and gives back a new one).
4. Free **once**. Never touch the block **after** it is freed.
5. `mem_resize` **may move** the block. After a successful call, the old address is dead, and so is every other copy of it. On failure it returns 0 and the old block is **untouched and still yours**.
6. `mem_free(0)` does nothing.

**Ownership** is the idea to carry to every language: at any moment, exactly one piece of code is responsible for freeing each block. When you write `rdi = pointer` in a function's comment, also write whether the function *borrows* the block (uses it and gives it back untouched, like `show_sheet`) or *takes ownership* of it (`mem_free`). In C the convention lives in comments and discipline; in Rust the compiler enforces it (Section 14.12).

### Testing an allocator

[`heap_test.asm`](heap_test.asm) checks the contract, one line per promise:

<!-- run: ./heap_test -->
```console
$ make && ./heap_test
ok    a new block is all zeros
ok    the pointer is 16-byte aligned
ok    usable size is at least what was asked
ok    a block can be written and read back
ok    growing keeps the old contents
ok    growing gives zeros after the old contents
ok    shrinking keeps the bytes that fit
ok    after a failed resize the old block is intact
ok    resize of 0 (no old block) works like alloc
ok    freeing 0 is allowed
ok    an absurd size fails with 0, not a crash
ok    10000 allocate/free pairs work (no leak of address space)
```

A test that cannot fail proves nothing, so I broke the allocator on purpose: I replaced the `rep movsb` that copies the old contents with a `nop`, and three of these tests failed. I also removed the page rounding (`and rsi, -4096`), and all twelve still passed. That was informative: the kernel rounds `mmap`'s length up to whole pages itself ("length need not be" a multiple of the page size, `mmap(2)`, on `munmap`), so the rounding in my code is for clarity, not correctness. (A test suite tells you what it checks, and what it does not.)

## 14.4 Growing storage

The most common use of dynamic memory is an array that grows as items are added. The recipe is **allocate, copy, free**: when the array is full, `mem_resize` to a bigger block (which copies), then continue with the new address. The design question is *how much bigger*.

[`growth.asm`](growth.asm) pushes the numbers 1 to N into a growing array and checks the sum at the end. It is one source file built two ways: grow by **one** element when full, or **double** the capacity:

<!-- run: ./growth_by_one && ./growth_doubling -->
```console
$ make && ./growth_by_one && ./growth_doubling
grow by one: pushed 1000 numbers; capacity 1000; storage was resized 1000 times; sum 500500 (correct)
doubling:    pushed 1000 numbers; capacity 1024; storage was resized 11 times; sum 500500 (correct)
```

Same result, 1000 resizes against 11. Every resize here is two system calls and a copy. `strace` (Chapter 2; Appendix E §E.6) counts them with `-c`:

```console
$ strace -c -e trace=mmap,munmap ./growth_by_one 2>&1 >/dev/null | tail -4
 53.24    0.044904          44      1000           munmap
 46.76    0.039433          39      1000           mmap
------ ----------- ----------- --------- --------- ----------------
100.00    0.084337          42      2000           total
$ strace -c -e trace=mmap,munmap ./growth_doubling 2>&1 >/dev/null | tail -4
  0.00    0.000000           0        11           mmap
  0.00    0.000000           0        11           munmap
------ ----------- ----------- --------- --------- ----------------
100.00    0.000000           0        22           total
```

(The time columns come from `strace` itself slowing the program down. Use its *counts*.) Does it matter? Rebuild with 20,000 numbers (`make N=20000`) and time them:

| 20,000 numbers | resizes | elapsed time on my machine |
|---|---:|---:|
| grow by one | 20,000 | 0.6 to 0.8 seconds |
| doubling | 16 | under 0.01 seconds |

(Your times will differ; the *ratio* is the point.) This is Chapter 13's lesson again. Growing by one copies the whole array every time, so adding *n* items costs about *n*²/2 element copies, **O(n²)**. Doubling copies 1 + 2 + 4 + … + *n*/2 ≈ *n* elements in total, so the cost per item stays **constant** on average; we say appending is **amortized O(1)**. A few appends are expensive (the ones that resize), but they are rare enough to even out. The price is up to half the array unused. Standard libraries use this trick or a close relative (Section 14.12).

*Pointers into a growing array do not survive.* The resize frees the old block, so any address you saved before is now garbage. That is the stale pointer of Section 14.5, and it is why the OSE milestone below always re-reads the current address.

## 14.5 What goes wrong

Memory bugs are the best-known source of crashes and security holes in languages that leave memory to you. They have names:

| Bug | What happened | What this allocator does |
|---|---|---|
| **Leak** | the block was never freed | nothing visible; address space is wasted until the program ends |
| **Use after free** | the block was read or written after `mem_free` | crash (segmentation fault) |
| **Double free** | the same block was freed twice | crash |
| **Stale pointer** | an address kept across a `mem_resize` that moved the block | crash |
| **Missing check** | `mem_alloc` returned 0 and nobody tested it | crash writing to address 0 |
| **Overflow** | writing past the end of a block | silent, **unless** the write leaves the page |

**Use after free.** [`after_free.asm`](after_free.asm) allocates, writes 42, reads it back, frees, and reads once more:

<!-- expect: ./after_free 2>&1 => allocated; writing 42 into it -->
<!-- expect: ./after_free 2>&1 => reading it back: 42 -->
<!-- expect: ./after_free 2>&1 => freed the block -->
<!-- expect: ./after_free 2>&1 => reading it again after the free... -->
```console
$ ./after_free
allocated; writing 42 into it
reading it back: 42
freed the block
reading it again after the free...
Segmentation fault
```

In the debugger (`after_free.asm` has two labels for this: `block_in_use`, just before the `free`, and `block_freed`, the faulting load; use `breakpoint set -n block_in_use -K false` and the same for `block_freed` in LLDB, `break block_in_use` in GDB; the `-K false` stops LLDB from skipping ahead, as in Appendix E §E.2), the page that held the block is mapped at the first stop and **gone** at the second:

```console
(lldb) p/x $rbx
(unsigned long) 0x00007ffff7ff6010
(lldb) memory region $rbx
[0x00007ffff7ff6000-0x00007ffff7ff7000) rw-
(lldb) c
(lldb) memory region $rbx
[0x00007ffff7ff6010-0x00007ffff7ff7000) ---
(lldb) c
* thread #1, name = 'after_free', stop reason = signal SIGSEGV: address not mapped to object (fault address=0x7ffff7ff6010)
```

`rw-` means readable and writable; `---` means no access at all: not mapped. (`rbx = 0x7ffff7ff6010` is the mapping plus the 16-byte header.) GDB's `info proc mappings` shows the same page in the list at the first stop and absent at the second, then `Program received signal SIGSEGV`. The crash is *exact*: it happens on the first bad access. That is a gift. A conventional allocator keeps freed memory mapped for reuse, so the same bug **seems to work** and corrupts something else later. In C, this program prints a garbage number (Section 14.12 shows it).

**Double free.** [`exercises/solutions/ch14/ex3-double-free.asm`](../../exercises/solutions/ch14/ex3-double-free.asm) tries two variants (that is Exercise 3). Freeing a block twice in a row crashes at once, because `mem_free` reads the header from memory that is already unmapped. The nastier variant: free A, allocate B (the kernel hands back the **same address**), then free A again. Now the stale pointer names a perfectly valid block, B's, and the second free unmaps it. B's owner has done nothing wrong and crashes anyway. Two owners for one block is the root of the problem.

**Leaks** are the quiet bug. A program that allocates in a loop and never frees keeps asking for more until the system says no, which for a game or a server could take days. The remedy is the ownership habit above, plus tools: `strace` shows each `mmap` without a matching `munmap`, and for C there is the AddressSanitizer (Section 14.12).

## 14.6 OSE milestone: the party on the heap

File: [`projects/ose-character-manager/ch14-heap/character.asm`](../../projects/ose-character-manager/ch14-heap/character.asm)

Until now the party was a table of four records in `.data`. It now lives in memory from `mem_alloc`, three variables (`party_ptr`, `party_count`, `party_cap`) describe it, and two options are new:

- **7) Add a character** asks for a name and appends a new character with default scores. When the storage is full, it **doubles** (4 → 8 → 16 characters) and says so.
- **8) List the party** prints one line per character.

<!-- expect: printf '7\nRowan Gale\n8\nq\n' | ../../projects/ose-character-manager/ch14-heap/character => (party storage grown to room for 8 characters) -->
```console
$ printf '7\nRowan Gale\n8\nq\n' | ./character
...
New name (1-32 characters): Updated.
(party storage grown to room for 8 characters)
Added. The party now has 5 characters.
...
1. Brannoc Thistledown (level 1)
2. Isolde Verrane (level 2)
3. Pip Underbough (level 1)
4. Zenobar the Grey (level 3)
5. Rowan Gale (level 1)
```

Notice three decisions, each a lesson of this chapter:

1. **Validate, then commit** (Chapter 10) once more: the new character is built in a **temporary record on the stack**. The name is requested into it, and only when the name is accepted does the program grow the party and copy the record in. A cancelled name changes nothing. (`edit_name` now returns 1 or 0 to say which happened.)
2. **No code keeps a character's address across an add.** Options 1 to 5 and the search read `[party_ptr]` fresh every time they run, because adding a character may move the storage. The test `edit-after-grow` adds five characters (growing twice), then edits the *first* character through the menu: it works because nothing holds the old address.
3. **The storage is freed at quit**, with `mem_free`. The program would end anyway and the kernel would reclaim everything, but the habit costs one line, and a program that frees what it allocates is one a tool can check.

`strace` shows the memory traffic of a session that adds five characters (addresses vary):

```console
$ strace -e trace=mmap,munmap ./character < tests/add-grows.in 2>&1 >/dev/null
mmap(NULL, 4096, ...) = 0x73f218988000        # the party: 4 records
mmap(NULL, 4096, ...) = 0x73f218987000        # grew to 8: a new block ...
munmap(0x73f218988000, 4096) = 0              # ... and the old one given back
mmap(NULL, 4096, ...) = 0x73f218988000        # grew to 16: another new block (reusing the freed address)
munmap(0x73f218987000, 4096) = 0
munmap(0x73f218988000, 4096) = 0              # quit: the last block given back
```

Every `mmap` has a matching `munmap`: no leak. Each block is one page, because 16 records × 52 bytes + the header still fit in 4096 bytes; that is the page-granularity cost of this simple allocator.

**Tests.** The program now has 20 tests. The 15 earlier ones needed no change except for the two new menu lines: comparing old and new outputs showed 56 added lines (`7) Add a character` and `8) List the party`, once per menu display) and nothing removed or altered. The five new tests cover listing, adding until the storage grows twice and searching for the new characters, name validation, end of input at the add prompt, and editing the first character after growth.

## 14.7 Guided exercises

1. **Do not resize when you do not have to.** `mem_usable` says how many bytes a block really holds. In `growth.asm` (grow-by-one), ask it before resizing, and skip the resize if the block already has room. How many resizes now for 1000 numbers? For 1100? Explain both.
2. **A bump allocator on `brk`.** Write `bump_alloc(size)`: move the break up by `size` (rounded up to a multiple of 16) and return the *old* break. Allocate blocks of 10, 100, and 1 byte; print the distance between them. What happens for an absurd size? Why can this allocator never free an individual block?
3. **Double free.** Predict, then run, two programs: (a) free a block twice in a row; (b) free A, allocate B, free A again, then write to B. Explain each result in terms of the header and `munmap`.
4. **Growth factor.** Change the growth rule of `growth.asm` to `cap + cap/2 + 1` (grow by half). Predict the number of resizes for 1000 numbers by simulating the rule on paper or in a few lines of Python, then check it.

## 14.8 Independent challenge

Write `mem_dup(rdi = source, rsi = length) -> rax`: allocate a new block, copy `length` bytes into it, and return it (or 0 if there is no memory). Duplicate the string "Brannoc", change the first letter of the *copy*, and print both to show that the original is unchanged. Document in a comment who owns the result.

## 14.9 Broken program

[`debugging/broken/14-stale-pointer/`](../../debugging/broken/14-stale-pointer/) keeps a scoreboard in an allocated block. It remembers where the best score is, then adds more scores. When the board is full it grows. Then it raises the best score and crashes. Find out with the debugger which instruction faults, what the registers hold, and whether the address it uses is still mapped. Then fix it without making the board any larger.

> **Hint.** Compare `$rbx` (the board) with `$r12` (the address of "the best score") at the crash, and run `info proc mappings`. Which of the two lies in a mapped page?

## 14.10 Documentation exercise

1. In `man 2 mmap`, find what `MAP_PRIVATE` and `MAP_ANONYMOUS` mean, what the call returns on error (and how the C library hides that), and what the manual says about `length` not being a multiple of the page size.
2. In `man 2 brk`, find the difference between the C library function and the raw system call, as quoted in Section 14.2.
3. In `man 3 malloc`, find what `malloc(0)` may return, and what `free(NULL)` does. Does our `mem_free(0)` match?
4. In Appendix D, find the register that carries the fourth argument of a system call, and the register the *function* calling convention uses instead (Appendix C §C.6). Why do they differ?

## 14.11 Summary

- A program gets memory from the kernel, in **pages**, with `mmap` (any number of pages, returned independently) or `brk` (move the end of the data area). Fresh anonymous memory is zeroed. Errors come back as `-errno`.
- Memory has three lifetimes: **static** (until the program ends), **stack** (until the function returns), **heap** (until you free it).
- An allocator's **contract**: check for 0; the caller owns the block until it frees it; free once; never touch a freed block; `resize` may move the block, which kills every old pointer to it.
- The classic bugs: leak, use after free, double free, stale pointer, missing check. A crash at the first bad access, as here, is easier to debug than a silent corruption.
- To grow an array, **allocate, copy, free**. **Doubling** makes appending cost O(1) on average; growing by one costs O(n) each time, O(n²) overall.
- Never keep an address into a block across an operation that may move it. Keep an **index**, or re-read the base.
- `malloc`-style allocation is one answer, not the only one. Chapter 19 builds an **arena** (allocate by moving a cursor, free everything at once) and a **pool** (equal-sized slots), and a **generational handle** that detects the stale pointer of this chapter's broken program.

## 14.12 Transfer

*Checked:* the code and results below come from the `ch14` files in [`reference/language-checks/`](../../../reference/language-checks/) (rerun with `make`); tested with GCC 15.2, rustc 1.99.1, Zig 0.17.0, Python 3.14.4, glibc 2.43.

**C** has `malloc`, `realloc`, and `free` (the same three operations as ours; [`malloc(3)`](https://man7.org/linux/man-pages/man3/malloc.3.html)). Watching a program with `strace` shows the strategy of Section 14.3 at work: after the first `malloc` had set the heap up, `malloc(100)` made **no system call at all**; `malloc(1 MiB)` made `mmap(NULL, 1052672, …)` (1 MiB plus one page), and its `free` made the matching `munmap`:

```text
write(2, "== malloc(100)\n", 15)        = 15
write(2, "== malloc(1 MiB)\n", 17)      = 17
mmap(NULL, 1052672, PROT_READ|PROT_WRITE, MAP_PRIVATE|MAP_ANONYMOUS, -1, 0) = 0x…
write(2, "== free(1 MiB)\n", 15)        = 15
munmap(0x…, 1052672)                    = 0
```

And use after free in C, as promised: the plain build **runs** and prints a garbage number (`read after free: -1146595894`; the value varies), because the freed memory is still mapped. Built with `gcc -g -fsanitize=address`, the same program stops with `ERROR: AddressSanitizer: heap-use-after-free … READ of size 4`, and shows where the block was allocated and freed. See the [AddressSanitizer documentation](https://clang.llvm.org/docs/AddressSanitizer.html). That is the tool to reach for when your C program corrupts memory.

**Rust** makes ownership part of the language, and the stale pointer of the broken program **does not compile**. This program holds a reference to an element of a `Vec` and then pushes to it:

```text
error[E0502]: cannot borrow `scores` as mutable because it is also borrowed as immutable
```

The compiler knows `push` may move the storage, so it refuses to let an earlier reference live across it, exactly the rule from Section 14.4. And a `Vec<u32>` grows by doubling, as we did, starting at 4: its capacity went `0 -> 4 (at len 1) -> 8 (at len 5) -> 16 (at len 9) -> 32 (at len 17) -> 64 (at len 33) -> 128 (at len 65)`. See the [`Vec`](https://doc.rust-lang.org/std/vec/struct.Vec.html) documentation for what is and is not guaranteed about capacity.

**Python** manages memory for you, so there is no free; but a `list` still grows ahead of need. Its size, as measured by `sys.getsizeof`, jumped only at lengths 1, 5, 9, 17, 25, and 33 (56 → 88 → 120 → 184 → 248 → 312 → 376 bytes). That is capacity 4, 8, 16, 24, 32, 40: **not** doubling, but still growing in steps, so appends are amortized cheap.

**Zig** makes the allocator an explicit argument, so you always see which one a function uses. `std.heap.page_allocator` is, in effect, our `mem_alloc`: allocating 100 bytes made `mmap(NULL, 4096, …)` and freeing it made `munmap(…, 4096)`. Zig's `DebugAllocator` reports leaks at the end of a program: for a block never freed it printed `error(DebugAllocator): memory address … leaked:` with the line that allocated it, and `deinit()` returned `leak`. `std.ArrayList(u32)` grew its capacity `0 -> 33 (at len 1) -> 83 (at len 34)` in this version, a different policy again, which is why the manual says not to depend on exact capacities.

The pattern across languages: **who frees** is either your discipline (C, Zig, assembly), the language rules checked at compile time (Rust), or a runtime that does it for you (Python). The cost is a trade between control, safety, and speed. Whatever the language, the machine underneath is doing what this chapter showed.

**OSE milestone:** the party lives in heap memory from `mem_alloc`, grows by doubling when a character is added, is freed at quit, and no code holds a character's address across an add; the program has 20 passing tests and every `mmap` has its `munmap`.
