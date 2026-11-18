# Chapter 19 — Allocators as Data Structures

<!-- diagrams: 13 -->

**Prerequisites:** Chapters 9 (functions and the stack), 12 (records), 14 (dynamic memory, especially the stale pointer of §14.5), 15 (data structures), and 16 (data-oriented design, "an index, not a pointer", §16.6).

**By the end of this chapter you can:**
- Say, for a piece of data, **how long it lives** and **how big it is**, and choose the allocator from the answer instead of using one allocator for everything.
- Write an **arena** (a bump allocator): one block, one cursor, **alignment** rounding, **marks** and **release**, and `trim`; and say what it gives you (speed, one `free` for everything) and what it takes away (no individual free).
- Write a **pool**: equal-sized slots and a **free list threaded through the free slots themselves**, so that allocate and free are a few instructions and need no header.
- Replace a pointer by a **generational handle** (`index` + `generation`), so that a handle to a freed slot is **detected**, not silently followed, and explain why a handle survives a pool that grows when a pointer does not.
- Measure the three allocators (Chapter 14's heap, the arena, the pool) on one job, and say which numbers are exact and which are one run on one machine.
- Read `std.heap.ArenaAllocator`, `FixedBufferAllocator`, and `MemoryPool` in Zig, `slotmap`-style code in Rust, and `obstack` in C as the same ideas.
- Use an arena and a pool in the OSE character manager: the removed characters live in a pool, and the text of a listing is built in an arena that is reset after every command.

## 19.1 Who owns the memory, and for how long?

Chapter 14 gave the program `mem_alloc` and `mem_free`. It is a complete answer to "I need some memory" and a poor answer to almost every more specific question. Here is how it works, in one picture: every block is **its own mapping**.

```text
  mem_alloc(56)                    mem_alloc(56)                    mem_alloc(56)
  +---------------------------+    +---------------------------+    +---------------------------+
  | 16-byte header | 56 bytes |    | 16-byte header | 56 bytes |    | 16-byte header | 56 bytes |
  | ... 4,024 bytes never used|    | ... 4,024 bytes never used|    | ... 4,024 bytes never used|
  +---------------------------+    +---------------------------+    +---------------------------+
   one page, one mmap call          one page, one mmap call          one page, one mmap call
```

A 56-byte object costs a whole 4,096-byte page and a system call to make, and another system call to give back. That is fine for a few big blocks, which is what the allocator was for. It is the wrong tool for twenty thousand small ones.

The question that picks a better tool is **lifetime**: *when does this memory stop being needed, and who knows?*

| The memory is needed... | Example in the character manager | A good allocator |
|---|---|---|
| until **this command finishes**, then all of it at once | the text of a party listing, built before it is written | an **arena** (§19.2) |
| until **someone removes it**, and every object is the same size | a removed character waiting in the undo stack (56 bytes each) | a **pool** (§19.3) with handles (§19.4) |
| for a time **nobody can predict**, and sizes vary | the party's columns, which grow (Chapter 14's vec) | the general-purpose heap of Chapter 14 |

Zig makes this choice impossible to avoid: **every function that allocates takes an allocator as an argument**, so the caller decides whether the memory comes from an arena, a pool, or the heap. This chapter builds the arena and the pool by hand, and then does what Zig's authors did: names the lifetime first.

## 19.2 The arena: one block and a cursor

An **arena** (also called a *bump allocator*) asks the kernel **once** for a big block and hands out pieces of it by moving a **cursor** forward. That is all.

```text
  base                                                                      base + cap
  +----------------------------------------------+--------------------------------------+
  |  A  | pad |     B      |  C  |               |  free space                          |
  +----------------------------------------------+--------------------------------------+
                                                  ^
                                                  arena.used  (the cursor: bytes handed out so far)
```

There is **no header per object**, no free list, and no search. An allocation is a few instructions. In exchange there is **no way to free one object**. You give back *everything* with `arena_reset`, or everything since a **mark** with `arena_release` (§19.2.2). So the lifetime of every object in an arena is the lifetime of the arena, and a design that uses arenas is a design that groups objects by when they die.

An arena is 32 bytes, [`lib/arena.inc`](../../projects/ose-character-manager/lib/arena.inc): the address of the block (`arena.base`), its size (`arena.cap`), the cursor (`arena.used`), and a high-water mark (`arena.peak`). `arena_init` makes the block with `mmap`; the kernel hands out the pages only when they are touched, so a large arena costs address space, not memory.

### 19.2.1 Alignment: rounding the cursor up

A dword should start at an address that is a multiple of 4, a qword of 8, an SSE register of 16 (Chapters 12 and 16). The arena cannot know what you will store, so you **tell it the alignment** with every request, and it rounds the cursor **up** to a multiple of it first:

> **start = (cursor + align − 1) & ~(align − 1)**   (align is a power of two)

Adding `align − 1` carries past the next multiple unless the cursor already is one; the AND clears the low bits. Here it is, in [`arena_functions.inc`](../../projects/ose-character-manager/lib/arena_functions.inc):

