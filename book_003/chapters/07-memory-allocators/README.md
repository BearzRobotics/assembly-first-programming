# Chapter 7 — Memory Allocators

<!-- diagrams: 9 -->

Every program you have written so far asked for memory in one of three ways: a fixed array in the data segment, a slice of the stack, or a call to something called an allocator. This chapter opens the third box. An allocator is an ordinary program with a hard job: it is handed large, page-sized regions by the kernel and must turn them into the many small, differently sized, differently aligned pieces that the rest of the program asks for, and take them back again in any order, quickly, without ever handing the same byte to two owners. You will build three of them in Zig 0.17.1: a general-purpose free-list allocator, an arena and a pool. You will build the test that decides whether an allocator deserves trust, and a set of deliberately broken allocators to prove that the test can fail.

**Prerequisites.** [Book 1, Chapter 14](../../../book_001/chapters/14-dynamic-memory/README.md) built a heap in assembly and [Book 1, Chapter 19](../../../book_001/chapters/19-allocators/README.md) built an arena, a pool and generational handles; this chapter reuses the ideas and the vocabulary, and says what Zig's `std.mem.Allocator` interface adds. Chapter 6 (virtual memory) explains where the pages come from; here we only need to know that the kernel hands them out through `mmap` and `brk` in multiples of the page size. Book 2, Chapter 12 ([reconstructing data structures](../../../book_002/chapters/12-reconstructing-data-structures/README.md)) showed what allocator headers look like from the outside.

**By the end of this chapter you can**

- say what an allocator must guarantee, and read Zig's `std.mem.Allocator` interface;
- lay out, split, coalesce and align blocks in a boundary-tag free list, and explain first fit and best fit by their measured fragmentation;
- write an arena (bump) allocator and a pool (slab) allocator, and say what each gives up to be fast;
- make an allocator safe for several threads, and say what the simple way costs;
- test an allocator with a randomized torture test, with invariant checks and with controls that must fail;
- benchmark allocators without fooling yourself.

Everything here runs with `zig build` in this directory (`make`). `zig version` must print:

<!-- expect: zig version => 0.17.1 -->
<!-- run: zig version -->
```console
$ zig version
0.17.1
```

## 7.1 What an allocator is for

The kernel does not give a program 100 bytes. It gives pages: on x86-64 Linux, 4096 bytes at a time, at page-aligned addresses, through `mmap` (or by moving the program break with `brk`). A program that needs a 100-byte record, a 24-byte list node and a 3,000-byte buffer cannot make three system calls per request: a system call costs far more than the work around it, and the kernel would waste a page per request. So a user-space program puts a library between itself and the kernel, and that library has four obligations:

1. **Alignment.** A returned pointer must be aligned as the caller said. SIMD loads want 16 or 32 or 64; a `u64` wants 8; a struct that holds one of those inherits it.
2. **Disjointness.** No two live allocations overlap. Breaking this is a bug nobody notices until memory is corrupted somewhere unrelated.
3. **Reuse.** A freed block must come back, or a program that allocates and frees in a loop eats memory without bound.
4. **Speed and thrift.** The allocator's own bookkeeping costs memory (headers) and time (searching); the less of both, the better; and no allocator is best at everything.

```text
   the program                                       the kernel
 +-----------------+      alloc(100)        +-----------------------------+
 | list nodes      | ---------------------> |                             |
 | records, buffers|      free(p)           |  allocator (this chapter)   |
 | strings         | <--------------------- |  owns pages, cuts them up   |
 +-----------------+                        +--------------+--------------+
                                                           | mmap / munmap / brk
                                                           v          (whole pages only)
                                                 +--------------------+
                                                 |  kernel: pages     |
                                                 +--------------------+
```

### The interface Zig gives you

Zig does not have one global `malloc`. A function that needs memory takes an `std.mem.Allocator` argument, a pointer plus a table of four functions. I read `lib/std/mem/Allocator.zig` of the pinned release rather than trust memory (the interface has changed over the last few releases), and this is what 0.17.1 says:

| function | what it must do | what the caller promises |
|---|---|---|
| `alloc(ctx, len, alignment, ret_addr) ?[*]u8` | return `len` bytes at `alignment`, or `null` | `len` is greater than zero |
| `resize(ctx, memory, alignment, new_len, ret_addr) bool` | grow or shrink **in place**; `true` only if the address is unchanged | `memory.len` is the length last requested |
| `remap(ctx, memory, alignment, new_len, ret_addr) ?[*]u8` | grow or shrink, **may move**; `null` means "copying yourself would be as cheap" | same |
| `free(ctx, memory, alignment, ret_addr) void` | take the block back | same length and alignment as the allocation |

