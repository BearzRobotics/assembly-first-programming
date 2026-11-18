# Chapter 36 — Project 6: A Reusable Systems Component

<!-- diagrams: 5 -->

**Prerequisites:** [Chapter 3, Zig for Systems Programming](../03-zig-for-systems-programming/README.md) (the build system and the C-ABI section), [Chapter 7, Memory Allocators](../07-memory-allocators/README.md), [Chapter 9, Dynamic Linking and Runtime Behavior](../09-dynamic-linking-and-runtime/README.md) (sonames and symbol versions), [Book 1, Chapter 18](../../../book_001/chapters/18-trees-and-heaps/README.md) (the binary heap) and [Book 1, Chapter 19](../../../book_001/chapters/19-allocators/README.md) (generational handles). Chapters 23 (system libraries, APIs and ABIs) and 30 (documentation and maintenance) of this book are being written alongside; this project teaches what it uses and does not depend on them.

**By the end of this project you will have:**
- A **library** that other people's programs can use: a Zig module, and a C library (static and shared) with a header, built from one source by Zig's build system.
- A **public interface** whose design you can defend: who owns the memory, how errors are reported, what a handle is, what is promised to stay the same.
- An **acceptance test** that any implementation of the C interface can face (a driver program plus a model of the specification), **controls** (libraries with one fault each that the test must reject), and **compatibility checks** (the exported symbols, the soname, the layout of the types, a program built against an old version running against a new library).
- **Documentation** that says what the library promises and what it does not, and a **package** another project can depend on.

This is the last capstone, and the one where the machine matters least and the interface matters most. Earlier projects were judged by what they *did*; a library is judged by what other people can safely *assume* about it for years. **Work through the brief and the milestones first and write your own; the reference implementation (section 36.7) is for comparison.**

> **How this chapter was checked.** Zig 0.17.1, gcc 15.2.0; every output is real and pinned by the prose test. Tested on x86-64 Linux only. Not tested: other architectures, other C compilers or C++, a Windows or macOS build of the library, threads (the library is documented as not thread-safe, and not tested for it), a package fetched by URL and hash (the consumer uses a path dependency).

## 36.1 The brief

Build a **reusable systems component**. This chapter uses a concrete one, **`ztimer`**: a set of one-shot timers, like the timeout machinery inside an event loop, a supervisor ([Chapter 15](../15-services-and-process-supervision/README.md)) or a network server ([Chapter 13](../13-networking/README.md)). Timers are added with a deadline and a pointer the caller wants back; they can be cancelled; the earliest due one is taken out when asked. (You may choose another component of your own, if it has the same ingredients: some state, an interface other code depends on, failure modes, memory that somebody owns. The checks of this chapter apply to any such choice.)

The project covers eight things, which the rubric lists again in section 36.6:

1. **Public API design:** a small set of functions that cannot be used badly by accident.
2. **ABI decisions:** what crosses the boundary (integers, a two-field handle, an opaque pointer), and what never does.
3. **Memory ownership:** the library **never allocates**. The caller lends a buffer.
4. **Error handling:** negative codes, one function that describes them, no hidden global state (no `errno`).
5. **Testing:** unit tests of the core, a model-based acceptance test of the interface, controls.
6. **Documentation:** the header is the contract.
7. **Packaging:** a Zig module for Zig projects; a static and a shared library plus a header for everyone else.
8. **Compatibility:** a versioning rule, enforced by tools, not by good intentions.

No C in the library: it is Zig, with a C interface on top (the C ABI is the reason, and the only reason, for the `callconv(.c)` and `extern` in the code). C appears in the *consumers* and in the test driver, because a C program is how to prove that the interface is a C interface. No assembly.

## 36.2 The specification

### The behaviour

* A **set** has a fixed **capacity** chosen when it is created. It holds up to that many timers.
* `add(deadline, user)` puts a timer in the set. The deadline is a number of nanoseconds; **the library has no clock**: the caller says what time it is (it may be real time, or a counter in a test). `user` is a pointer the library stores and gives back, and never looks at.
* `pop_expired(now)` removes and returns **the earliest timer whose deadline is at or before `now`**, or says that none is due. To collect everything due, call it in a loop.
* **Order:** earliest deadline first; **equal deadlines in the order they were added**.
* `cancel(handle)` removes a timer. A **handle** names a *slot* and the *generation* of that slot; when a timer fires or is cancelled its slot's generation changes. A handle kept too long is **stale**: cancelling with it returns an error, even if the slot has been reused for another timer. The all-zero handle is never valid.
* `next_deadline` says when the earliest timer is due (so an event loop knows how long to sleep).

