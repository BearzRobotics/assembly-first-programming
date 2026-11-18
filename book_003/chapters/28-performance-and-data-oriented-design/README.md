# Chapter 28 — Performance and Data-Oriented Design

<!-- diagrams: 6 -->

**Prerequisites:** [Book 1, Chapter 16](../../../book_001/chapters/16-data-oriented-design/README.md) (data-oriented design: the idea, in assembly), [Book 1, Chapter 19](../../../book_001/chapters/19-allocators/README.md) (arenas and pools), this book's Chapter 3 (Zig and allocators), Chapter 7 (memory allocators), Chapter 6 (virtual memory: what a page fault costs) and Chapter 27 (failure handling: the habit of testing claims). Zig 0.17.1 on Linux x86-64.

**By the end of this chapter you can:**
- Measure a piece of code so that the number means something: right build mode, warm-up, repetitions, minimum and spread, and a result the compiler cannot throw away.
- Say what the memory hierarchy costs, by measuring it, and design data so that the hot loop touches few cache lines.
- Choose between an array of structs, a struct of arrays (by hand or with `std.MultiArrayList`) and a hot/cold split, with the arithmetic to back the choice.
- Count what an allocator costs in system calls, and what batching saves.
- Profile a program without `perf` using a signal-driven sampler, and reason from a profile (Amdahl's law) about what is worth fixing.

## 28.1 Performance is a measurement problem

Programmers' guesses about speed are right often enough to be dangerous and wrong often enough to be expensive. The hardware has more moving parts than any one person keeps in their head: caches, prefetchers, branch predictors, the kernel's page cache, the system-call boundary. The only reliable way to know is to measure, and the only reliable way to measure is to distrust the first number.

This chapter builds one tool, **`perflab`**, and uses it to answer concrete questions about the machine this book was written on. Everything that depends on the machine, a time or a latency, is labelled *one run* and is not checked by the tests; what the tests check are facts that do not depend on the machine (sizes, counts of system calls) and *ratios with generous margins* (a struct of arrays is at least 1.5 times faster; a pointer chase over 256 MiB costs at least twice as much per load as one over 4 KiB). The machine: an AMD Ryzen 5 7600X (6 cores, 32 KiB L1 data cache and 1 MiB L2 per core, 32 MiB of L3 shared, as `lscpu` reported), busy with other work while I measured (load average between 12 and 20). Your numbers will differ. The *shape* of the results should not.

The rules the tool follows, and which you should follow in your own measurements:

1. **Measure a build you would ship.** `perflab` is built with `ReleaseFast`; §28.2 shows what a Debug build measures instead.
2. **Warm up, then repeat**, and report the minimum, the median and the maximum. Noise only ever adds time, so the minimum is the best estimate of the cost; the maximum over the minimum tells you how much to trust it.
3. **Make sure the work happened.** A compiler may delete code whose result is unused.
4. **Compare ratios on the same machine in the same run**, not absolute times from different days.
5. **Say what you did not measure.** Section 28.9 lists mine.

## 28.2 Measuring honestly

The harness is small enough to read in full:

<!-- listing: src/bench.zig:27-47 -->
```zig
pub fn measure(reps: usize, ctx: anytype, comptime f: anytype) Stats {
    std.debug.assert(reps >= 1 and reps <= max_reps);
    f(ctx);
    var t: [max_reps]u64 = undefined;
    for (0..reps) |i| {
        const t0 = nowNs();
        f(ctx);
        t[i] = nowNs() - t0;
    }
    return summarize(t[0..reps]);
}

pub fn summarize(times: []u64) Stats {
    std.mem.sort(u64, times, {}, std.sort.asc(u64));
    return .{ .min = times[0], .median = times[times.len / 2], .max = times[times.len - 1], .reps = times.len };
}

/// Ratio of two minimums: how many times faster `b` is than `a` (greater than 1 means b is faster).
pub fn ratio(a: Stats, b: Stats) f64 {
    return @as(f64, @floatFromInt(a.min)) / @as(f64, @floatFromInt(@max(b.min, 1)));
}
```

`measure` calls the function once to warm up (page faults, instruction cache, lazy binding), then `reps` times with a clock read before and after. `summarize` sorts the times and takes the extremes and the middle; `ratio(a, b)` compares two minimums. The clock is `CLOCK_MONOTONIC`: it does not jump when somebody sets the time, which `CLOCK_REALTIME` can (the documentation exercise reads `man 2 clock_gettime` for the details).

First, what can the clock do?

<!-- run: ./zig-out/bin/perflab clock | sed -n '1p;3p' -->
```console
$ ./zig-out/bin/perflab clock | sed -n '1p;3p'
CLOCK_MONOTONIC resolution: 0 s 1 ns
... so a measurement under one microsecond is mostly the clock: true
```

The resolution is 1 ns, but two clock reads back to back still differ by several nanoseconds: the call is not free. Anything you time that takes less than about a microsecond is mostly the clock. For short operations time a loop of many and divide.

Second, the trap. `clocklab.zig` times a loop of 20 million xorshift steps twice: once keeping the result, once throwing it away:

<!-- listing: src/clocklab.zig:22-28 -->
```zig
fn discard(w: Work) void {
    _ = xorshiftLoop(w.n); // the result is not used: an optimising compiler may delete the whole loop
}

fn keep(w: Work) void {
    std.mem.doNotOptimizeAway(xorshiftLoop(w.n));
}
```

```text
xorshift x 20M, result kept:      min 22 ms, median 22 ms, max 22 ms (one run)
xorshift x 20M, result discarded: min 10 ns (one run)
```

(One run, not checked.) The numbers come out as "kept: about twenty milliseconds, discarded: a few nanoseconds". The optimiser saw that nothing used the result of `xorshiftLoop` and removed the whole loop, so the "benchmark" timed an empty function. `std.mem.doNotOptimizeAway` is the tell-the-compiler-it-matters call: it makes a value count as used. The program prints whether the compiler removed the loop (the line ends "i.e. the compiler removed it: true"), and that line is pinned:

<!-- expect: ./zig-out/bin/perflab clock | grep removed => i.e. the compiler removed it: true -->

Third, the same program in a **Debug** build. `perflab_debug` is the same source built without optimisation, and its answer to the same question is different:

<!-- run: ./zig-out/bin/perflab_debug clock | grep removed -->
```console
$ ./zig-out/bin/perflab_debug clock | grep removed
the discarded loop was at least 50x faster, i.e. the compiler removed it: false
```

In Debug the loop is not removed, which is why one tends to see Debug benchmarks that "work" and release benchmarks that do not. But a Debug build is not a slow version of the same program: it is a different program, with safety checks and without inlining. The xorshift loop is a chain of dependent shifts and exclusive-ors, limited by latency and not by instruction count, so Debug was no slower on it (23 ms against 22 ms in my runs). A sort, which calls its comparison function millions of times, is another matter. `debugcost.py` builds nothing: it runs both executables and compares:

<!-- run: python3 -I debugcost.py -->
```console
$ python3 -I debugcost.py
built as fast and as debug
Debug is at least 3x slower than ReleaseFast on the sort: True
```

(In my run the sort of 200,000 integers took about 9.5 ms in `ReleaseFast` and about 82 ms in Debug: nearly nine times. Only the "at least 3x" is checked.) The lesson is to benchmark the build you ship, and to be suspicious of a result that does not change between modes: it may mean the code is bound by something other than instructions.

The last line of the lab prints the spread of the kept runs, the maximum over the minimum. On a quiet machine it is close to 1; on a loaded one it can be several. A benchmark whose spread is large has not told you anything yet.

## 28.3 What the machine is: the memory hierarchy, measured

A processor core executes an instruction in a fraction of a nanosecond; fetching a byte from main memory takes around a hundred times as long. Everything between is a cache: small, fast memory that holds recently used data in fixed-size **cache lines** (64 bytes on this machine: `getconf LEVEL1_DCACHE_LINESIZE` prints it). The hierarchy, with this machine's sizes:

```text
   +--------+     +-----------+     +-----------+     +-----------+     +-------------+
   |  core  | --> | L1d 32 KiB| --> | L2  1 MiB | --> | L3 32 MiB | --> |    DRAM     |
   |        |     | ~1 ns     |     | a few ns  |     | ~10 ns    |     | ~100 ns     |
   +--------+     +-----------+     +-----------+     +-----------+     +-------------+
                  per core          per core          shared            gigabytes
   data moves between levels in 64-byte lines: reading one byte brings in its whole line
```

To see it, `perflab cache` follows a **random cycle**: a table of `u32` indices in which every slot holds the index of the next slot to visit, arranged by Sattolo's algorithm so that one cycle passes through every slot:

<!-- listing: src/cachelab.zig:8-21 -->
```zig
pub fn makeCycle(next: []u32, rng: std.Random) void {
    for (next, 0..) |*v, i| v.* = @intCast(i);
    var i: usize = next.len - 1;
    while (i > 0) : (i -= 1) {
        const j = rng.uintLessThan(usize, i); // j < i: never swap an element with itself, which is what makes it ONE cycle
        std.mem.swap(u32, &next[i], &next[j]);
    }
}

fn chase(next: []const u32, steps: usize) u32 {
    var i: u32 = 0;
    for (0..steps) |_| i = next[i];
    return i;
}
```

Each load needs the result of the previous one, so nothing can be overlapped or prefetched: the time per step is the *latency* of whichever level the table fits in. The table grows from 4 KiB to 256 MiB:

```text
table size   ns per dependent load (min of 5, one run)
      4 KiB     0.94         fits in L1
     16 KiB     0.93
     64 KiB     2.16         spills into L2
    256 KiB     2.95
   1024 KiB     6.63         fills L2
   4096 KiB    10.51         in L3
  16384 KiB    32.95
  65536 KiB    89.47         bigger than L3: main memory
 262144 KiB   102.19
```

(This block is from one run on the machine described above and is not checked by the tests. The program's own conclusions are checked:)

<!-- run: ./zig-out/bin/perflab cache | tail -3 | sed 's/[0-9][0-9]* ms/N ms/g' -->
```console
$ ./zig-out/bin/perflab cache | tail -3 | sed 's/[0-9][0-9]* ms/N ms/g'
the largest table costs at least 2x more per load than the smallest: true
64 MiB table: dependent random loads N ms, sequential reads N ms (one run)
64 MiB table: random access is at least 3x slower than sequential: true
```

The steps in the table line up with the cache sizes: flat until 32 KiB, a jump past it, another past 1 MiB, another past 32 MiB. The ratio between the first and last rows is about a hundred. The last line of the lab reads the same 64 MiB table *in order* instead of at random: it is hundreds of times faster in my run (about 1 ms against 880 ms for the same number of reads), because consecutive addresses arrive in the same cache line and the hardware prefetcher sees the pattern and fetches ahead. The pinned part is the comparison, "random access at least 3x slower than sequential": true.

```text
   one 64-byte cache line, read to use ONE field:

   AoS: | x y z vx vy vz m id flags gen name............ |   1 line per particle, 4 of 64 bytes used
   SoA: | x0 x1 x2 x3 x4 x5 x6 x7 x8 x9 x10 x11 x12 x13 x14 x15 |   16 particles per line, 64 of 64 used
```

Two consequences for design:

- **What matters is how many cache lines you touch, not how many bytes you use.** Touching one byte of a 64-byte structure costs the whole line.
- **Sequential beats random** by a factor that dwarfs most other optimisations. A linked list and a contiguous array do the same job and differ by this factor for large data: it is why the data structures of Book 1 (Chapters 15 to 20) were built on arrays.

## 28.4 Data-oriented design: choosing the layout

[Book 1, Chapter 16](../../../book_001/chapters/16-data-oriented-design/README.md) introduced the idea in assembly: store the data a loop reads together, not the data an *object* owns together. Zig makes the choice a matter of declarations. Here is the particle of `layout.zig`, 64 bytes by construction:

<!-- listing: src/layout.zig:9-21 -->
```zig
pub const Particle = struct {
    x: f32,
    y: f32,
    z: f32,
    vx: f32,
    vy: f32,
    vz: f32,
    mass: f32,
    id: u32,
    flags: u32,
    generation: u32,
    name: [24]u8,
};
```

and its hot part, the six fields a position update reads and writes:

<!-- listing: src/layout.zig:24-24 -->
```zig
pub const Hot = struct { x: f32, y: f32, z: f32, vx: f32, vy: f32, vz: f32 };
```

Three layouts of the same million particles:

```text
   array of structs (AoS)           struct of arrays (SoA)               hot/cold split
   +--------------------------+     x:  [x0 x1 x2 x3 ...]               hot:  [x y z vx vy vz | x y z vx vy vz | ...]
   | x y z vx vy vz m id ...  |     y:  [y0 y1 y2 y3 ...]               cold: [m id flags generation name | ...]
   +--------------------------+     z:  [z0 z1 z2 z3 ...]
   | x y z vx vy vz m id ...  |     ...                                 24 bytes per particle in the hot array
   +--------------------------+     one array per field                 the cold fields cost nothing in the loop
   64 bytes per particle            4 bytes per particle per field
```

The facts that do not depend on the machine, printed by the lab and pinned:

<!-- run: ./zig-out/bin/perflab layout 2000000 | sed -n 1,4p -->
```console
$ ./zig-out/bin/perflab layout 2000000 | sed -n 1,4p
n = 2000000 particles
@sizeOf(Particle) = 64 bytes, @sizeOf(Hot) = 24 bytes, MultiArrayList bytes per element = 4
summing one f32 field: array of structs streams 128000000 bytes = 2000000 cache lines; struct of arrays streams 8000000 bytes = 125000 cache lines
updating position from velocity: AoS streams 128000000 bytes, hot/cold split 48000000 bytes, struct of arrays 48000000 bytes (6 streams)
```

Summing one field of two million particles reads 2,000,000 cache lines in the array-of-structs layout (every particle is a line) and 125,000 in the struct-of-arrays layout (sixteen floats to a line): sixteen times fewer. A position update reads and writes six fields: 128 MB streamed for the whole particles against 48 MB for the hot array. Now the times:

<!-- run: ./zig-out/bin/perflab layout 2000000 | sed -n 5,9p | sed 's/[0-9][0-9]* us/N us/g' -->
```console
$ ./zig-out/bin/perflab layout 2000000 | sed -n 5,9p | sed 's/[0-9][0-9]* us/N us/g'
sum of x:      AoS N us, SoA N us, MultiArrayList N us (min of 7, one run)
sum of x: SoA is at least 1.5x faster than AoS: true
sum of x: MultiArrayList within 2x of the hand-written SoA: true
position update: AoS N us, hot/cold N us, SoA N us (min of 7, one run)
position update: the hot/cold split is at least 1.5x faster than AoS: true
```

(In the run the numbers were: sum of `x`, 2.7 ms for the array of structs and 1.1 ms for either struct-of-arrays; position update 4.8 ms against 1.7 ms. Not checked. The comparisons are.) `std.MultiArrayList(Particle)` gives the struct-of-arrays layout from the struct declaration, with `list.items(.x)` returning the slice of one field, and it matches the hand-written version: no reason to write the arrays by hand unless you need control over allocation.

**The layout does not always matter**, and this is the part people leave out. I ran the same lab at four sizes (one run each, array of structs against struct of arrays, summing `x`):

```text
   particles      AoS data      AoS     SoA
        20,000       1.2 MB     11 us   11 us      everything fits in cache: no difference
       250,000        16 MB    138 us  137 us      fits in the 32 MiB L3: no difference
     1,000,000        64 MB   1000 us  550 us      larger than L3: SoA is 1.8x faster
     2,000,000       128 MB   2684 us 1104 us      SoA is 2.4x faster
```

While the working set sits in cache, the processor gets every line for almost nothing and the unused fields cost nothing visible. Once it spills, memory bandwidth is the limit and the bytes you do not need are paid for. **Design for the data sizes you will really have, and measure at those sizes.** A layout change that gains nothing at the test size may gain a factor of two in production, and one that gains a factor of two in a benchmark that fits in L1 may gain nothing in production.

A note on *when not to split*: if the loop uses all the fields of each element, the array of structs is as good as the arrays (one stream instead of several) and keeps related data together. Split by *access pattern*: fields used in the same loops stay together, fields used rarely (the 24-byte `name`) go cold. The exercises try both.

## 28.5 What allocation costs

Every allocator ends in the kernel: memory comes from the operating system in pages through `mmap` or `brk` (Chapter 6, Chapter 7). A call into the kernel costs far more than most of what a program does in the same time, so how an allocator asks the kernel matters more than how fast its own bookkeeping is. `perflab alloc NAME` allocates 1,000 objects of 64 bytes with a chosen allocator between two marker lines written to standard error; `memcalls.sh` runs it under `strace` and counts the memory calls between the markers:

<!-- listing: src/alloclab.zig:11-13 -->
```zig
fn work(a: std.mem.Allocator, keep: *[1000][]u8) !void {
    for (keep) |*slot| slot.* = try a.alloc(u8, 64);
}
```

<!-- run: ./memcalls.sh page -->
```console
$ ./memcalls.sh page
page   between the markers: 1000 mmap, 0 munmap, 0 brk, 0 mremap
```
<!-- run: ./memcalls.sh arena -->
```console
$ ./memcalls.sh arena
arena  between the markers: 5 mmap, 0 munmap, 0 brk, 0 mremap
```
<!-- run: ./memcalls.sh fixed -->
```console
$ ./memcalls.sh fixed
fixed  between the markers: 0 mmap, 0 munmap, 0 brk, 0 mremap
```
```text
smp    between the markers: 1 mmap, 1 munmap, 0 brk, 0 mremap
debug  between the markers: 1 mmap, 1 munmap, 0 brk, 0 mremap
```

(The last two are from my runs in a terminal and are **not checked**: when the same script ran under the chapter's test harness, the `smp` allocator showed no memory calls at all between the markers, and I did not find out why. The first three lines are identical every time.)

- `std.heap.page_allocator` is a thin wrapper over `mmap`: one call, and one page, **per allocation**. A thousand 64-byte objects took a thousand system calls and used a thousand pages. It is the right allocator for large blocks and the wrong one for small ones.
- An `ArenaAllocator` on top of it asks the kernel for large chunks, here five, and hands out slices of them; freeing the lot is one operation. Five calls for a thousand objects.
- A `FixedBufferAllocator` over a buffer you already own makes no system calls at all.
- `std.heap.smp_allocator` and `std.heap.DebugAllocator` each made one `mmap` and one `munmap` in my terminal runs: they obtain memory in large blocks and carve small objects out of them. I did not investigate why each also made one `munmap`, nor the difference between my runs and the test harness's.

The pattern is general: **batch your requests to the kernel**. The same thought applies to the other half of what a program asks of the kernel, which is I/O.

<!-- expect: ./memcalls.sh page => 1000 mmap -->

## 28.6 Batching system calls

A `write` is a system call: a switch into the kernel and back, with the arguments checked, whatever the number of bytes. `perflab batch` writes 100,000 lines of 10 bytes to `/dev/null` (so no storage is involved, just the cost of the call) four ways, and `writecalls.sh` counts the `write` calls with `strace`:

<!-- listing: src/batchlab.zig:34-48 -->
```zig
fn doBuffered(fd: i32, comptime size: usize) void {
    var buf: [size]u8 = undefined;
    var used: usize = 0;
    var l: [line_len]u8 = undefined;
    for (0..lines) |i| {
        fill(&l, i);
        if (used + line_len > size) {
            writeFd(fd, buf[0..used]);
            used = 0;
        }
        @memcpy(buf[used..][0..line_len], &l);
        used += line_len;
    }
    writeFd(fd, buf[0..used]);
}
```

<!-- run: ./writecalls.sh unbuffered -->
```console
$ ./writecalls.sh unbuffered
unbuffered: 100000 write calls for 100000 lines
```
<!-- run: ./writecalls.sh buf4k -->
```console
$ ./writecalls.sh buf4k
buf4k: 245 write calls for 100000 lines
```
<!-- run: ./writecalls.sh buf64k -->
```console
$ ./writecalls.sh buf64k
buf64k: 16 write calls for 100000 lines
```
<!-- run: ./writecalls.sh writev -->
```console
$ ./writecalls.sh writev
writev: 98 write calls for 100000 lines
```

The count for a buffer of `size` bytes holding lines of 10 bytes is `ceil(100000 / (size / 10))`: 4,096 bytes hold 409 lines, so 245 calls (the last one is short); 65,536 bytes hold 6,553, so 16. The fourth way, `writev`, hands the kernel an array of up to 1,024 separate buffers in one call: 98 calls, without copying the lines into a contiguous buffer first.

```text
   unbuffered:   line line line line ...  --> write() --> write() --> write() ...   (100,000 calls)
                   |    |    |
                   v    v    v
   buffered:     +------------------------------+
                 | line line line ... (4096 B)  | --> one write()                   (245 calls)
                 +------------------------------+
   writev:       iov[0] iov[1] ... iov[1023]    --> one writev(), no copy           (98 calls)
```

Time, from one run:

```text
unbuffered  29853 us      one write per line
buf4k        1019 us      one write per 409 lines
buf64k        982 us
writev        954 us
```

(Not checked; the checked line is "one write per line is at least 3x slower than a 4 KiB buffer": true, and it was thirty times slower.) Notice the *shape*: a 400-fold reduction in calls (100,000 to 245) bought a thirty-fold speed-up, and the next 15-fold reduction (245 to 16) bought almost nothing, because by then the cost of formatting the lines, not of calling the kernel, dominates. **Batching has diminishing returns**: find the knee, and stop there. The same reasoning is why Zig's `std.Io.Writer` takes a buffer, and why the programs of this book flush once at the end.

Batching costs latency: a line sits in the buffer until the buffer fills or you flush. Chapter 27 met the other price: data in your own buffer is lost if the process is killed. Performance and reliability pull in opposite directions here; choose per use.

## 28.7 Profiling without `perf`

When a program is slow and you do not know where, a **profile** tells you where the time goes. The standard Linux tool is `perf`, and `perf` is built on the system call `perf_event_open`, which on many machines is restricted for ordinary users by `/proc/sys/kernel/perf_event_paranoid`. Ask this one:

<!-- run: ./zig-out/bin/perflab perf -->
```console
$ ./zig-out/bin/perflab perf
perf_event_paranoid = 4
perf_event_open(instructions): ACCES: the counters are not available to this user
```

(That output is from this machine and depends on the machine, so it is not checked; the program handles both outcomes, and on a machine where the counters are allowed, it prints the instructions retired by a loop. Here the value is 4 and the call fails with `ACCES`; `man 2 perf_event_open` describes the levels it knows (2, the default since Linux 4.6, allows user-space measurements) and I did not look up what level 4 is meant to forbid beyond what the failing call shows.) I could not use `perf` or the hardware counters, so this chapter does not report instructions per cycle or cache-miss counts. Everything above was inferred from time and from system-call counts.

What we *can* do without privileges is **sampling by signal**. The kernel can interrupt a process every millisecond of *CPU time* it consumes (`setitimer(ITIMER_PROF)`, delivering `SIGPROF`); the signal handler is passed a copy of the registers at the moment of the interruption, and the saved instruction pointer says which function was running. A thousand such samples is a histogram of where the time goes.

<!-- listing: src/hotlab.zig:15-29 -->
```zig
const UContext = extern struct {
    flags: u64,
    link: ?*anyopaque,
    stack: linux.stack_t,
    gregs: [23]u64,
};
const REG_RIP = 16;

fn onProf(_: linux.SIG, _: *const linux.siginfo_t, ctx: ?*anyopaque) callconv(.c) void {
    const uc: *const UContext = @ptrCast(@alignCast(ctx.?));
    if (n_samples < max_samples) {
        samples[n_samples] = uc.gregs[REG_RIP];
        n_samples += 1;
    }
}
```

```text
   program runs ......  every 1 ms of CPU time:  kernel sends SIGPROF
        |                                              |
        |    +-------------------------------------+   |
        +--> | handler: save RIP from the ucontext | <-+
             +-------------------------------------+
   at the end: print all saved addresses  -->  nm -n  -->  name = function with the greatest start <= address
```

The registers sit in the `ucontext` the kernel pushes before calling the handler. I did not find a public definition of that structure for x86-64 Linux in the 0.17.1 standard library (`std.debug.cpu_context` has a private one), so the program declares the leading part of it itself (flags, link, stack, then the 23 general registers, `REG_RIP` being number 16): this is the one place the lab depends on the architecture, and it is why the lab is x86-64 only. The test is that the answer is *right*: the workload has three functions that run 90, 9 and 1 units of the same loop, and the samples have to say so.

<!-- listing: src/hotlab.zig:43-51 -->
```zig
noinline fn heavy(n: u64) u64 {
    return spin(n * 90, 1);
}
noinline fn medium(n: u64) u64 {
    return spin(n * 9, 2);
}
noinline fn light(n: u64) u64 {
    return spin(n, 3);
}
```

`perflab hot` prints the sampled addresses and `sampleprof.py` names them with `nm`: each address belongs to the function with the greatest start address not above it.

```text
469 samples (one per millisecond of CPU time)
  hotlab.heavy    90.0%
  hotlab.medium    9.0%
  hotlab.light     1.1%
```

(One run; the percentages are not checked. Their agreement with the 90 : 9 : 1 split of the work is the evidence that the method works; the checked lines are below.)

<!-- run: python3 -I sampleprof.py | tail -3 -->
```console
$ python3 -I sampleprof.py | tail -3
the function that was given 90% of the work got the most samples: True
... and at least 70% of them: True
the 1% function got fewer than 5% of them: True
```

The sampler has limits worth knowing. It sees *CPU time*, not waiting: a program that is slow because it waits for the disk or the network shows few samples. It samples at a fixed period, so a function shorter than a millisecond is invisible unless it runs often. It reads the instruction pointer only, not the call stack: it says `heavy` is hot, not *who called* `heavy`. A real profiler walks the stack. And the signal itself perturbs the program slightly.

**From a profile to a decision.** Suppose the profile says `heavy` takes 90% of the time and you can make it twice as fast. The program as a whole gets faster by Amdahl's law: the speed-up is `1 / ((1 - p) + p / s)` for a fraction `p` made `s` times faster:

<!-- expect: python3 -c "print(round(1/(0.1+0.9/2),2))" => 1.82 -->

```text
   before:  | heavy 90 ................................ | rest 10 |   = 100
   after:   | heavy 45 ................ | rest 10 |                    =  55     100 / 55 = 1.82
```

1.82 times, not 2. If instead you spend a week making the 1% function ten times faster you gain `1 / (0.99 + 0.01/10)` = 1.009 times: nine tenths of one percent. **The profile tells you where not to spend your time.** The usual cycle: measure, find the largest share, change one thing, measure again, and stop when the next gain is not worth its complexity.

## 28.8 The milestone: `perflab`

`perflab` is the command that ran every block above:

```text
perflab clock | layout [N] | cache | alloc NAME | batch [MODE] | hot | perf
```

with the helper scripts `memcalls.sh`, `writecalls.sh`, `sampleprof.py` and `debugcost.py`. It is deliberately small and honest about what it measures. Use it as a template: copy `bench.zig` into your own project, put your function behind `measure`, and print minimum, median, maximum and ratio.

## 28.9 Exercises

Solutions are in `book_003/exercises/solutions/ch28/` (listed in [the solutions index](../../exercises/solutions/README.md)); `check_ch28.py` runs them. Try them first.

**Guided exercises**

1. **Benchmark a sort honestly.** Sort 200,000 random `u32` with `std.mem.sort`, restoring the unsorted input before every repetition. Report minimum, median and maximum, subtract the cost of the copy, and check that the result is sorted. (`ex1_bench.zig`)
2. **Array of structs against struct of arrays.** A record has an `id`, three `f64` fields and a 16-byte tag. Compute `@sizeOf`, the bytes and cache lines needed to sum one field in each layout for four million records, then measure. (`ex2_layout.zig`) *Hint:* when I first wrote this exercise with one million records, the struct of arrays was not at least 1.5 times faster on this machine. Why? (Section 28.4.)
3. **Split the cold data.** An entity has 16 bytes the loop reads and 240 it never does. Split it and measure. (`ex3_hotcold.zig`)
4. **Count allocation calls.** Allocate 10,000 objects of 16 bytes with `page_allocator`, an arena and a fixed buffer, and count the memory system calls with `strace`. (`ex4_arena.zig`)
5. **Find the knee.** Write 100,000 lines through a buffer of 1, 10, 100, 1,000, 4,096 and 65,536 bytes. Derive the formula for the number of `write` calls and check it against `strace`. (`ex5_batch.zig`)
6. **Name the bottleneck.** A program runs three stages; one dominates. Use a sampler like the one of §28.7 to find which. (`ex6_mystery.zig`)

**Independent challenge: make it 3 times faster.** `challenge_slow.zig` counts word frequencies in a text file and prints the five most frequent words. It is correct, and it makes one allocation per word and searches a list linearly. Make it at least three times faster without changing its output, measuring before and after. (`challenge_fast.zig`)

**Documentation exercise.** Read `man 2 clock_gettime`. Which clock should an interval measurement use, what does `CLOCK_REALTIME` allow that the others do not, and what resolution does the system report? Check each answer with a program. (`doc-answers.md`, `doc_clock.zig`)

## 28.10 What to carry forward

- A benchmark is an experiment. Right build mode, warm-up, repetitions, minimum and spread, a result that cannot be optimised away, and ratios on the same machine.
- A cache line is 64 bytes. Count lines touched. Sequential access is a different regime from random access, by a factor of a hundred here.
- Layout matters when the data does not fit in cache. Measure at the sizes you will have. Split by access pattern: hot together, cold apart.
- Allocators end in the kernel: ask it for few, large blocks. Arenas make that cheap.
- Batch system calls and find the knee of the curve, where the next reduction stops paying.
- Profile before optimising. A sampler built on `SIGPROF` needs no privilege and answers the question "where does the time go". Amdahl's law says what the answer is worth.

What I did not do: read hardware counters (`perf` and `perf_event_open` were refused here), measure branch prediction, vectorisation or multi-threaded scaling (false sharing, lock contention, memory ordering: the thread pool of Chapter 5 is where those start), study huge pages or NUMA, measure a storage device, or compare machines. The ratios in this chapter are one machine's; the method is portable. **Part VII** turns to the capstone projects.