Three things are different from C's `malloc`. The size is passed to `free`, so the allocator does not have to store it (ours stores it anyway, for other reasons). The alignment is a parameter, so there is no `memalign`. And failure is a value (`null`, which the convenience wrappers such as `a.alloc(u8, n)` turn into `error.OutOfMemory`), not a global `errno`. Look at how our free list publishes itself as an `Allocator`:

<!-- listing: src/freelist.zig:59-61 -->
```zig
    pub fn allocator(self: *FreeList) Allocator {
        return .{ .ptr = self, .vtable = &.{ .alloc = alloc, .resize = resize, .remap = Allocator.noRemap, .free = free } };
    }
```

`Allocator.noRemap` is the library's "not supported" function; the caller then does the copy itself.

**Look it up.** Read the doc comments of the four functions in `lib/std/mem/Allocator.zig` of your Zig installation (`zig env` prints `.std_dir`); in particular what they say about `memory.len` and `ret_addr`. Section 7.14 turns one of those sentences into an experiment.

## 7.2 Alignment

An address is *aligned to 64* when it is a multiple of 64. Alignments in Zig are powers of two, and a request such as "100 bytes, aligned to 64" means the returned address must satisfy `address % 64 == 0`. The allocator can get there only by choosing where the block starts. Our free list keeps every block, header included, on a 16-byte boundary (the header is 16 bytes and the payload follows it, so payloads are 16-aligned for free). A bigger alignment needs a front gap:

```text
 free block, 16-byte aligned                     want a payload aligned to 64
 +----------------------------------------------------------------+
 |hdr| ...................................................         |
 +----------------------------------------------------------------+
 ^   ^
 |   first payload address = block + 16   (aligned to 16 only)
 |
 |   round up to the next multiple of 64:        p = alignForward(block + 16, 64)
 |
 |   the gap [block, p - 16) must itself be a legal block: at least 32 bytes
 v
 +---------------+----+---------------------------------------+
 | front: FREE   |hdr | payload at p (a multiple of 64) ...   |
 +---------------+----+---------------------------------------+
 block           p-16 p
```

If the gap would be smaller than the smallest block (32 bytes: a 16-byte header and the 16 bytes that hold the free-list links), the code moves `p` up to the next multiple. This is the function:

<!-- listing: src/freelist.zig:98-105 -->
```zig
    fn fit(h: *Header, need: usize, align_bytes: usize) ?struct { gap: usize, total: usize } {
        const base = @intFromPtr(h);
        var p = std.mem.alignForward(usize, base + header_size, align_bytes);
        if (p != base + header_size and p - header_size - base < min_block) p = std.mem.alignForward(usize, base + header_size + min_block, align_bytes);
        const gap = p - header_size - base;
        if (gap + need > h.size()) return null;
        return .{ .gap = gap, .total = gap + need };
    }
```

It returns the size of the front gap and the total number of bytes the block must have counting that gap, or `null` if this block is too small. Nothing about alignment is magic; it is `alignForward` and one special case.

## 7.3 The free-list allocator

The allocator manages one buffer (`[]u8`). The buffer is cut into **blocks** that tile it exactly: each block starts where the previous one ends. Every block begins with a 16-byte header that holds its size and, in the lowest bit of the size (sizes are multiples of 16, so that bit is free), whether it is in use; and a second word, the size of the block *before* it. That second word is a *boundary tag*: it lets `free` find the previous block in constant time without walking from the start. A free block keeps two more pointers in the space where the payload would be, which thread the free blocks into a doubly linked list:

<!-- listing: src/freelist.zig:19-35 -->
```zig
const Header = extern struct {
    size_used: usize,
    prev_size: usize,

    fn size(h: *const Header) usize {
        return h.size_used & ~@as(usize, 1);
    }
    fn used(h: *const Header) bool {
        return h.size_used & 1 != 0;
    }
};

const Free = extern struct {
    h: Header,
    next: ?*Free,
    prev: ?*Free,
};
```