### The C interface

The whole interface is the nine functions of `lib/include/ztimer.h` (the file is the contract; the table is a summary):

| function | what it does | failure |
|---|---|---|
| `ztimer_abi_version()` | `(major << 16) \| minor` of the library you linked | |
| `ztimer_memory_size(capacity)` | bytes of memory a set of that capacity needs | |
| `ztimer_init(mem, len, capacity)` | lays a set out in the caller's memory | `NULL` |
| `ztimer_add(t, deadline, user, &handle)` | adds a timer (the handle pointer may be `NULL`) | `ZTIMER_ERR_FULL` |
| `ztimer_cancel(t, handle)` | cancels a timer | `ZTIMER_ERR_STALE` |
| `ztimer_next_deadline(t, &deadline)` | the earliest deadline | `ZTIMER_ERR_EMPTY` |
| `ztimer_pop_expired(t, now, &user, &handle)` | takes out the earliest due timer | `ZTIMER_ERR_EMPTY` |
| `ztimer_count(t)` | how many timers wait | |
| `ztimer_strerror(code)` | a sentence for an error code | |

Codes are `0` for success and `-1` full, `-2` bad argument, `-3` stale, `-4` empty.

### The promises of "1.x"

Within version 1 of the ABI: the **names**, the **argument types**, the **error codes** and the **layout of `ztimer_handle`** (8 bytes, two 32-bit fields, in that order) do not change. New functions may be added, and then the minor number grows. A program built against 1.0 must run unchanged against every 1.y. **Behaviour** is part of the promise too: what each function returns in each case is in the header, and changing it is a break even when the compiler cannot see it.

```text
        Zig programs                              C programs (or anything with a C FFI)
   +------------------------+              +-----------------------------------------+
   | @import("ztimer")      |              | #include <ztimer.h>        -lztimer     |
   +-----------+------------+              +--------------------+--------------------+
               |  typed errors, slices                          |  integers, a handle, an opaque pointer
               v                                                v
   +--------------------------------------------------------------------------------+
   | src/root.zig         src/capi.zig   (export fn ztimer_*; callconv(.c))          |
   |                      checks what C can get wrong (NULL, misalignment) and      |
   |                      turns each Zig error into a number                        |
   +----------------------------------------+---------------------------------------+
                                            v
   +--------------------------------------------------------------------------------+
   | src/ztimer.zig:  Timers { slots, heap, ... }: the whole implementation          |
   | no allocator, no clock, no I/O, no global state                                 |
   +--------------------------------------------------------------------------------+
   built into:  libztimer.a    libztimer.so.1.0.0  (soname libztimer.so.1, symbols @ ZTIMER_1.0)
```

## 36.3 Milestones

| | adds | taught in |
|---|---|---|
| M1 | the core as a Zig type, with unit tests | Book 1 Chapters 18, 19 (heap, generational handles) |
| M2 | the memory layout in a caller's buffer; `memory_size`, `init` | [Chapter 7](../07-memory-allocators/README.md) |
| M3 | the C interface and the header; the first C program that uses it | [Chapter 3](../03-zig-for-systems-programming/README.md) |
| M4 | the acceptance test: a driver and a model; the first control | section 36.4 |
| M5 | packaging: a static and a shared library, a version script, a soname | [Chapter 9](../09-dynamic-linking-and-runtime/README.md) |
| M6 | the ABI checks: symbols, soname, layout | section 36.4 |
| M7 | the Zig package and a consumer that depends on it | `build.zig.zon` |
| M8 | the documentation and your own controls | sections 36.5, 36.6 |

## 36.4 The test plan

Four layers, each catching what the one before cannot:

1. **Unit tests of the core** (`zig build test`, in `lib/`): ordering, ties, a full set, stale handles, bad arguments, and a randomized test of 3,000 operations against a list.
2. **The acceptance test** (`accept/accept.py`): it compiles a C **driver** (`driver.c`, a command interpreter over the C interface) against any library that has the header, feeds it fixed and random command scripts (40 seeds), and compares every output line with a **model** (`model.py`, the specification as 50 lines of Python). It has 53 checks. The driver and the model know nothing about the implementation: any library with this header can be tested, including a rewrite in another language.
3. **The ABI checks**, in the same script: the shared library exports **exactly** the symbols listed in `ztimer.symbols`; the soname is `libztimer.so.1`; the symbols carry the version `ZTIMER_1.0`; a file of `_Static_assert`s compiled against the header pins the handle's size and field offsets and the error codes.
4. **Controls**: **five libraries, built from the same sources with one deliberate fault each** (`zig build -Dfault=...`), that the test must reject, each for its own reason:

| library | the fault | what the test must notice |
|---|---|---|
| `no_generation` | the generation of a slot never changes | a stale handle cancels the timer that reuses the slot |
| `unstable_ties` | equal deadlines are not ordered by arrival | the order of equal deadlines |
| `leak_on_cancel` | a cancelled slot is never returned to the free list | the set reports "full" too early |
| `abi_break` | one internal function is exported by mistake | the symbol list |
| `require_out` | `ztimer_add` rejects a `NULL` handle pointer | the (real) bug of section 36.7 |

<!-- run: python3 accept/accept.py --lib lib/zig-out/lib --include lib/zig-out/include --quiet -->
```console
$ python3 accept/accept.py --lib lib/zig-out/lib --include lib/zig-out/include --quiet
53 of 53 checks pass
ACCEPTED
```

<!-- run: python3 accept/accept.py --lib out/faulty/no_generation/lib --include out/faulty/no_generation/include --quiet | head -2 -->
```console
$ python3 accept/accept.py --lib out/faulty/no_generation/lib --include out/faulty/no_generation/include --quiet | head -2
FAIL  a stale handle is refused, also when the slot was reused   line 6: after 'cancel 0' the library said 'cancel ok', the model says 'cancel stale'
FAIL  random script, seed 1   line 11: after 'cancel 0' the library said 'cancel ok', the model says 'cancel stale'
```

<!-- run: python3 accept/accept.py --lib out/faulty/unstable_ties/lib --include out/faulty/unstable_ties/include --quiet | head -1 -->
```console
$ python3 accept/accept.py --lib out/faulty/unstable_ties/lib --include out/faulty/unstable_ties/include --quiet | head -1
FAIL  order: equal deadlines come out in the order they were added   line 6: after 'drain 10' the library said 'drain 1 4 3 2', the model says 'drain 1 2 3 4'
```

<!-- run: python3 accept/accept.py --lib out/faulty/abi_break/lib --include out/faulty/abi_break/include --quiet | tail -3 -->
```console
$ python3 accept/accept.py --lib out/faulty/abi_break/lib --include out/faulty/abi_break/include --quiet | tail -3
FAIL  the shared library exports exactly the symbols of ztimer.symbols   exported ['ztimer_abi_version', 'ztimer_add', 'ztimer_cancel', 'ztimer_count', 'ztimer_init', 'ztimer_internal_leaked', 'ztimer_memory_size', 'ztimer_next_deadline', 'ztimer_pop_expired', 'ztimer_strerror'], listed ['ztimer_abi_version', 'ztimer_add', 'ztimer_cancel', 'ztimer_count', 'ztimer_init', 'ztimer_memory_size', 'ztimer_next_deadline', 'ztimer_pop_expired', 'ztimer_strerror']
52 of 53 checks pass
FAILED
```

```text
   what each layer can and cannot see
   +----------------------------+-------------+-----------------+----------------------+
   |                            | Zig core    | C interface     | binary interface     |
   +----------------------------+-------------+-----------------+----------------------+
   | ordering, ties, capacity   | unit tests  | acceptance test |                      |
   | stale handles              | unit tests  | acceptance test |                      |
   | a NULL where C allows one  |             | acceptance test |                      |
   | an extra exported symbol   |             |                 | the symbol list      |
   | a changed struct layout    |             |                 | static assertions    |
   | a program built against 1.0|             |                 | run it against 1.y   |
   +----------------------------+-------------+-----------------+----------------------+
```

## 36.5 The documentation requirement

The **header is the contract**, so it is documented first. Read `lib/include/ztimer.h`: its opening comment states *ownership*, the meaning of `user`, the lifetime of handles, the order, the error convention and the ABI promise, before any function. Your library also needs: a **README** (what it is for, a ten-line example in C and in Zig, how to build, link and depend on it); a **compatibility policy** (what a major, a minor and a patch release may change, and how the checks enforce it); a **changelog**; and a list of **non-goals** (here: no clock, no threads, no allocation, no repeating timers, no priorities).