<!-- listing: ../../projects/ose-character-manager/lib/arena_functions.inc:56-83 -->
```asm
arena_alloc:
    mov   ecx, 1
    test  rdx, rdx
    cmovz rdx, rcx                  # alignment 0 means "no requirement"
    lea   rcx, [rdx - 1]            # the mask of the low bits that must be zero
    mov   rax, [rdi + arena.base]
    add   rax, [rdi + arena.used]   # the address of the cursor
    add   rax, rcx
    not   rcx
    and   rax, rcx                  # round UP to a multiple of the alignment: the start of the new block
    mov   r8, rax
    sub   r8, [rdi + arena.base]    # as an offset from the start of the block
    mov   r9, [rdi + arena.cap]
    cmp   r8, r9
    ja    .Larena_alloc_fail        # the padding alone does not fit
    sub   r9, r8                    # bytes left after the padding
    cmp   rsi, r9
    ja    .Larena_alloc_fail
    add   r8, rsi                   # the new cursor
    mov   [rdi + arena.used], r8
    cmp   r8, [rdi + arena.peak]
    jbe   .Larena_alloc_done
    mov   [rdi + arena.peak], r8
.Larena_alloc_done:
    ret
.Larena_alloc_fail:
    xor   eax, eax
    ret
```

Note that the arithmetic uses the **address** (`base + used`), not the offset, so the result is aligned in memory and not just in the arena; and that the two checks (`ja`) compare *sizes*, not addresses, so a huge `size` cannot wrap around. The program [`arena.asm`](arena.asm) puts an arena of 4,096 bytes behind six commands (`a SIZE ALIGN`, `m`, `r`, `x`, `t N`, `s`: six commands). Allocate three bytes, a dword, a byte, and a qword that wants 16-byte alignment:

<!-- run: printf 'a 3 1\na 4 4\na 1 1\na 8 16\ns\n' | ./arena -->
```console
$ printf 'a 3 1\na 4 4\na 1 1\na 8 16\ns\n' | ./arena
offset 0
offset 4
offset 8
offset 16
used 24 of 4096, peak 24, marks 0
```

```text
  offset:  0  1  2  3  4  5  6  7  8  9  10 11 12 13 14 15 16 17 18 19 20 21 22 23 24
         +--+--+--+--+--+--+--+--+--+--+--+--+--+--+--+--+--+--+--+--+--+--+--+--+
         | A| A| A|..| B| B| B| B| C|..|..|..|..|..|..|..| D| D| D| D| D| D| D| D|
         +--+--+--+--+--+--+--+--+--+--+--+--+--+--+--+--+--+--+--+--+--+--+--+--+
           ^           ^           ^                       ^                     ^
           a 3 1       a 4 4       a 1 1                   a 8 16                cursor = 24
           offset 0    offset 4    offset 8                offset 16             (".." = pad)
```

Twenty-four bytes of cursor for 16 bytes of data: 8 bytes are padding, the price of alignment. The order of the requests changes the waste; putting the biggest alignments first wastes the least (exercise 1).

### 19.2.2 Marks, release, reset, and trim

Three more functions let an arena be used as a **scratch space** that is cleaned up without freeing anything.