```text
 buffer (1,024 bytes in the lab below)
 +--------+---------------------+--------+-----------------------+--------+------------+
 | header | payload (used)      | header | payload (free)        | header |  ...       |
 +--------+---------------------+--------+-----------------------+--------+------------+
 |size_used|prev_size|          |size_used|prev_size|next|prev|  |
 | 8 bytes | 8 bytes |          | 8 bytes | 8 bytes |8 b |8 b |
 +-- 16 bytes header --+        +-- 16 bytes header --+- 16 -+     a free block holds the links
                                                                    in its own payload: the
 size_used:  block size including the header; bit 0 = 1 means in use    smallest block is 32 bytes
 prev_size:  size of the block just before this one (0 for the first block)
```

```text
 alloc(40)  -> need = 48 + 16 = 64 bytes     (payload rounded to 16, plus the header)

 before   +-----------------------------------------------+
          | FREE 304 bytes                                |    chosen by the policy
          +-----------------------------------------------+
 split    +-----------------+-----------------------------+
          | USED 64         | FREE 240                    |    tail >= 32: it becomes a block of its own
          +-----------------+-----------------------------+
          the block after the tail learns prev_size = 240; the tail joins the free list
          if the tail would be < 32 bytes the caller simply gets the whole block (internal fragmentation)
```

`alloc` walks the free list, picks a block according to the policy (**first fit** takes the first block that is big enough; **best fit** scans the whole list for the block that wastes the least), *splits* off the unused tail as a new free block if it is at least 32 bytes, and returns the payload. `free` marks the block free and *coalesces*: if the next block is free, they merge; if the previous one is free (found through `prev_size`), they merge too. Without coalescing, a program that allocates and frees a thousand 16-byte blocks leaves a thousand 32-byte free blocks and can never satisfy a request for 100 bytes. This is the whole of `free`:

<!-- listing: src/freelist.zig:159-177 -->
```zig
    fn do_free(self: *FreeList, ptr: [*]u8) void {
        var h: *Header = @ptrFromInt(@intFromPtr(ptr) - header_size);
        h.size_used &= ~@as(usize, 1);
        if (self.bug != .no_coalesce) {
            if (self.next_block(h)) |n| if (!n.used()) {
                self.unlink(@ptrCast(@alignCast(n)));
                h.size_used += n.size();
            };
            if (h.prev_size != 0) {
                const p: *Header = @ptrFromInt(@intFromPtr(h) - h.prev_size);
                if (!p.used()) {
                    self.unlink(@ptrCast(@alignCast(p)));
                    p.size_used += h.size();
                    h = p;
                }
            }
        }
        self.fix_next(h);
        self.push(@ptrCast(@alignCast(h)));
```

```text
 free(B) with its neighbours in the four possible states (U = used, F = free)

 U  B  U     B just turns free                         +---+---+---+       +---+---+---+
                                                       | U | B | U |  -->  | U | F | U |
 U  B  F     B merges with the block behind it         +---+---+---+       +---+---+---+
 F  B  U     B merges with the block before it, found through B's prev_size
 F  B  F     all three become one block: both neighbours leave the free list, the merged one enters
                                                       +---+---+---+       +-----------+
                                                       | F | B | F |  -->  |     F     |
                                                       +---+---+---+       +-----------+
```

Each operation must also keep the boundary tags truthful: after any block changes size, the block behind it must be told (`fix_next`). Forgetting that is a classic bug; section 7.9 plants it on purpose.

### A lab: watch the blocks move

`alloctool layout` runs a fixed script on a 1 KiB buffer and prints one line per block after each step (the offset is from the start of the buffer, which the program aligns to 256 so that the lines are the same on every run):

<!-- run: ./zig-out/bin/alloctool layout -->
```console
$ ./zig-out/bin/alloctool layout
start
  +0000   1024 bytes  free
after alloc 100, 200, 50, 300
  +0000    128 bytes  used
  +0128    224 bytes  used
  +0352     80 bytes  used
  +0432    320 bytes  used
  +0752    272 bytes  free
after free of the 200
  +0000    128 bytes  used
  +0128    224 bytes  free
  +0352     80 bytes  used
  +0432    320 bytes  used
  +0752    272 bytes  free
after free of the 50 (its neighbour on the left is free: they merge)
  +0000    128 bytes  used
  +0128    304 bytes  free
  +0432    320 bytes  used
  +0752    272 bytes  free
alloc 10 bytes aligned to 64: payload at +192 (a multiple of 64: true)
  +0000    128 bytes  used
  +0128     48 bytes  free
  +0176     32 bytes  used
  +0208    224 bytes  free
  +0432    320 bytes  used
  +0752    272 bytes  free
after freeing everything
  +0000   1024 bytes  free
```