## 36.6 Rubric

| criterion | points |
|---|---|
| The acceptance test passes for the dynamic and the static library | 20 |
| At least one **control of your own**, shown rejected | 10 |
| **API design:** the header states ownership, lifetimes, ordering and errors; no function can be called in a way that corrupts the set without an error | 15 |
| **ABI:** a symbol list, a soname, a version script, layout assertions, and the exercise-5 table justified for your own interface | 15 |
| Unit tests of the core, including a randomized comparison with a simple model | 10 |
| A consumer in C and a consumer in Zig, built from the installed artifacts only | 10 |
| Documentation (section 36.5), including a compatibility policy and non-goals | 15 |
| A change made the way section 36.9 shows (a new function, in a new version node, with a test showing that an old binary still runs) | 5 |

## 36.7 The reference implementation

About 500 lines in three Zig files, plus one header, one version script and the build files.

### The core

The set is a **binary min-heap** of slot numbers, ordered by `(deadline, sequence number)`, over an array of **slots**. The sequence number makes ties come out in arrival order; the heap array and the slot array are the same size; every slot knows its position in the heap (so that `cancel` can find it in O(1) and remove it in O(log n)). A free slot is on a free list threaded through the slots.

<!-- listing: lib/src/ztimer.zig:13-40 -->
```zig
pub const Handle = extern struct {
    index: u32,
    generation: u32,
};

pub const Error = error{ Full, Stale, Empty, BadArgument };

const NONE: u32 = 0xFFFF_FFFF;

pub const Slot = extern struct {
    deadline: u64,
    seq: u64,
    user: ?*anyopaque,
    generation: u32,
    heap_pos: u32, // the position in the heap, or NONE when the slot is free
    next_free: u32, // the free list, while the slot is free
    _pad: u32 = 0,
};

pub const Timers = extern struct {
    slots: [*]Slot,
    heap: [*]u32, // slot indices, ordered as a binary min-heap by (deadline, seq)
    capacity: u32,
    len: u32,
    free_head: u32,
    _pad: u32 = 0,
    next_seq: u64,

```

```text
   the caller's buffer (ztimer_memory_size(cap) = 48 + 44 * cap bytes), 16-byte aligned header, nothing else allocated

   +----------------------+-------------------------------------+--------------------------+
   | Timers  (48 bytes)   | slots: cap * 40 bytes               | heap: cap * 4 bytes      |
   | slots ptr, heap ptr, | deadline | seq | user | generation  | slot numbers, ordered as |
   | capacity, len,       |          |     |      | heap_pos    | a min-heap by            |
   | free_head, next_seq  |          |     |      | next_free   | (deadline, seq)          |
   +----------------------+-------------------------------------+--------------------------+

   an example state: heap (len 5)       slots                          the handle {index, generation}
        [slot 2]                  0: gen 1, heap_pos 3                   names slot 2 at generation 1:
        /      \                 1: gen 1, FREE -> next 4                valid only while slot 2's
   [slot 0]   [slot 3]            2: gen 1, heap_pos 0   <-- earliest     generation is still 1
      |                           3: gen 1, heap_pos 2
   [slot 5]                       5: gen 1, heap_pos 4
```

`add` takes a slot from the free list, appends it to the heap and sifts it up; `remove_at` (used by `cancel` and `pop_expired`) swaps the last entry into the hole, sifts, **bumps the slot's generation** and puts the slot back on the free list:

<!-- listing: lib/src/ztimer.zig:108-141 -->
```zig
    fn remove_at(t: *Timers, pos: u32) void {
        const slot = t.heap[pos];
        t.len -= 1;
        if (pos != t.len) {
            t.place(pos, t.heap[t.len]);
            t.sift_down(pos);
            t.sift_up(pos);
        }
        const s = &t.slots[slot];
        s.heap_pos = NONE;
        s.user = null;
        if (config.fault != .no_generation) {
            s.generation +%= 1;
            if (s.generation == 0) s.generation = 1; // 0 is never a generation: the all-zero handle is never valid
        }
        s.next_free = t.free_head;
        t.free_head = slot;
    }

    pub fn add(t: *Timers, deadline: u64, user: ?*anyopaque) Error!Handle {
        if (t.free_head == NONE) return error.Full;
        const slot = t.free_head;
        const s = &t.slots[slot];
        t.free_head = s.next_free;
        s.deadline = deadline;
        s.seq = t.next_seq;
        s.user = user;
        t.next_seq += 1;
        t.heap[t.len] = slot;
        s.heap_pos = t.len;
        t.len += 1;
        t.sift_up(s.heap_pos);
        return .{ .index = slot, .generation = s.generation };
    }
```