- `arena_mark` returns the cursor (a **mark**). `arena_release(mark)` puts the cursor back there: everything allocated since is gone, and its memory will be handed out again.
- `arena_reset` puts the cursor at 0 and returns how many bytes were in use.
- `arena_trim(end)` moves the cursor back to `end`, an address inside the used part. It is for the **last allocation**: ask for the most you could need, write what you write, give back the rest (exercise 6, and §19.7's listing buffer).

```text
  1. arena_mark: m = 24       2. arena_alloc 100          3. arena_release(m)
  +--------+---------------+  +--------+-------+------+  +--------+---------------+
  | in use | free          |  | in use | scr.  | free |  | in use | free          |
  +--------+---------------+  +--------+-------+------+  +--------+---------------+
           ^ cursor = 24               ^ cursor = 124            ^ cursor = 24 again
```

The driver has them as `m` (push a mark), `r` (release to the last mark), `x` (reset), and `t N` (trim to offset N):

<!-- run: printf 'a 10 1\nm\na 100 4\na 50 1\ns\nt 150\ns\nr\ns\nm\nx\nr\n' | ./arena -->
```console
$ printf 'a 10 1\nm\na 100 4\na 50 1\ns\nt 150\ns\nr\ns\nm\nx\nr\n' | ./arena
offset 0
mark 1 at 10
offset 12
offset 112
used 162 of 4096, peak 162, marks 1
trimmed to 150
used 150 of 4096, peak 162, marks 1
released to 10
used 10 of 4096, peak 162, marks 0
mark 1 at 10
reset (was 10)
stale mark
```

Read it from the top. The mark is 10 (`mark 1 at 10`); two allocations take the cursor to 162; `t 150` trims it back to 150 (the 12 bytes of the last allocation that were not needed are given back); `r` releases to the mark, so the cursor is at 10 again and **the high-water mark still says 162**. The last three commands show the weakness of a mark: it is only a number. After `m` (mark at 10) and `x` (reset to 0), the mark is *above* the cursor, and `r` answers `stale mark` instead of moving the cursor **up** into memory nobody has allocated. (`arena_release` refuses a mark above the cursor. A mark below the cursor that belongs to an earlier life of the arena is something an arena cannot detect; the next sections are about making that kind of mistake detectable.)

### 19.2.3 What an arena is good and bad at

- **Good:** an allocation is a handful of instructions and no system call; a thousand objects cost one `mmap` (§19.5 measures it); *freeing* is one assignment; objects that are allocated together sit together in memory (Chapter 16's lesson, for free).
- **Bad:** you cannot free one object; a pointer into the arena is **dead after a release or reset** and nothing tells you; the capacity is fixed unless you chain arenas (Zig's `ArenaAllocator` does).
- **The discipline:** decide the arena's lifetime first (a command, a request, a frame of a game, one compilation), put exactly the objects with that lifetime in it, and do not let a pointer into it outlive the reset.

## 19.3 The pool: equal slots and a free list

An arena cannot give one object back. A **pool** can, because every object has the same size: a free slot fits any request.

A pool is an array of **slots** of one size. The slots that are free are chained into a **free list**, and the chain lives **inside the free slots themselves**: the first four bytes of a free slot hold the *index of the next free slot*. A slot in use does not need that link, so it is used for the object.

```text
  pool.free = 3
   slot:     0       1       2       3       4       5
          +-------+-------+-------+-------+-------+-------+
          |   A   |   B   |   C   |  [4]  |  [5]  | [NONE]|     slots 3, 4, 5 are free:
          +-------+-------+-------+-------+-------+-------+     slot 3 holds "next free is 4",
   gens:  |   1   |   1   |   3   |   2   |   0   |   0   |     slot 4 holds "next free is 5",
          +-------+-------+-------+-------+-------+-------+     slot 5 holds "no next".
  free list:   pool.free -> 3 -> 4 -> 5 -> end
```

Allocate = take the head of the list. Free = put the slot back at the head. Both are O(1), and no memory is searched:

```text
  alloc: take the head                          free(slot 1): put it in front of the head
  head -> [3] -> [4] -> [5] -> end              head -> [3] -> [4] -> [5] -> end
  take slot 3, head = the link in slot 3        slot 1's link = 3, head = 1
  head ----------> [4] -> [5] -> end            head -> [1] -> [3] -> [4] -> [5] -> end
```

The code of `pool_alloc` after it has found a free slot (the start of the function grows the pool when there is none, §19.4):

<!-- listing: ../../projects/ose-character-manager/lib/pool_functions.inc:193-212 -->
```asm
.Lpool_alloc_take:
    mov   r9d, eax                  # the index of the slot we take
    mov   ecx, [rbx + pool.elem]
    mov   r8, r9
    imul  r8, rcx
    add   r8, [rbx + pool.slots]    # the slot's address
    mov   edx, [r8]                 # its link: the next free slot
    mov   [rbx + pool.free], edx    # becomes the head
    mov   rdi, r8
    xor   eax, eax
    rep   stosb                     # zero the slot (this also removes the link from the object's bytes)
    mov   r10, [rbx + pool.gens]
    add   dword ptr [r10 + r9*4], 1 # even -> odd: the slot is in use
    mov   eax, [r10 + r9*4]
    shl   rax, 32
    or    rax, r9                   # handle = generation << 32 | index
    inc   dword ptr [rbx + pool.live]
    mov   rdx, r8
    pop   rbx
    ret
```

It reads the link out of the slot, makes it the new head, **zeroes the slot** (with `rep stosb`: the slot is not fresh memory, it holds the old link and the old object's bytes), and then does the generation arithmetic of §19.4. A pool is 40 bytes ([`lib/pool.inc`](../../projects/ose-character-manager/lib/pool.inc)): the address of the slots, the address of the generations, how many slots there are (`pool.cap`) and how many are in use (`pool.live`), the head of the free list (`pool.free`), the slot size (`pool.elem`, at least 4 bytes for the link, rounded up to a multiple of 8) and a counter of `mmap` calls.

[`pool.asm`](pool.asm) is a driver like `arena.asm`: `n V` allocates a slot and stores V in it, `f I G` frees, `g I G` reads, `p` draws the pool. Four allocations, two frees, one more allocation:

<!-- run: printf 'n 10\nn 20\nn 30\nn 40\nf 1 1\nf 3 1\nn 50\np\n' | ./pool -->
```console
$ printf 'n 10\nn 20\nn 30\nn 40\nf 1 1\nf 3 1\nn 50\np\n' | ./pool
handle 0:1
handle 1:1
handle 2:1
handle 3:1
freed
freed
handle 3:3
slots: [10][.][30][50]
gens: 1 2 1 3
free: 1 -> end
```

Slot 1 was freed first, and slot 3 second, so slot 3 is the head: the fifth allocation took slot 3 (`handle 3:3`), not slot 1. The free list is a **stack**: the slot freed last is reused first, which is also the one most likely to still be in the cache. The printed `1 -> end` is the rest of the list: slot 1 is next.

## 19.4 Handles, not pointers

`pool_alloc` returns two things: the slot's **address** (in `rdx`) and a **handle** (in `rax`). Which should the program keep?

An address is one number and fast. It is also the Chapter 14 bug waiting to happen. Two things go wrong with a kept address:

1. **The pool grows.** A pool that is full doubles: it makes bigger arrays, copies the slots over, and unmaps the old arrays. Every address into the old array is now a pointer to unmapped memory (a crash, if you are lucky, §14.5).
2. **The slot is freed and reused.** The address is perfectly valid, and it now holds *somebody else's object*. Nothing crashes. This is the quiet, worse version of the bug.

Chapter 16 offered the cure for the first problem: keep an **index**. An index survives a growth, because it means "the *i*-th slot of whatever array is current". But an index does nothing about the second problem: slot 3 is slot 3 whether it holds your character or the next one. So the index gets a companion, a **generation**, and the pair is the **handle**:

```text
   a handle: 64 bits
   63                             32 31                              0
   +--------------------------------+--------------------------------+
   |   generation of the slot       |   index of the slot            |
   +--------------------------------+--------------------------------+
        e.g. 3                           e.g. 3        ->  printed as  3:3
```

The pool keeps one generation number per slot (the `gens` array of §19.3's picture) and changes it **every time the slot changes hands**: allocating adds 1, freeing adds 1. So a slot's generation is **odd while the slot is in use and even while it is free**, and a handle remembers the (odd) generation its slot had when the handle was made.

<!-- listing: ../../projects/ose-character-manager/lib/pool_functions.inc:220-236 -->
```asm
pool_get:
    mov   eax, esi                  # the index
    shr   rsi, 32                   # the generation
    cmp   eax, [rdi + pool.cap]
    jae   .Lpool_get_fail
    test  sil, 1
    jz    .Lpool_get_fail           # an even generation was never handed out in a handle (0 is the null handle)
    mov   rcx, [rdi + pool.gens]
    cmp   [rcx + rax*4], esi
    jne   .Lpool_get_fail           # the slot has been freed (and maybe reused) since this handle was made
    mov   ecx, [rdi + pool.elem]
    imul  rax, rcx
    add   rax, [rdi + pool.slots]
    ret
.Lpool_get_fail:
    xor   eax, eax
    ret
```

`pool_get` accepts a handle only if (1) the index is inside the pool, (2) the handle's generation is odd (an even one was never handed out; the handle `0` is therefore never valid, so `0` can mean "no handle"), and (3) it **equals** the slot's current generation. Anything else returns 0: *stale*. `pool_free` makes the same three checks and then adds 1:

<!-- listing: ../../projects/ose-character-manager/lib/pool_functions.inc:238-258 -->
```asm
# pool_free(rdi = pool, rsi = handle) -> eax = 1 if the slot was freed, 0 if the handle was stale (a double free is caught)
pool_free:
    mov   eax, esi
    shr   rsi, 32
    cmp   eax, [rdi + pool.cap]
    jae   .Lpool_free_fail
    test  sil, 1
    jz    .Lpool_free_fail
    mov   rcx, [rdi + pool.gens]
    cmp   [rcx + rax*4], esi
    jne   .Lpool_free_fail
    add   dword ptr [rcx + rax*4], 1 # odd -> even: every handle to this slot is now stale
    mov   esi, [rdi + pool.free]
    mov   r8d, [rdi + pool.elem]
    imul  r8, rax
    add   r8, [rdi + pool.slots]
    mov   [r8], esi                 # the slot's link: the old head ...
    mov   [rdi + pool.free], eax    # ... and the slot becomes the head
    dec   dword ptr [rdi + pool.live]
    mov   eax, 1
    ret
```

So freeing twice is caught (the second call finds an even generation and returns 0), and so is using a handle after the slot was reused. Watch it happen:

<!-- run: printf 'n 10\nn 20\nf 0 1\ng 0 1\nn 30\ng 0 1\ng 0 3\nf 0 1\np\n' | ./pool -->
```console
$ printf 'n 10\nn 20\nf 0 1\ng 0 1\nn 30\ng 0 1\ng 0 3\nf 0 1\np\n' | ./pool
handle 0:1
handle 1:1
freed
stale
handle 0:3
stale
value 30
stale
slots: [30][20][.][.]
gens: 3 1 0 0
free: 2 -> 3 -> end
```

```text
   time ->    n 10            f 0 1            g 0 1            n 30             g 0 1         g 0 3
              handle 0:1      freed            stale            handle 0:3       stale         value 30
   slot 0:    [ 10 ] gen 1    [ .  ] gen 2     [ .  ] gen 2     [ 30 ] gen 3     [ 30 ] gen 3  [ 30 ] gen 3
   0:1 is:    valid           valid, freed     NOT valid        NOT valid        NOT valid     (0:3 is valid)
```

The old handle `0:1` is refused twice: once when the slot is free (generation 2, even) and again after it holds a different object (generation 3, odd but not 1). It would take 2^31 allocate/free cycles of one slot to wrap a 32-bit generation around and make `0:1` valid again; a library meant for years of use retires such a slot instead, and this one does not (it says so in its header).

**The pool grows, and the handles do not notice.** When `pool_alloc` finds the free list empty, `pool_grow` makes arrays twice as big, copies, chains the new slots, and unmaps the old arrays:

```text
   before (4 slots, full)                       after (8 slots)
   slots   +----+----+----+----+               slots   +----+----+----+----+----+----+----+----+
   (old)   | A0 | A1 | A2 | A3 |   copy -->    (new)   | A0 | A1 | A2 | A3 | .. | .. | .. | .. |
           +----+----+----+----+                       +----+----+----+----+----+----+----+----+
   address of slot 0: P1          unmapped                address of slot 0: P2 (a different number)
   handle of slot 0:  0:1                                 handle of slot 0:  0:1   (the same)
   new free list:                                         4 -> 5 -> 6 -> 7 -> end
```

Five allocations on the driver, then `s`:

<!-- run: printf 'n 1\nn 2\nn 3\nn 4\nn 5\ns\n' | ./pool -->
```console
$ printf 'n 1\nn 2\nn 3\nn 4\nn 5\ns\n' | ./pool
handle 0:1
handle 1:1
handle 2:1
handle 3:1
handle 4:1
5 in use of 8 slots, mmap calls 4
```

`mmap calls 4`: two at the start (the slots, the generations), two more for the growth to 8. Exercise 4 prints the address before and after.

## 19.5 Three allocators, one job

[`bench.asm`](bench.asm) does the same work three ways: allocate 20,000 objects of 56 bytes (the size of one removed character in the undo stack of Chapter 16), store the number *i* in object *i*, add the numbers up by looking each object up again, and release them all. MODE 0 uses Chapter 14's heap, MODE 1 an arena, MODE 2 a pool with handles (each lookup is a `pool_get`, so the pool pays for its safety). It prints facts that do not change from run to run:

<!-- run: for m in heap arena pool; do ./bench_$m | grep -v '^time'; done -->
```console
$ for m in heap arena pool; do ./bench_$m | grep -v '^time'; done
mode: heap
objects: 20000
checksum: 199990000
mmap calls: 20000
bytes mapped: 81920000
mode: arena
objects: 20000
checksum: 199990000
mmap calls: 1
bytes mapped: 1122304
mode: pool
objects: 20000
checksum: 199990000
mmap calls: 28
bytes mapped: 1966080
```

<!-- expect: ./bench_heap => mmap calls: 20000 -->
<!-- expect: ./bench_arena => mmap calls: 1 -->
<!-- expect: ./bench_pool => mmap calls: 28 -->
- **`mmap calls: 20000`** for the heap: one per object. **`mmap calls: 1`** for the arena. **`mmap calls: 28`** for the pool: it starts with 4 slots and doubles, 4 → 8 → ... → 32,768, which is 14 sets of two arrays.
- The live data is 20,000 × 56 = 1,120,000 bytes. **`bytes mapped: 81920000`** is 20,000 pages: **73 times** the data. The arena mapped **1122304** (the data rounded up to a page, 1.002 times); the pool **1966080** (1.76 times: it grows by doubling, so up to half of the last array is unused, plus a generation per slot).

```text
   bytes mapped per 1,120,000 bytes of live data (one # is about 1x the live data)
   heap   |#########################################################################   73x
   arena  |#                                                                             1.0x
   pool   |##                                                                            1.8x
```

Timing is the part that is **not** exact. On this machine, loaded by an unrelated compile at the time (load average 13), five runs of each took, in microseconds: heap 97,922 to 110,771; arena 478 to 540; pool 1,490 to 1,892. So the heap took about **100 ms**, the arena **0.5 ms** and the pool **1.6 ms** (each program prints a `time:` line; yours will differ). The ratios are the finding: the arena was about **200 times faster** than Chapter 14's heap, and the pool about **60 times faster** than the heap and **3 times slower** than the arena. The pool pays for what the arena does not offer: it can free one object, and it checks every lookup.

A word of caution that applies to every number in this section. This is a deliberately kind benchmark for the arena and the pool: all the objects have one size and are freed together, which is what they are good at. A heap that handled mixed sizes and long lifetimes would not look this bad, and these two would not look this good. The result says: **when the lifetime and the size are known, say so**.

## 19.6 Choosing an allocator

| | **heap** (Chapter 14) | **arena** (§19.2) | **pool** (§19.3, §19.4) |
|---|---|---|---|
| Object sizes | any | any (give the alignment) | one size |
| Free one object | yes | **no** | yes, O(1) |
| Free everything | one by one | **one call** (reset / release) | one by one |
| Cost of allocate | a system call | a few instructions | a few instructions |
| Stale reference | undetected (crash or silent) | undetected after reset | **detected** (handle) |
| When memory runs out | returns 0 | returns 0 | grows (and slots move) |
| Use it for | few, large, long-lived | scratch with a known end | many small objects of one kind that come and go |

Said as a flow of questions:

```text
   Do the objects all die together (end of a command, a request, a frame)?
        |-- yes --> ARENA   (one reset frees them all; add marks for nested scratch)
        |-- no  --> Are they all the same size, and do they come and go one at a time?
                         |-- yes --> POOL + HANDLES   (free list; stale use is detected)
                         |-- no  --> HEAP (Chapter 14), or a pool per size class (the challenge)
```

The other languages ship these as library types (§19.13 tested them): Zig has `std.heap.ArenaAllocator`, `std.heap.FixedBufferAllocator` (an arena over a buffer you already own) and `std.heap.MemoryPool` (a pool); C's GNU C library has `obstack` (an arena with a push-and-grow interface); Rust's standard library has none of them but the `bumpalo` crate is an arena and the `slotmap` crate is this chapter's pool with handles (I did not use either: `ch19_alloc.rs` is a 25-line pool of my own).

## 19.7 OSE milestone: the graveyard and the scratch arena

Stage [`ch19-pools`](../../projects/ose-character-manager/ch19-pools/) takes `ch16-columns` and changes two things, both about *where memory comes from*. Nothing the program prints changes, except two new menu lines and two new commands.

**1. The undo stack becomes a stack of handles into a pool.** In Chapter 16 the undo stack was a vec of whole 56-byte entries (a removed character and the place it came from). Now the entries live in a **pool** (the *graveyard*), and the undo stack is a vec of **8-byte handles**:

```text
   undo stack (vec of handles)        graveyard (pool of 56-byte slots)
   +-------+                          +--------+--------+--------+--------+
   |  0:1  | ---- Pip Underbough ---> | Pip    | Isolde | free   | free   |
   +-------+                          +--------+--------+--------+--------+
   |  1:1  | ---- Isolde Verrane ---> | slot 0 | slot 1 | slot 2 | slot 3 |
   +-------+                          | gen 1  | gen 1  | gen 0  | gen 0  |
     ^ top                            +--------+--------+--------+--------+
     |                                                    free list: 2 -> 3 -> end
   `u` pops 1:1; pool_get finds Isolde's entry (or says STALE); the entry goes back into
   the party; pool_free gives slot 1 back (its generation goes up to 2).
```

`r` (remove) gathers the character into a record, `pool_alloc`s a slot, copies the 56 bytes in, and pushes the handle. `u` (undo) pops a handle, calls `pool_get`, and **if it returns 0 reports the stale handle and restores nothing** (it cannot happen in the program as it is; the control build, below, makes it happen on purpose). The new command **`g`** lists the graveyard, newest first, through the handles.

**2. Listings are built in a scratch arena.** `8` (list the party) and `g` build their text in an arena that **the main loop resets before every command**. The command asks the arena for a 4,096-byte buffer, appends to it, writes it with one system call, and **trims** the arena back to the end of the text it actually wrote (`arena_trim`: the buffer was the last allocation). A very long listing fills the buffer, writes it out, and goes on from the start of it: 200 characters need two flushes, and the arena never holds more than 4,096 bytes.

```text
   scratch arena, 65,536 bytes: three moments of one listing command
   sb_begin       |[ 4,096-byte buffer, empty ........................]  free .........|
   sb_str, sb_num |[ text so far ####|(rest of the buffer, unused) ....]  free .........|
   sb_done        |[ text ####]  (trimmed: the cursor is back at the end of the text)    |
   main loop      |  arena_reset: the cursor is back at 0 before the next command        |
```

The new command **`k`** prints the state of both: how many graveyard slots are in use out of how many, and how many bytes the *previous* command used in the arena. A session (the lines that matter, filtered out of the whole output):

<!-- run: make -s -C ../../projects/ose-character-manager/ch19-pools character >/dev/null 2>&1 && printf 'r\nPip Underbough\nr\nIsolde Verrane\ng\n8\nk\nu\ng\nk\nq\n' | ../../projects/ose-character-manager/ch19-pools/character | sed 's/^> //' | grep -E '^(Graveyard|Scratch|[0-9]+\.)' -->
```console
$ printf 'r\nPip Underbough\nr\nIsolde Verrane\ng\n8\nk\nu\ng\nk\nq\n' | ./character | sed 's/^> //' | grep -E '^(Graveyard|Scratch|[0-9]+\.)'
1. Isolde Verrane (level 2), was number 2
2. Pip Underbough (level 1), was number 3
1. Brannoc Thistledown (level 1)  <- current
2. Zenobar the Grey (level 3)
Graveyard pool: 2 of 4 slots in use.
Scratch arena: the last command used 75 of 65536 bytes.
1. Pip Underbough (level 1), was number 3
Graveyard pool: 1 of 4 slots in use.
Scratch arena: the last command used 42 of 65536 bytes.
```

The first `g` listed Isolde (removed last) before Pip, with the place each came from; `8` listed the two characters left; `k` reported 2 slots in use out of 4 and **75 bytes** for the `8` before it (that is exactly the length of the two lines of the listing). After `u`, one slot is back in the free list; the `g` before the second `k` used 42 bytes.

**How I tested it.** The program must still be Chapter 16's program, so the first test is that **every one of Chapter 16's 27 session tests gives the same output, apart from the two new menu lines**:

<!-- run: ../../projects/ose-character-manager/ch19-pools/tests/same_as_ch16.sh -->
```console
$ ../../projects/ose-character-manager/ch19-pools/tests/same_as_ch16.sh
pass  27 session tests give Chapter 16's output (apart from the two new menu lines)
```

Five new session tests (`graveyard-empty`, `graveyard-list`, `graveyard-long`, `pool-grows`, `scratch-chunks`) make 32. The `pool-grows` test removes six characters so that the pool of 4 doubles to 8 (`k` says `6 of 8`), and `scratch-chunks` lists a party of 204 so that the listing buffer is flushed twice. Then **eight random sessions** of 600 commands (`fuzz_graveyard.py`) are compared with a model made of Python lists: the party list, the graveyard list, the slots in use *and the capacity of the pool*, and the **arena byte count of the previous command**, which the model computes by simulating the 4,096-byte buffer. Eight more random sessions are Chapter 16's own fuzz test, unchanged.

The **control** is a second build, `character_stalebug`, which has one deliberate bug: `r` frees the graveyard slot immediately, while its handle is still on the undo stack. The program must notice: `g` must say the entry is lost, and `u` must refuse to restore anything:

<!-- run: make -s -C ../../projects/ose-character-manager/ch19-pools character_stalebug >/dev/null 2>&1 && ../../projects/ose-character-manager/ch19-pools/tests/check_stale.sh -->
```console
$ ../../projects/ose-character-manager/ch19-pools/tests/check_stale.sh
pass  a premature free is caught: g says the entry is lost and u refuses (stale handle)
```

(Without the generation check a program like this would restore a character from a slot that had been freed, and quite possibly reused: the bug of §19.10.) The stages of Chapters 21 to 24 and the finished program of Chapter 26 are not changed by this stage: it is a branch off `ch16-columns`.

## 19.8 Guided exercises

Solutions are in [`exercises/solutions/ch19/`](../../exercises/solutions/ch19/), checked by `check_ch19.py`.

1. **Predict the offsets.** Without running anything, work out what each command prints, then check with `./arena`: `a 1 1`, `a 4 4`, `a 3 1`, `a 8 8`, `a 1 16`, `a 16 16`, `s`. Draw the table *cursor before, rounded up to, start, cursor after*. How many of the bytes the cursor passed are padding?
2. **Scratch regions.** A loop needs 100 bytes (aligned to 4) and 50 bytes of scratch per iteration. Write a program that runs 1,000 iterations in an arena of 4,096 bytes, (a) taking an `arena_mark` before and an `arena_release` after every iteration, and (b) with no release, until the arena is full. What is the peak in (a)? After how many iterations does (b) fail, and why is it not 4,096 ÷ 150 = 27?
3. **Too small a slot.** Call `pool_init` with slot sizes 1, 2, 3, 4, 5, 8, 9, 16, 65,536 and 65,537. Print, for each, whether it was refused, and the size of the slots it made. Why is 4 the smallest size, and why are the others rounded?
4. **Growth moves slots.** Fill a pool of 4 slots (store 100 + *i* in slot *i*), keep a **pointer** to slot 0 and the **handle** of slot 0, then allocate a fifth. Print the capacity, whether the slot's address changed, and what the handle still reads. (Do not read through the old pointer: why not?)
5. **Draw the pool.** Start with a new pool of 4 slots and do `n 10`, `n 20`, `n 30`, `n 40`, `f 1 1`, `f 3 1`, `n 50`, `f 0 1`. On paper, draw the slots, the generations and the free list after each step, and give the handle of the fifth allocation. Check with `./pool`.
6. **Trim.** Write `fmt_u32(arena, n)`: it asks the arena for 10 bytes (the most digits a 32-bit number has), writes the decimal digits of `n`, **trims** the arena back to the end of the digits, and returns the address and the count. Call it for 12345, 7 and 4000000000, printing the arena's `used` each time.

## 19.9 Independent challenge

**Size classes.** A pool has one slot size. A general allocator needs several. Build a **size-class allocator** from two pools: objects of 1 to 16 bytes go to a pool of 16-byte slots, objects of 17 to 64 bytes to a pool of 64-byte slots, anything else is refused. The caller gets **one kind of handle**, and `sc_get` and `sc_free` must work out which pool the handle belongs to *without being told*: hide the class in the handle (the top bit of the index is free, because a pool has at most 2^24 slots). 

```text
   a handle with the class hidden in it:
   63                            32 31 30                             0
   +--------------------------------+--+--------------------------------+
   |   generation                   |C |   index within that class's pool|
   +--------------------------------+--+--------------------------------+
   C = 0: the pool of 16-byte slots;  C = 1: the pool of 64-byte slots
```

Write a driver with the commands `a SIZE V`, `g I G`, `f I G` and `s` (how many slots of each class are in use out of how many), and test it against a model written in Python that keeps two lists. Include handles that are stale because the object was freed, and handles of the wrong class.

## 19.10 Broken program

[`debugging/broken/19-stale-handle/`](../../debugging/broken/19-stale-handle/) is a graveyard of four slots with generational handles (a small version of this chapter's pool, in one file). It buries two characters, **clears the graveyard**, buries a third, and then undoes the first burial with the handle it kept. A correct program says the handle is stale. This one restores a different character, and prints nothing wrong. Find out why. A hint, if you want one: compare the handle printed for the first burial with the handle printed for the third. Write the root cause down before you look at the solution.

## 19.11 Documentation exercise

1. `man 2 mmap`: what does `MAP_ANONYMOUS` say about the contents of the new pages, and what should `fd` be? Which of the allocators in this chapter depends on the first answer, and which one has to clear memory itself?
2. `man 2 munmap`: must `addr` be a multiple of the page size? Must `length`? What happens if you touch the memory afterwards?
3. In the Zig installation, `zig env` prints `std_dir`; open `heap/ArenaAllocator.zig` there. What are the three modes of `reset`? Which one is `arena_reset`? What does the file header say about freeing a single item?
4. Open the header comment of `lib/pool_functions.inc`. How long is a pointer returned by `pool_alloc` good for? Design an experiment that tests the claim (exercise 4 is one).
5. In the Intel SDM, read the entry for `STOS`. What registers does `rep stosb` use, and what does the direction flag do? Which instruction of `pool_alloc` uses it?

## 19.12 Summary

- An allocator is a **decision about lifetime and size**, not just a source of memory. Chapter 14's heap makes one mapping per block (a page and two system calls for a 56-byte object); that is the right answer to "I do not know", and a slow answer to "I do".
- An **arena** is a block and a cursor. Allocate = round the cursor up to the alignment and add the size. No individual free; **mark / release**, **reset**, and **trim** give it scratch-space and last-allocation semantics. Measured on 20,000 objects: `mmap calls: 1`, 200 times faster than the heap on one run.
- A **pool** is equal slots plus a **free list stored in the free slots**. Allocate and free are O(1) and header-free. Pool slots are reused **most recently freed first**.
- A pointer into a pool dies when the pool grows or the slot is reused. A **handle** (`index` + `generation`, generation **odd = in use**, +1 on both allocate and free) survives growth and is **refused** after a reuse: stale handles and double frees are detected.
- The invariant "freeing always raises the generation" must hold on **every** path that frees (the broken program is a bulk clear that forgets).
- Measured, with the pool paying for its handle checks: heap `bytes mapped: 81920000`, arena `1122304`, pool `1966080` for 1,120,000 bytes of data; times of about 100 ms, 0.5 ms and 1.6 ms on one loaded machine. Believe the ratios, not the milliseconds.
- In the OSE manager the removed characters live in a pool (`u` follows a handle and refuses a stale one) and every listing is built in an arena that is reset before the next command. The stage passes all of Chapter 16's tests unchanged.

## 19.13 Transfer

*Checked:* the code and results below come from the `ch19` files in [`reference/language-checks/`](../../../reference/language-checks/) (rerun with `make ch19`); GCC 15.2, rustc 1.98.1, Zig 0.17.1, Python 3.14.4, built with optimization, 20,000 objects of 56 bytes in each. The checksums and the stale-handle lines never change; the timings are one run on a loaded machine.

<!-- run: make -s -f Makefile -f ch19.mk ch19 -C ../../../reference/language-checks 2>&1 | grep -E "stale|checksum 199990000|get\(a\)" | sed 's/, [0-9.]* ms$//' -->
```console
$ make ch19 | grep -E 'stale|checksum|get' | sed 's/, [0-9.]* ms$//'
C malloc   checksum 199990000
C arena    checksum 199990000
C obstack  checksum 199990000
C pool     checksum 199990000
C pool: a = {0,1}, b = {0,3}; pool_get(a) is NULL (stale), pool_get(b) finds the slot
Rust Box      checksum 199990000
Rust Vec      checksum 199990000
Rust pool     checksum 199990000
Rust pool: a = Handle { idx: 0, generation: 1 }, b = Handle { idx: 0, generation: 3 }; get(a) = None, get(b) = Some("Pip")
Rust: removing a stale handle again returns None
Zig page     checksum 199990000
Zig arena    checksum 199990000
Zig fixedbuf checksum 199990000
Zig pool     checksum 199990000
Python pool: a = (0, 1), b = (0, 3); get(a) = None, get(b) = 'Pip'
Python: removing a stale handle again returns False
```

**Zig** is where this chapter is closest to the standard library, because allocation is *a parameter*. `std.heap.page_allocator` is Chapter 14's heap: it makes one mapping per allocation, and 20,000 objects took about 110 ms, the same as `bench_heap`. `std.heap.ArenaAllocator.init(page_allocator)` is the arena (about 0.6 ms); its `reset(.retain_capacity)` keeps the memory and moves the cursor back, our `arena_reset`; `std.heap.FixedBufferAllocator` is an arena over a buffer you already own (0.3 ms); and `std.heap.MemoryPool(Obj)` is the pool: `create` and `destroy`, with the free list stored in the free items, as here (0.6 ms). It has no generations: a `destroy`ed pointer is not detected. What *does* detect stale uses in Zig is `std.heap.DebugAllocator` (in debug builds): its header says it "never reuses memory addresses", detects double frees, and, when a page "is no longer needed", gives it back "as soon as possible, so that it causes page faults when used" (the price: "more than 100 bytes of overhead to manage the allocation for one byte"). That is the same idea as the handle, bought with a slower allocator.

**C** has `malloc`, which keeps free lists inside a big heap instead of making a mapping per block (0.7 ms for the 20,000 objects, against about 100 ms for ours). The arena of `ch19_alloc.c` is three lines (`arena_alloc`) and took 0.02 ms. glibc's **`obstack`** is an arena with an interface for growing the last object: `obstack_alloc`, `obstack_grow`, `obstack_free(&ob, NULL)` (0.06 ms); the macros `obstack_chunk_alloc` and `obstack_chunk_free` name the backing allocator, the way Zig passes one. The pool in C is the same as in assembly (0.13 ms), and the stale demonstration prints `pool_get(a) is NULL (stale)`.

**Rust** has no standard arena or pool, but the pieces are short: `Vec::with_capacity(n)` is an arena of one type (0.34 ms), a `Vec<(u32, Option<T>)>` with a stack of free indexes is the pool with generations (0.56 ms; the `slotmap` crate is this, with more care), and `Box::new` per object is the heap (0.86 ms, with Rust's default allocator, which is not a mapping per object). The stale handle prints `get(a) = None`, and removing it again prints `None`: the double free is caught. (One surprise while writing it: `gen` is a **reserved keyword** in the 2024 edition of Rust, so the field is called `generation`.)

**Python** manages the memory itself, and the lesson survives anyway: a list of values, a list of generations and a list of free indexes, and a handle `(index, generation)`. `p.get(a)` is `None` after the slot was reused.

The pattern across languages: *the allocator is a design decision with a name.* Zig says it in the type signature of every function; in C and Rust you say it by choosing a library; in assembly you say it by writing 30 instructions.

**OSE milestone:** the graveyard is a pool and the scratch text is an arena (`lib/arena.inc`, `lib/pool.inc`, stage `ch19-pools`): 32 session tests, 16 random sessions and the stale-handle control pass, and all of Chapter 16's tests give the same output. `make test` in this chapter's directory checks the two drivers against Python models (6 random sessions each), runs four **controls** (a copy of the library with one bug, which the same tests must catch: no alignment, no capacity check, no generation bump on free, no generation check on get), and ends with `tools/check_prose.py`, which re-runs every command and re-reads every listing quoted in this chapter.