Read it against the diagram. The four requests (100, 200, 50 and 300 bytes) become blocks of 128, 224, 80 and 320 bytes: the payload is rounded up to a multiple of 16 and 16 bytes of header are added. Freeing the 200-byte block turns it into a free block; freeing the 50-byte block next to it **merges** the two into one free block of 304 bytes (224 + 80), which is what the third dump shows. The aligned request is the instructive one. The hole starts at +128, so its first payload address would be +144; the next multiple of 64 is +192 (the buffer itself is aligned to 256, so offsets and addresses agree modulo 64). That puts the new block's header at +176 and leaves 48 bytes in front, which is at least the 32-byte minimum, so the front becomes a free block of its own. The new block is 32 bytes: 16 of header and 16 for the ten requested. Finally everything is freed and the buffer is one 1,024-byte block again, which is the property the tests of section 7.9 insist on.

```text
 before:  +0128 [ 304 bytes free                                              ]
                 hdr  payload ...
 want:    10 bytes, aligned to 64 (the payload must start at a multiple of 64 in memory)

 after:   +0128 [ 48 free ][ 32 used ][ 224 free                              ]
                 ^ front gap  ^ header at +176, payload at +192 = 3 x 64
```

## 7.4 Fragmentation: why first fit and best fit differ

An allocator can run out of memory without being full. If a program leaves one live block in every 512 bytes of a 64 KiB buffer, 63 KiB are free and a 1 KiB request still fails: free memory exists, but not contiguous free memory. This is **external fragmentation**. (Internal fragmentation is the other kind: the 28 bytes wasted when a 100-byte request occupies a 128-byte block.) Which free block `alloc` chooses influences how it develops, so I measured it. `alloctool frag POLICY` runs a fixed random workload on a 64 KiB buffer: grow to about half full with blocks of 16 to 511 bytes, then 50,000 steps of churn (free a random live block, allocate a new one), then ask for 512-byte blocks until the allocator says no. The generator is the standard library's `Xoshiro256` with a fixed seed, so the numbers are the same every time for this Zig release.

<!-- run: ./zig-out/bin/alloctool frag first -->
```console
$ ./zig-out/bin/alloctool frag first
policy first_fit
live blocks 132, live payload 32940 bytes, allocations refused during the churn 0
state: used 132 blocks / 36240 bytes; free 59 blocks / 29296 bytes; largest free block 6944
map, one cell per KiB (# mostly used, . mostly free):
#############..#.#...##.####.###.#.###.#..#..###.#####..#.......
512-byte blocks that still fit: 30
```

<!-- run: ./zig-out/bin/alloctool frag best -->
```console
$ ./zig-out/bin/alloctool frag best
policy best_fit
live blocks 132, live payload 32940 bytes, allocations refused during the churn 0
state: used 132 blocks / 36400 bytes; free 42 blocks / 29136 bytes; largest free block 24208
map, one cell per KiB (# mostly used, . mostly free):
#######.################################........................
512-byte blocks that still fit: 47
```

With the same workload both allocators serve every request during the churn (no refusals), and both hold the same live data. But the memory behind it is arranged differently. First fit: `free 59 blocks`, `largest free block 6944`, and `still fit: 30` more 512-byte blocks. Best fit: `free 42 blocks`, `largest free block 24208`, and `still fit: 47`.

<!-- expect: ./zig-out/bin/alloctool frag first => free 59 blocks -->
<!-- expect: ./zig-out/bin/alloctool frag first => largest free block 6944 -->
<!-- expect: ./zig-out/bin/alloctool frag first => still fit: 30 -->
<!-- expect: ./zig-out/bin/alloctool frag best => free 42 blocks -->
<!-- expect: ./zig-out/bin/alloctool frag best => largest free block 24208 -->
<!-- expect: ./zig-out/bin/alloctool frag best => still fit: 47 -->

The two maps are the real picture (one cell per KiB of the buffer, from the `map` method of the free list): first fit scattered its allocations over the whole buffer, best fit kept them in the first 40 KiB and left the last 24 KiB as one free area. That is what "largest free block 24208" means in a picture. I want to be careful about what this one run proves. It shows that, for this workload, best fit left larger free blocks; it does not show that best fit is "better". It pays for that by scanning the whole free list on every allocation (first fit stops at the first hit), and I did not try other workloads, other size distributions or other occupancies, which could reorder the result. What you should take away is the method: *write the workload, count, and look at the number you care about* (here, how big a request still succeeds).