The generation is what makes a handle *safe*:

```text
   one slot, over time                      the caller's handles
   gen 1: timer A in the slot               h1 = {slot 0, gen 1}  --- valid while the slot says gen 1
   cancel(h1)    -> slot freed, gen becomes 2
   gen 2: timer B added in the same slot    h2 = {slot 0, gen 2}
   cancel(h1) again -> h1 says gen 1, the slot says gen 2: STALE (B is not touched)
   cancel(h2)       -> ok
```

(Generation 0 is skipped when the counter wraps, so that the all-zero handle is never valid. 2^32 reuses of one slot is the price of the wrap: a handle that old *could* match again. The header does not promise more than that.)

### The C layer

`capi.zig` does three things and no more: check what C can get wrong, call the core, turn an error into a number.

<!-- listing: lib/src/capi.zig:34-48 -->
```zig
export fn ztimer_init(mem: ?*anyopaque, mem_len: usize, capacity: u32) callconv(.c) ?*core.Timers {
    const m = mem orelse return null;
    if (@intFromPtr(m) % 8 != 0) return null;
    const bytes: [*]align(8) u8 = @ptrCast(@alignCast(m));
    return core.Timers.init(bytes[0..mem_len], capacity) catch null;
}

export fn ztimer_add(t: ?*core.Timers, deadline_ns: u64, user: ?*anyopaque, out: ?*core.Handle) callconv(.c) c_int {
    const timers = t orelse return ERR_ARG;
    if (config.fault == .require_out and out == null) return ERR_ARG; // the control library: the first version of this function did this
    const h = timers.add(deadline_ns, user) catch |e| return code(e);
    if (out) |o| o.* = h; // the handle is optional: a program that never cancels does not need it
    return OK;
}

```

The first version of this wrapper required the handle pointer: `if (out == null) return ERR_ARG`. The C consumer of section 36.8 passed `NULL` for a timer it would never cancel, and **nothing was added**: 3 of the 4 timers were silently refused. The interface was correct and the example was reasonable, so the *interface* was changed (the pointer is optional), the header says so, the acceptance test got an `addn` command (add without a handle) and the library `require_out` is that first version, kept as a control. A bug found by the first user is a test you do not have yet.

### The package

`build.zig` builds the Zig module, the two C libraries and the tests from the same sources; `build.zig.zon` names the package:

<!-- listing: lib/build.zig:8-35 -->
```zig
    const optimize = b.option(std.builtin.OptimizeMode, "optimize", "optimization mode (default: safe)") orelse .safe;
    const fault = b.option(Fault, "fault", "build a control library with one deliberate fault") orelse .none;
    const options = b.addOptions();
    options.addOption(Fault, "fault", fault);

    // The Zig module: what other Zig projects import (`b.dependency("ztimer", .{}).module("ztimer")`).
    const zig_module = b.addModule("ztimer", .{ .root_source_file = b.path("src/root.zig"), .target = target, .optimize = optimize });
    zig_module.addOptions("config", options);

    // The C library, static and shared.  Position-independent so that either can be linked into any program; no libc.
    const capi = b.createModule(.{ .root_source_file = b.path("src/capi.zig"), .target = target, .optimize = optimize, .pic = true, .sanitize_c = .off });
    capi.addOptions("config", options);
    const static = b.addLibrary(.{ .name = "ztimer", .linkage = .static, .root_module = capi });
    static.bundle_compiler_rt = true; // a static library is linked by someone else's linker: it must carry the compiler runtime it needs
    b.installArtifact(static);
    const shared_mod = b.createModule(.{ .root_source_file = b.path("src/capi.zig"), .target = target, .optimize = optimize, .pic = true, .sanitize_c = .off });
    shared_mod.addOptions("config", options);
    const shared = b.addLibrary(.{ .name = "ztimer", .linkage = .dynamic, .version = .{ .major = 1, .minor = 0, .patch = 0 }, .root_module = shared_mod });
    shared.version_script = b.path("ztimer.map");
    b.installArtifact(shared);
    b.installFile("include/ztimer.h", "include/ztimer.h");

    // Unit tests of the Zig core.
    const test_mod = b.createModule(.{ .root_source_file = b.path("src/ztimer.zig"), .target = target, .optimize = .Debug });
    test_mod.addOptions("config", options);
    const run_tests = b.addRunArtifact(b.addTest(.{ .root_module = test_mod }));
    b.step("test", "Run the unit tests").dependOn(&run_tests.step);
}
```