## 7.5 Arenas

An arena gives up two things to become almost free: it cannot free individual blocks (it can only throw everything away at once), and it does not know what is inside. Allocation is a pointer bump. A typical use is "everything one request needs": parse a request into an arena, build the reply in the same arena, send it, reset. There is no bookkeeping per object and nothing to forget to free. This arena draws *chunks* from a backing allocator, newest first on a linked list, and starts a new chunk when the current one cannot satisfy a request:

<!-- listing: src/arena.zig:42-56 -->
```zig
    fn alloc(ctx: *anyopaque, len: usize, alignment: Alignment, _: usize) ?[*]u8 {
        const self: *Arena = @ptrCast(@alignCast(ctx));
        const a = alignment.toByteUnits();
        if (self.newest) |c| {
            const start = std.mem.alignForward(usize, base(c) + c.end_index, a);
            if (start + len <= base(c) + (c.total - chunk_header)) {
                c.end_index = start + len - base(c);
                return @ptrFromInt(start);
            }
        }
        const c = self.new_chunk(len + a) orelse return null; // worst case the alignment wastes a-1 bytes
        const start = std.mem.alignForward(usize, base(c), a);
        c.end_index = start + len - base(c);
        return @ptrFromInt(start);
    }
```

```text
 backing allocator hands out chunks;      chunk header      bump pointer
 each chunk is [header | payload bytes]
                                        +--------+----------+----+--------------------+
 newest --> chunk 3 (current)           | prev ->|  used    | .. |   still free       |
                                        +--------+----------+----+--------------------+
                                                                  ^ end_index
            chunk 2                     +--------+---------------------------------+
                                        | prev ->|  full (a request did not fit)   |
                                        +--------+---------------------------------+
            chunk 1 (oldest, kept by reset)
 alloc:  align the bump pointer, if it fits in the chunk -> return it, else start a new chunk
 free:   if the block is the LAST allocation, roll the pointer back; otherwise do nothing
 reset:  give every chunk back except the oldest, set its end_index to 0
```

Two details are worth the space. `resize` succeeds in place only for the most recent allocation (the pointer can move without hurting anyone), and shrinking in place is always possible even if the tail is then simply wasted. And `free` of the most recent block rolls the pointer back, which is why a "stack discipline" (allocate, use, free in reverse order) costs nothing. Zig's standard library has `std.heap.ArenaAllocator`, which works the same way; I wrote this one so that you can see all of it, and exercise 5 runs the standard one through the same tests.

## 7.6 Pools and slab-style allocation

When every object has the same size (list nodes, tree nodes, connection records), the general machinery is waste. A **pool** keeps a stack of free slots. `create` pops, `destroy` pushes: two pointer operations, no search, no headers, no fragmentation, because every slot fits every request. The free slots are linked *through themselves*: a free slot's first eight bytes hold the next pointer, so the bookkeeping costs nothing. The pool grows by whole **slabs** (a slab is one block of memory from the backing allocator, cut into slots); that is where the name "slab allocator" comes from:

<!-- listing: src/pool.zig:56-71 -->
```zig
    pub fn create(self: *Pool) Allocator.Error![]u8 {
        if (self.free_list == null) try self.add_slab();
        const slot = self.free_list.?;
        self.free_list = slot.next;
        self.live += 1;
        const bytes: [*]u8 = @ptrCast(slot);
        return bytes[0..self.slot_size];
    }

    pub fn destroy(self: *Pool, slot: []u8) void {
        std.debug.assert(slot.len == self.slot_size);
        @memset(slot[@sizeOf(FreeSlot)..], poison); // anyone reading a destroyed slot sees 0xDD, not stale data
        const f: *FreeSlot = @ptrCast(@alignCast(slot.ptr));
        f.next = self.free_list;
        self.free_list = f;
        self.live -= 1;
```

```text
 a slab: one allocation from the backing allocator
 +--------+--------+--------+--------+--------+--------+--------+
 | slab   | slot 0 | slot 1 | slot 2 | slot 3 | slot 4 | slot 5 |   slot_size = 24 (rounded up for alignment)
 | header |  used  |  FREE  |  used  |  FREE  |  FREE  |  used  |
 +--------+--------+----|---+--------+----|---+----|---+--------+
                         |                |        |
 free_list ---> slot 1 --+---> slot 3 ----+--> slot 4 --> null     LIFO: the slot freed last is handed out first
```

`destroy` fills the rest of the slot with `0xDD` (the `poison` constant). That is cheap, and it turns "reads a destroyed object" from a silent wrong answer into an obvious pattern in the debugger. Notice what the pool does **not** do: it does not check that a pointer given to `destroy` really belongs to it, nor that it is not already free. Exercise 4 adds both checks, and the cost shows in the code.

## 7.7 Size classes: the idea behind real allocators

A pool serves one size, a free list serves any size. Real allocators combine them: round each request up to one of a handful of *size classes* (16, 32, 48, 64 ... bytes), serve each class from its own pool-like structure, and fall back to a general method for large requests. Internal fragmentation is bounded by the class spacing, the common case takes a handful of instructions, and threads can have their own pools.

```text
 request (len, alignment)                       size classes
 len <= 256 and alignment <= 16 ?
   yes -> class = smallest of 16 32 64 128 256 that fits  --->  pool[class].create()      O(1), no header
   no  ->                                                 --->  free list (general case)  search, split, merge
 free and resize must repeat the same decision from (len, alignment): that is why a resize that
 would change the source has to answer "no"
```

The independent challenge at the end of the chapter asks you to build exactly that from the parts you have, and make it pass the same tests.

## 7.8 Allocators and threads

Two threads calling `alloc` at once will corrupt a free list that is not protected: both see the same head block and both hand it out. The simplest correct fix is a lock around every call, which is what `Locked` does:

<!-- listing: src/locked.zig:19-24 -->
```zig
    fn lock(self: *Locked) void {
        while (self.state.cmpxchgWeak(0, 1, .acquire, .monotonic) != null) std.atomic.spinLoopHint();
    }
    fn unlock(self: *Locked) void {
        self.state.store(0, .release);
    }
```

A lock makes the allocator correct and nothing else: all allocations from all threads are now serial. The real answer is to avoid sharing: give each thread its own arena or its own free lists and touch the shared structure rarely. That is what Zig's `std.heap.smp_allocator` does (per-thread caches of size-class slabs); I did not read its source in full, so I will not describe its internals, but the benchmark in section 7.10 runs it next to ours. The test of 7.9 runs four threads against one `Locked` free list and requires that none of them ever sees corrupted data and that the buffer is one free block afterwards.

## 7.9 Testing an allocator

A hand-written test of an allocator passes the cases the author thought of, which are the cases the author handled. The tool that finds the others is a **torture test**: thousands of random operations, with randomly chosen sizes and alignments, and checks after every step. `torture.zig` keeps up to 64 live blocks. Every block is filled with a tag byte unique to it, and these things are checked:

- the pointer is aligned as requested (`error.Misaligned`);
- the block overlaps no other live block (`error.Overlap`);
- when a block is freed (or resized), the bytes that should have survived still hold the tag (`error.Corrupted`); and
- after every step the allocator's own invariant checker (`FreeList.check`) holds: the blocks tile the buffer, every `prev_size` is right, no two free blocks are neighbours, and the free list holds exactly the free blocks.

```text
        +--------------------------- one step, repeated 20,000 times ---------------------------+
        |                                                                                      |
 PRNG --+--> choose: allocate (5/10) | free (3/10) | resize (2/10)   -> random size, random alignment
        |        |                       |                |                                    |
        |        v                       v                |                                    |
        |  aligned? disjoint?     tag intact?        in place? tag intact over min(old,new)?   |
        |  fill with a tag byte   then free                 fill the new bytes                 |
        |        |                       |                |                                    |
        |        +-----------------------+----------------+--> invariant check (the hook)      |
        +--------------------------------------------------------------------------------------+
 end:   verify and free every live block; expect ONE free block as large as the buffer
```

At the end everything is freed and the test demands that the free list is **one** block as large as the buffer: only a correct allocator that coalesces everything can do that.

The first time I ran the torture test it failed, and the allocator was fine. My *test* was wrong: after shrinking a block it checked the tag over the old length, but a shrink hands the tail back to the allocator, which promptly writes a free-block header in it. The test must check only `min(old, new)` bytes. I mention it because it is the usual order of events: the first failures of a new test are bugs in the test, and fixing them is how you learn what the rules of the interface really are.