Four decisions in it. **No libc:** nothing in the library needs one, so a program linking it needs none. **Position-independent code** (`.pic = true`) so that either library can be linked into any program. **`bundle_compiler_rt` for the static library:** a static library is linked by somebody else's linker; without the compiler's runtime in it, linking failed with `undefined reference to __zig_probe_stack` the first time (the controls and the acceptance test exercise both ways of linking). **A version script**, which makes the exported symbol list a decision:

<!-- listing: lib/ztimer.map:1-8 -->
```text
/* The version script of libztimer.so: the C interface is the only thing exported, under the version name ZTIMER_1.0. */
ZTIMER_1.0 {
  global:
    ztimer_*;
  local:
    *;
};
```

<!-- run: ls lib/zig-out/lib -->
```console
$ ls lib/zig-out/lib
libztimer.a
libztimer.so
libztimer.so.1
libztimer.so.1.0.0
```

<!-- run: nm -D --defined-only lib/zig-out/lib/libztimer.so | sed 's/^[0-9a-f]* //' -->
```console
$ nm -D --defined-only lib/zig-out/lib/libztimer.so | sed 's/^[0-9a-f]* //'
T ztimer_abi_version@@ZTIMER_1.0
T ztimer_add@@ZTIMER_1.0
T ztimer_cancel@@ZTIMER_1.0
T ztimer_count@@ZTIMER_1.0
T ztimer_init@@ZTIMER_1.0
T ztimer_memory_size@@ZTIMER_1.0
T ztimer_next_deadline@@ZTIMER_1.0
T ztimer_pop_expired@@ZTIMER_1.0
T ztimer_strerror@@ZTIMER_1.0
```

<!-- run: readelf -d lib/zig-out/lib/libztimer.so | grep SONAME -->
```console
$ readelf -d lib/zig-out/lib/libztimer.so | grep SONAME
 0x000000000000000e (SONAME)             Library soname: [libztimer.so.1]
```

Without the script Zig's own runtime helpers would also be exported (a first build in Debug mode listed `__ubsan_handle_*` symbols); with it, the interface is what the header says. The default optimization mode is `.safe` (optimized, with the safety checks on); the C sanitizer runtime is switched off (`sanitize_c = .off`) because that runtime is what had been exported.

### The consumers

A C program that knows only the header, built three ways: statically, dynamically, and (the Zig way) as a module dependency:

<!-- run: ./out/use_static -->
```console
$ ./out/use_static
library ABI 1.0, handle is 8 bytes
scheduled 4 timers, 4 waiting
next deadline: 200
cancel heartbeat: ok
cancel it again: the handle is stale (the timer has fired or been cancelled)
at t=100 fired: nothing
at t=250 fired: retry-1 retry-2
at t=600 fired: connect-timeout
0 waiting; next deadline: no timer is due
```

<!-- run: ./consumers/zig/zig-out/bin/use_zig -->
```console
$ ./consumers/zig/zig-out/bin/use_zig
scheduled 4 timers, 4 waiting
cancel it again: error.Stale
at t=100 fired: nothing
at t=250 fired: retry-1 retry-2
at t=600 fired: connect-timeout
0 waiting; next deadline: error.Empty
```

<!-- run: readelf -d out/use_shared | grep -E 'NEEDED|RUNPATH' -->
```console
$ readelf -d out/use_shared | grep -E 'NEEDED|RUNPATH'
 0x0000000000000001 (NEEDED)             Shared library: [libztimer.so.1]
 0x0000000000000001 (NEEDED)             Shared library: [libc.so.6]
 0x000000000000001d (RUNPATH)            Library runpath: [$ORIGIN/../lib/zig-out/lib]
```