<!-- run: ./zig-out/bin/alloctool torture first -->
```console
$ ./zig-out/bin/alloctool torture first
torture first_fit none: ok (8232 allocs, 7756 frees, 4012 resizes of which 1597 in place)
```

<!-- run: ./zig-out/bin/alloctool torture best -->
```console
$ ./zig-out/bin/alloctool torture best
torture best_fit none: ok (8026 allocs, 7919 frees, 4055 resizes of which 1400 in place)
```

### The controls: can the test fail?

A test that cannot fail proves nothing. So `FreeList` has a `bug` field that switches on one deliberate fault at a time, and the tests require that each is **rejected**:

| fault | what it does | what rejects it |
|---|---|---|
| `overlap` | forgets to round payloads up to 16 bytes, so neighbours overlap | the invariant check sees a header overwritten by a payload (`BadBlockSize`) |
| `no_coalesce` | `free` never merges neighbours | the invariant check (`UncoalescedNeighbours`) |
| `stale_prev` | a split does not update the next block's `prev_size` | the invariant check (`BadPrevSize`) |

<!-- expect: ./zig-out/bin/alloctool torture first overlap => BadBlockSize -->
<!-- expect: ./zig-out/bin/alloctool torture first no_coalesce => REJECTED (UncoalescedNeighbours) -->
<!-- expect: ./zig-out/bin/alloctool torture first stale_prev => BadPrevSize -->

<!-- run[1]: ./zig-out/bin/alloctool torture first no_coalesce -->
```console
$ ./zig-out/bin/alloctool torture first no_coalesce
torture first_fit no_coalesce: REJECTED (UncoalescedNeighbours)
```

The exit status is 1: `alloctool` exits with status 1 when the allocator is rejected, and the commands in this section are checked for it. The invariant hook is what makes the rejection polite. Without it (`alloctool torture first overlap nohook`) the broken allocator corrupts its own headers, and the harness's own checks, which look only at the data, do not get the chance to complain before the allocator itself runs into a corrupted size and the program is aborted by a safety check (exit status 134, a failed assertion inside Zig's runtime, whose message and stack trace are machine-dependent so I do not pin them). That is a useful reminder of what an allocator bug looks like in the wild: not a clean error, but a crash far from the cause. The invariant checker exists to turn it into a clean error close to the cause.

All the unit tests (the torture test with three seeds and both policies, the three controls, the arena and pool tests, and the four-thread test) run with the toolchain's test runner:

<!-- expect: zig test src/lib.zig 2>&1 => All 13 tests passed. -->
<!-- run: zig test src/lib.zig 2>&1 | tail -1 -->
```console
$ zig test src/lib.zig 2>&1 | tail -1
All 13 tests passed.
```

## 7.10 Benchmarking without fooling yourself

Allocators are easy to benchmark badly. A loop that allocates and frees the same 64 bytes repeatedly measures the best case: the same block comes back every time, in the cache, with no fragmentation. Allocating a batch of 128 blocks and freeing them in a scrambled order makes the free list and the pool do real work. Debug builds measure assertions and bounds checks, not the allocator: `make fast` builds with `-Doptimize=ReleaseFast` into `zig-out-fast/`. One run on this machine (an x86-64 Linux desktop that was not otherwise idle, so treat every number as approximate and **none of them is pinned or checked**):

```text
$ make fast && ./zig-out-fast/bin/alloctool bench
nanoseconds per alloc+free pair, 64-byte blocks, 2000 batches of 128 (one run; machine dependent)
  freelist (first fit)       11
  std smp_allocator           6
  std page_allocator       7208   (one mmap and one munmap per block)
  arena (reset/batch)         1
  pool (64-byte slots)        2
```

Three observations I would defend, and one I would not. The page allocator is a thousand times slower than anything else because every block costs two system calls (in one run `strace -c -f -e trace=mmap,munmap` counted 256,043 `mmap` and 256,043 `munmap` calls for the whole benchmark: 256,000 are the page allocator's, 2,000 batches of 128 blocks, and the rest belong to start-up, the arena and the pool): it is the right *source* of memory for an allocator, never the right allocator. The arena and the pool are an order of magnitude faster than the free list because they do less (no search, no coalescing). Our free list is about twice as slow as the standard library's thread-aware allocator on this test. What I would not claim is a ranking beyond that: the second run on the same machine moved ours from 11 to 13, and a different workload (different sizes, a different free order, many threads) would reorder them.

## 7.11 Milestone: the allocator library

`src/lib.zig` exports four allocators and the test harness: `freelist.FreeList`, `arena.Arena`, `pool.Pool` and `pool.PoolOf(T)`, `locked.Locked`, `torture.run`. Later chapters use them: the process supervisor and the filesystem tool of Part VII take their memory from an arena per request, and the loader of Chapter 8 allocates its tables from a `FreeList` that lives in a buffer it maps itself. When you write your own, the checklist is the one this chapter followed: the interface, the layout diagram, one operation at a time with a dump after each, an invariant checker, a randomized test, controls that fail, a benchmark you distrust.

## 7.12 Guided exercises

Solutions are in [`book_003/exercises/solutions/ch07/`](../../exercises/solutions/ch07/) and `check_ch07.py` re-runs every one.

1. **Read the layout.** From the `layout` listing of section 7.3 answer without running anything new: why does the aligned 10-byte request produce a 48-byte free block in front of it and a block of exactly 32 bytes? Where is the payload, and why can the allocation not simply start at the beginning of the 304-byte hole? Write the arithmetic.
2. **Growing in place.** `resize` may only succeed in place. Predict the four results printed by `ex2-grow.zig` before you run it: growing a block with a free neighbour; growing it further when a used block has appeared behind it; shrinking; growing again afterwards. Then run it and explain each.
3. **The policies.** Run `frag first` and `frag best`. Report free blocks, largest free block, 512-byte blocks that still fit, and explain in two sentences why best fit gathered the free space into bigger blocks in this run. Then name the price best fit pays and where in `do_alloc` you can see it.
4. **Make the pool safe.** Add checks to `Pool.destroy` (without changing the pool's speed in release builds, by putting them in a wrapper): refuse a slot that is already on the free list, and refuse a pointer that is not the start of one of the pool's slots. What does each check cost?
5. **The standard library under the same test.** Run the torture test against `std.heap.page_allocator`, `smp_allocator`, `ArenaAllocator` and `DebugAllocator`. Which of them rejects nothing, and what does `DebugAllocator` do at the end of its life that the others do not?

## 7.13 Independent challenge

Build a **size-class allocator** from the parts of this chapter: requests of up to 256 bytes with alignment at most 16 come from per-class pools (16, 32, 64, 128 and 256-byte slots), everything else from a free list. It must pass the torture test unchanged. The only subtle part is `resize` and `free`: both must pick the same source that `alloc` picked from the information they are given (length and alignment), so a `resize` that would move a block between pools, or from a pool to the free list, has to say `false`. When you are done print how many requests each source served and verify that no pool slot is live at the end.

## 7.14 Documentation exercise

`Allocator.resize` and `Allocator.remap` look alike. Find in `lib/std/mem/Allocator.zig` (the doc comments of the two entries of the table in 7.1) the exact difference, and confirm it by experiment with `std.heap.page_allocator`, which asks the kernel: which of the two can move a block, which can grow past the page, and what does the page allocator do with a request for 100 bytes?

## 7.15 Summary

- An allocator turns the kernel's pages into aligned, disjoint, reusable blocks. Zig passes it explicitly, as `std.mem.Allocator`: four functions, with the length and alignment given to `free`.
- A boundary-tag free list stores a size and the previous block's size in a 16-byte header; splitting and immediate coalescing keep the free space usable; alignment is a front gap that must itself be a legal block.
- First fit and best fit differ in what they leave behind: on one fixed workload, 59 free blocks with the largest 6,944 bytes against 42 free blocks with the largest 24,208.
- Arenas give up individual frees for a pointer bump; pools give up variable sizes for two pointer operations; size classes combine them.
- A lock makes an allocator safe and serial; real thread-aware allocators avoid sharing.
- Trust comes from a randomized torture test with invariant checks, and from controls that prove it can fail. The first failures are often bugs in the test.

## 7.16 What to carry forward

- The `Allocator` interface is how every library in this book gets its memory: you will pass an arena or a fixed buffer to the code of later chapters on purpose.
- A buffer plus a `FreeList` is a heap for places that have no operating system: Chapter 17's bootloader and Chapter 20's embedded program can use it.
- The method (invariants, torture, controls, careful benchmarks) applies to every data structure you will write from here on.
- Chapter 8 loads an executable into memory you map yourself; Chapter 9 looks at the allocator your C library already contains.