The shared program needs `libztimer.so.1`, the **soname**: it asks for "any 1.x". A 2.0 library would be `libztimer.so.2`, and the dynamic linker would not confuse the two.

```text
   program built against 1.0                      library on the system at run time
   needs: libztimer.so.1                  --->    libztimer.so.1  ->  libztimer.so.1.1.0
   uses:  ztimer_add@ZTIMER_1.0                    ztimer_add@@ZTIMER_1.0        (the old name, the old version)
          ztimer_pop_expired@ZTIMER_1.0            ztimer_pop_expired@@ZTIMER_1.0
                                                   ztimer_reschedule@@ZTIMER_1.1 (new: nobody built against it yet)
   -> runs unchanged                               a program built against 1.1 and run against 1.0 fails at start-up:
                                                   "version ZTIMER_1.1 not found": the failure is loud and early
```

## 36.8 Guided exercises

Solutions: [`../../exercises/solutions/ch36/`](../../exercises/solutions/ch36/) (spoilers); `check_ch36.py` re-derives every answer.

1. **Three ways to link.** Build the C example statically and dynamically; compare their `readelf -d`; run the Zig consumer. Which one mentions the library, and what does it say?
2. **The ABI surface.** List what the shared library exports and with which version; compare it with `abi_break`. Why is the list a *decision* and not a consequence?
3. **A handle that outlives its timer.** Write a C program with room for one timer: add, cancel, add again, cancel with the first handle. What are the two handles, and what happens to the second timer?
4. **Who owns the memory.** What does `ztimer_memory_size` return for capacities 1, 8, 9 and 1000? Derive the formula and say what each term is.
5. **Which changes break which users?** For six changes (add a function; rename one; add a field to the handle; change an error code's value; return another error for an out-of-range handle; make the heap faster) say whether an already-built program keeps working, and show two of the answers mechanically.

## 36.9 Independent challenge: `ztimer_reschedule`

Add a function that changes the deadline of a waiting timer. Do it **the way a real change goes**: the core (both heap directions), the C interface and the header (and the ABI minor number), the **version script** (a new node that depends on the old one: `ZTIMER_1.1`), the symbol list, the driver and the model (a `resched` command), and a **compatibility test**: a program built against 1.0 must run unchanged against your 1.1 library. Decide, and write in the header, what happens to the order of equal deadlines.

## 36.10 Documentation exercise: the fingerprint

`build.zig.zon` has a `fingerprint`. Find in the Zig installation what it is for (the template that `zig init` writes, and the toolchain's source) and verify by experiment what the toolchain accepts and refuses.

## 36.11 What is and is not covered

- **Not done:** thread safety (document it, or put a lock around every call, or make the set lock-free: all three are decisions, not defaults), repeating timers, priorities, a clock-driven wrapper (`ztimer_poll(fd)`), a `pkg-config` file, symbol versioning for the static library (it has no use for it), a package published under a URL and hash (the consumer uses `.path`), a C++ header test, any platform but x86-64 Linux.
- **Sizes:** the static library is about 6 MB and the shared one about 3 MB in the default build (one run; most of it is debug information and the compiler runtime, not code: `strip` shrinks them). Nothing in the interface depends on it.
- **Version-dependent:** the build script is for Zig 0.17.1 (`addLibrary`, `version_script`, `bundle_compiler_rt`, `sanitize_c`). The soname and version-node mechanics are the dynamic linker's, not Zig's, and are the same under any compiler.

## Summary

- A library is judged by what others can **assume**. Write the assumptions down in the header first, then make a tool check each one: tests for behaviour, a symbol list for names, static assertions for layout, an old binary against a new library for compatibility.
- **Ownership** is the first design decision. A library that never allocates cannot leak and cannot be refused memory, at the price of making the caller size and place the buffer.
- Give things you hand out **handles with a generation**, not raw pointers or bare indices, so that a stale reference is an error instead of a corruption.
- **Names exported are promises.** Choose them with a version script; the soname and the symbol versions are how a 1.1 library serves a 1.0 program.
- **Controls** make the tests believable: five deliberately broken libraries, each rejected for its own reason, one of them a real bug that a user found first.

## What to carry forward

This was the last project of the book. The checks here (a model-based test of a stated interface, controls, an ABI list, an old binary on a new library) apply to every component you will publish. The next books and chapters of your own work will be judged less by the first release than by the second.
