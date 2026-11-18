# Chapter 23 — System Libraries, APIs, and ABIs

<!-- diagrams: 7 -->

Every chapter so far produced a program. Most of the software beneath the software is not a program, though: it is a *library*, a file of functions that other people's programs call and that somebody else maintains. The C library is one. So is the library that parses your configuration files, the one that talks to the sound card, and the one in the next project you will write. A program you wrote can be rebuilt whenever you like. A library has a harder life: it is built once and then used, unchanged, by programs it has never met, and the day you release a new version you are changing the ground under all of them.

This chapter is about writing such a library well, in Zig, with a C interface, and about proving that a new version does not break the old programs. It builds one small library, `libtab`, in four revisions, and a tool that compares them.

**Prerequisites.** [Chapter 9](../09-dynamic-linking-and-runtime/README.md) (sonames, `DT_NEEDED`, the `ABI break` demonstration, `LD_LIBRARY_PATH`), [Chapter 3](../03-zig-for-systems-programming/README.md) (`extern struct`, `callconv(.c)`, `addTranslateC`), [Book 2, Appendix D](../../../book_002/appendices/D-system-v-amd64-calling-convention.md) (the System V calling convention) and [Book 1, Chapter 25](../../../book_001/chapters/25-c-ffi/README.md) (calling C from assembly and back).

**By the end of this chapter you can**

- say what is in an API and what is in an ABI, and which of the two a change to a header can break;
- design a C interface that can grow: opaque handles, size-prefixed option structures, error codes, callbacks with a user pointer, and a stated owner for every pointer;
- build that library in Zig, as a shared library with a version script and as an archive, and check what it exports;
- call it from C, Zig, Python and Rust, writing the Python and Rust declarations by hand and seeing what that costs;
- tell a compatible change from an incompatible one, and show what each does to a program built against the old library;
- use symbol versions and the soname together so that the dynamic loader refuses a library that cannot be right.

Everything builds with `make` (the first `zig build` in this directory is slow: Zig builds stubs for the C library it links against). `zig version` must print:

<!-- expect: zig version => 0.17.1 -->
<!-- run: zig version -->
```console
$ zig version
0.17.1
```

## 23.1 What a library provides

A library offers **names** and a **promise**. The names are functions and data (`tab_open`, `tab_put`). The promise is how they behave and how they are called. The promise has two layers:

```text
        what a programmer reads                          what a loaded program depends on
   +---------------------------------+            +-----------------------------------------+
   |  API  (application programming  |            |  ABI  (application binary interface)   |
   |       interface)                |            |                                         |
   |  names of functions and types   |            |  exported symbol names (and versions)   |
   |  what each argument means       |            |  where each argument goes: which        |
   |  who owns each pointer          |            |    register, which stack slot           |
   |  what errors mean               |            |  size, alignment and field offsets of   |
   |  (a header file and a manual)   |            |    every structure that crosses over    |
   |                                 |            |  the soname, the version nodes          |
   +---------------------------------+            +-----------------------------------------+
        breaks when you REBUILD                        breaks when you DO NOT rebuild:
        and the compiler complains                     old binaries meet the new library
```

An API change shows up at compile time: the programmer who rebuilds sees the error. An ABI change is silent. The programs already installed on the machine were compiled against the old header; they will never see the new one. If the library they load at run time now disagrees with what they were compiled to expect, nothing at all tells them. They read a field at the wrong offset, pass an argument in the wrong place, or call a function that is not there. That is why this chapter spends so much time on the second layer.

A program records its dependence on a library in its ELF dynamic section (Chapter 9). Here is the C program we are going to use for most of the chapter, built against `libtab` 1.0:

<!-- expect: readelf -d out/demo | grep -c NEEDED => 2 -->
<!-- run: readelf -d out/demo | grep -E 'NEEDED|RUNPATH|RPATH' -->
```console
$ readelf -d out/demo | grep -E 'NEEDED|RUNPATH|RPATH'
 0x0000000000000001 (NEEDED)             Shared library: [libtab.so.1]
 0x0000000000000001 (NEEDED)             Shared library: [libc.so.6]
```

It needs the soname `libtab.so.1` and the C library. It does not say *where* either one lives, and it does not say which *build* of `libtab.so.1` it was compiled against. Everything else in this chapter is about what happens in the gap between "compiled against" and "run with".

## 23.2 The C calling convention, again, from both sides

Zig can call C and C can call Zig because both follow the same convention at the boundary, written down for x86-64 Linux in the System V ABI ([x86-64 psABI](../../../reference/manuals/vendor/x86-64-psabi-1.0.pdf), section 3.2.3, "Parameter Passing"; [Book 2, Appendix D](../../../book_002/appendices/D-system-v-amd64-calling-convention.md) is the short version). In Zig you select it with `callconv(.c)`; a function that is meant to be called from outside is `export`ed. Four functions are enough to see the rules at work:

<!-- listing: src/callconv.zig:1-20 -->
```zig
//! Four functions whose only job is to show how the C calling convention moves values (section 23.2).
pub const Pair = extern struct { a: u64, b: u64 }; // 16 bytes: returned in rax:rdx
pub const Big = extern struct { a: u64, b: u64, c: u64 }; // 24 bytes: returned through a hidden pointer

export fn make_pair(a: u64, b: u64) callconv(.c) Pair {
    return .{ .a = a +% 1, .b = b +% 2 };
}

export fn make_big(a: u64) callconv(.c) Big {
    return .{ .a = a, .b = a +% 1, .c = a +% 2 };
}

export fn sum_f(a: f64, b: f64) callconv(.c) f64 {
    return a + b;
}

/// the seventh integer argument does not fit in registers: it is read from the stack
export fn seventh(a: u64, b: u64, c: u64, d: u64, e: u64, f: u64, g: u64) callconv(.c) u64 {
    return a + b + c + d + e + f + g;
}
```

`make` compiles that file to an object file with `zig build-obj`. `dis.sh` prints one function of it without addresses. First the 16-byte structure, which the convention returns in two registers:

<!-- expect: ./dis.sh out/callconv.o make_pair | wc -l => 6 -->
<!-- run: ./dis.sh out/callconv.o make_pair -->
```console
$ ./dis.sh out/callconv.o make_pair
push   rbp
mov    rbp,rsp
lea    rax,[rdi+0x1]
lea    rdx,[rsi+0x2]
pop    rbp
ret
```

The arguments arrive in `rdi` and `rsi`, the two result words leave in `rax` and `rdx`. (The `push rbp` and `mov rbp, rsp` are Zig's frame pointer, not part of the convention.) A 24-byte structure no longer fits in two registers, so the *caller* allocates space for the result and passes its address as a hidden first argument in `rdi`:

<!-- run: ./dis.sh out/callconv.o make_big -->
```console
$ ./dis.sh out/callconv.o make_big
push   rbp
mov    rbp,rsp
mov    rax,rdi
mov    QWORD PTR [rdi],rsi
lea    rcx,[rsi+0x1]
mov    QWORD PTR [rdi+0x8],rcx
add    rsi,0x2
mov    QWORD PTR [rdi+0x10],rsi
pop    rbp
ret
```

`rdi` is the address of the result (it comes back in `rax`, too, as the convention requires), and `rsi` is the first of the visible arguments. Floating-point values travel in `xmm` registers, separately from the integers:

<!-- run: ./dis.sh out/callconv.o sum_f -->
```console
$ ./dis.sh out/callconv.o sum_f
push   rbp
mov    rbp,rsp
addsd  xmm0,xmm1
pop    rbp
ret
```

```text
   return value               where it comes back                   who made room
   +---------------------+    +---------------------------------+
   | Pair   (16 bytes)   | -> | rax = .a      rdx = .b          |   nobody: two registers
   +---------------------+    +---------------------------------+
   | Big    (24 bytes)   | -> | memory at the address in rdi;   |   the CALLER, which passes the
   |                     |    | rax returns that address        |   address as a hidden first argument
   +---------------------+    +---------------------------------+
   | f64                 | -> | xmm0                            |   nobody
   +---------------------+    +---------------------------------+
   | u64 + f64 (16 bytes)| -> | rax = the u64    xmm0 = the f64 |   (exercise 5)
   +---------------------+    +---------------------------------+
```

Six integer arguments fit in registers (`rdi`, `rsi`, `rdx`, `rcx`, `r8`, `r9`); the seventh is on the stack:

<!-- run: ./dis.sh out/callconv.o seventh -->
```console
$ ./dis.sh out/callconv.o seventh
push   rbp
mov    rbp,rsp
add    rsi,rdi
lea    rax,[rdx+rcx*1]
add    rax,rsi
add    rax,r8
add    rax,r9
add    rax,QWORD PTR [rbp+0x10]
pop    rbp
ret
```

`[rbp+0x10]` is the seventh argument: above the saved `rbp` (8 bytes) and the return address (8 bytes). A C program compiled by gcc, a different compiler, agrees with every one of those choices, because the same document tells both what to do:

<!-- expect: out/callconv_c | wc -l => 4 -->
<!-- run: out/callconv_c -->
```console
$ out/callconv_c
make_pair(10, 20) = {11, 22}
make_big(100)     = {100, 101, 102}
sum_f(1.5, 2.25)  = 3.75
seventh(1..7)     = 28
```

That is the whole interoperability story at the machine level, and the reason this chapter can say "the ABI" as if it were one thing. Everything *above* the calling convention is up to the library: which structures exist, what their fields mean, what a null pointer means, who frees what. The rest of the chapter is about those choices.

## 23.3 Designing an interface that can grow

`libtab` is a table of string keys and string values. Its first public header is short enough to read whole:

<!-- listing: include/v1_0/tab.h:1-39 -->
```c
/* tab.h - libtab 1.0: a string table with a C ABI.  Ownership rules are in the comments; they are part of the contract. */
#ifndef TAB_H
#define TAB_H
#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct tab tab_t;                   /* opaque: the layout is private, so it can change without breaking you */

enum { TAB_OK = 0, TAB_ENOMEM = -1, TAB_ENOTFOUND = -2, TAB_EINVAL = -3, TAB_EFULL = -4 };

typedef struct tab_options {
    size_t size;                            /* sizeof(tab_options) as the CALLER knows it (TAB_OPTIONS_INIT sets it) */
    void *(*alloc)(size_t);                 /* NULL: malloc */
    void (*release)(void *);                /* NULL: free   */
} tab_options;
#define TAB_OPTIONS_INIT { sizeof(tab_options), 0, 0 }

typedef struct tab_stats { uint32_t entries; uint32_t bytes; } tab_stats;

typedef int (*tab_visit_fn)(const char *key, const char *value, void *user);

int tab_open(const tab_options *opts, tab_t **out);                 /* opts may be NULL; *out is yours: tab_close it */
void tab_close(tab_t *tab);                                         /* NULL is fine */
int tab_put(tab_t *tab, const char *key, const char *value);        /* copies both strings */
int tab_get(const tab_t *tab, const char *key, const char **value); /* *value is BORROWED: valid until the next put/del/close */
int tab_del(tab_t *tab, const char *key);
int tab_foreach(const tab_t *tab, tab_visit_fn visit, void *user);  /* insertion order; stops at the first non-zero result */
int tab_stats_get(const tab_t *tab, tab_stats *out);
const char *tab_strerror(int code);                                 /* static string: never free it */
const char *tab_version(void);

#ifdef __cplusplus
}
#endif
#endif
```

Six decisions in it are worth naming, because each one is what lets the library change later.

```text
 the consumer sees                         the library keeps
 +-----------------+                       +--------------------------------------------+
 | tab_t *t  ------+---- opaque handle --->| struct Tab { alloc, release,               |
 | (a pointer and  |                       |              entries -> [ {key, value} ... ],|
 |  nothing else)  |                       |              len, cap, max, bytes }        |
 +-----------------+                       +--------------------------------------------+
        |                                    its layout can change in any release:
        | tab_put(t, "k", "v")                the consumer never knew it
        v
   the library COPIES key and value into its own memory (the caller keeps ownership of its strings)
```

1. **An opaque handle.** `tab_t` is declared and never defined in the header. A consumer can hold a `tab_t *` and pass it back; it cannot read a field, take the `sizeof`, or put one on its stack. Because it never knew the layout, the library may change the layout freely. This is the cheapest ABI protection there is.
2. **Error codes, not exceptions and not `errno`.** Every function that can fail returns an `int`; zero is success and the failures are negative named constants. `tab_strerror` turns one into text. The results that a function really computes come back through pointer arguments, so a return value is never ambiguous.
3. **Ownership in the comments, as part of the contract.** `tab_put` *copies* both strings, so the caller may free its own immediately. `tab_get` hands back a *borrowed* pointer into the table: valid until the next `put`, `del` or `close`, and never to be freed by the caller. `tab_open` gives the caller the table, and the caller gives it back with `tab_close`. `tab_strerror` returns a static string. Exercise 3 in section 23.12 shows what happens to a caller who ignores the borrowed-pointer rule.
4. **A callback always travels with a `void *user`.** `tab_foreach` calls a function the caller supplies, and passes back an opaque pointer the caller gave. Without it a callback could only reach its context through globals.
5. **Allocator hooks.** `tab_options` lets the caller supply `alloc` and `release`. A library that insists on `malloc` is awkward in a program with its own allocator (Chapter 7). `NULL` means "use the C library's".
6. **A size-prefixed structure.** The first member of `tab_options` is `size`, which the caller sets to `sizeof` the structure *as the caller was compiled*. The next section explains why.

## 23.4 Writing it in Zig

The library is one Zig file. Public functions are `export fn ... callconv(.c)`; anything not exported stays private to the file. The structure that `tab_open` receives is an `extern struct`, which gives it the C layout:

<!-- listing: src/tab.zig:10-31 -->
```zig
pub const AllocFn = *const fn (usize) callconv(.c) ?*anyopaque;
pub const FreeFn = *const fn (?*anyopaque) callconv(.c) void;

/// What the caller passes to tab_open.  `size` first: the caller says how much of the struct it knows (section 23.4).
pub const Options = if (rev >= 11) extern struct {
    size: usize,
    alloc: ?AllocFn,
    release: ?FreeFn,
    max_entries: usize,
} else extern struct {
    size: usize,
    alloc: ?AllocFn,
    release: ?FreeFn,
};

pub const Stats = if (rev == 12 or rev == 20) extern struct {
    entries: u64,
    bytes: u64,
} else extern struct {
    entries: u32,
    bytes: u32,
};
```

The `if (rev >= 11)` is how one source file builds all four revisions of the library (section 23.8): in a real project those would be four different commits, and `rev` would not exist. The function that creates a table shows the size check and the allocator hooks:

<!-- listing: src/tab.zig:80-100 -->
```zig
/// Create a table.  `opts` may be NULL (all defaults).  On success *out owns the table: free it with tab_close.
export fn tab_open(opts: ?*const Options, out: ?*?*Tab) callconv(.c) c_int {
    const o = out orelse return EINVAL;
    o.* = null;
    var alloc: AllocFn = defaultAlloc;
    var release: FreeFn = defaultFree;
    var max: usize = 0;
    if (opts) |p| {
        if (p.size < @sizeOf(usize) * 3) return EINVAL; // not even the 1.0 struct
        if (p.alloc) |a| alloc = a;
        if (p.release) |r| release = r;
        if (comptime rev >= 11) {
            // max_entries exists only if the CALLER's struct is big enough to contain it
            if (p.size >= @offsetOf(Options, "max_entries") + @sizeOf(usize)) max = p.max_entries;
        }
    }
    const t: *Tab = @ptrCast(@alignCast(alloc(@sizeOf(Tab)) orelse return ENOMEM));
    t.* = .{ .alloc = alloc, .release = release, .entries = null, .len = 0, .cap = 0, .max = max, .bytes = 0 };
    o.* = t;
    return OK;
}
```

`tab_open` refuses a structure smaller than the 1.0 one (`size < 3 words`), takes `alloc` and `release` if given, and reads `max_entries` **only if the caller's structure is large enough to contain it**. That is the size prefix at work, and it gives the library its half of this compatibility rule:

```text
   consumer built against 1.0           consumer built against 1.1
   tab_options = 24 bytes               tab_options = 32 bytes
   +------+-------+---------+           +------+-------+---------+-------------+
   | size | alloc | release |           | size | alloc | release | max_entries |
   |  24  |       |         |           |  32  |       |         |             |
   +------+-------+---------+           +------+-------+---------+-------------+
        |                                     |
        v                                     v
   library 1.1 reads size = 24:          library 1.0 reads size = 32:
   "no max_entries here" -> 0            reads the three words it knows, ignores the rest
```

An old program with a new library, and a new program with an old library, both work. What the new program cannot do with the old library is *use* `max_entries`, which the 1.0 library does not implement; it will quietly get an unlimited table. For a new *function* the loader can do better, as section 23.8 shows.

The unit tests of the library, which `zig build test` runs, call the exported functions directly from Zig, including the case where a caller's structure is too small to contain `max_entries`:

<!-- expect: grep -c '^test ' src/tab.zig => 4 -->
<!-- listing: src/tab.zig:266-279 -->
```zig
test "max_entries counts only if the caller's struct is big enough to contain it" {
    var big = Options{ .size = @sizeOf(Options), .alloc = null, .release = null, .max_entries = 1 };
    const t1 = try testOpen(&big);
    defer tab_close(t1);
    try std.testing.expectEqual(OK, tab_put(t1, "a", "1"));
    try std.testing.expectEqual(EFULL, tab_put(t1, "b", "2"));
    // the same struct, but the caller says it only knows the 1.0 part (three words): max_entries is ignored
    var old = big;
    old.size = 3 * @sizeOf(usize);
    const t2 = try testOpen(&old);
    defer tab_close(t2);
    try std.testing.expectEqual(OK, tab_put(t2, "a", "1"));
    try std.testing.expectEqual(OK, tab_put(t2, "b", "2"));
}
```

## 23.5 Building it: a shared library with a version script

`build.zig` builds the library four times, once per revision, each in its own directory (`zig-out/v1_0`, `v1_1`, `v1_2`, `v2_0`), with the name `libtab.so.MAJOR.MINOR.0` and the soname `libtab.so.MAJOR`:

<!-- run: ls zig-out/v1_1 -->
```console
$ ls zig-out/v1_1
libtab.so
libtab.so.1
libtab.so.1.1.0
```

`libtab.so.1.1.0` is the real file, `libtab.so.1` (the soname, which *programs* ask for) and `libtab.so` (the name the *linker* asks for when you write `-ltab`) are symbolic links to it. The soname is inside the file:

<!-- expect: readelf -d zig-out/v1_1/libtab.so.1.1.0 | grep -c SONAME => 1 -->
<!-- run: readelf -d zig-out/v1_1/libtab.so.1.1.0 | grep -E 'SONAME|NEEDED' -->
```console
$ readelf -d zig-out/v1_1/libtab.so.1.1.0 | grep -E 'SONAME|NEEDED'
 0x0000000000000001 (NEEDED)             Shared library: [libc.so.6]
 0x000000000000000e (SONAME)             Library soname: [libtab.so.1]
```

The library needs only the C library, and what it asks of it is four functions:

<!-- run: nm -D --undefined-only zig-out/v1_1/libtab.so.1.1.0 | awk '{print $2}' | sed 's/@.*//' | grep -v '^_' -->
```console
$ nm -D --undefined-only zig-out/v1_1/libtab.so.1.1.0 | awk '{print $2}' | sed 's/@.*//' | grep -v '^_'
free
malloc
memcpy
strlen
```

Its interface is what it *defines*:

<!-- run: nm -D --defined-only --with-symbol-versions zig-out/v1_1/libtab.so.1.1.0 | awk '{print $3}' -->
```console
$ nm -D --defined-only --with-symbol-versions zig-out/v1_1/libtab.so.1.1.0 | awk '{print $3}'
tab_close@@TAB_1.0
tab_count@@TAB_1.1
tab_del@@TAB_1.0
tab_foreach@@TAB_1.0
tab_get@@TAB_1.0
tab_open@@TAB_1.0
tab_put@@TAB_1.0
tab_stats_get@@TAB_1.0
tab_strerror@@TAB_1.0
tab_version@@TAB_1.0
```

<!-- expect: nm -D --defined-only zig-out/v1_1/libtab.so.1.1.0 | wc -l => 10 -->
Ten names, and nothing else: no helpers, no Zig runtime symbols. Each name carries a **version node** (`@@TAB_1.0` or `@@TAB_1.1`). Those come from the *version script* `maps/tab-1.1.map`:

<!-- listing: maps/tab-1.1.map:1-12 -->
```text
/* libtab 1.1 (and the mistaken 1.2): the 1.0 node is unchanged, the new function lives in a new node that depends on it. */
TAB_1.0 {
  global:
    tab_open; tab_close; tab_put; tab_get; tab_del; tab_foreach; tab_stats_get; tab_strerror; tab_version;
  local:
    *;
};

TAB_1.1 {
  global:
    tab_count;
} TAB_1.0;
```

`readelf -V` shows what the library *defines*: a base entry named after the soname, and one entry per version node:

<!-- run: readelf -V zig-out/v1_1/libtab.so.1.1.0 | sed -n '/Version definition/,/Version needs/p' | grep 'Name:' | sed 's/.*Name: //' -->
```console
$ readelf -V zig-out/v1_1/libtab.so.1.1.0 | sed -n '/Version definition/,/Version needs/p' | grep 'Name:' | sed 's/.*Name: //'
libtab.so.1
TAB_1.0
TAB_1.1
```

A version script does two jobs. Its `global:` lists the interface, grouped into named nodes. Its `local: *;` makes every other symbol invisible to other files. The second job is the one that matters for hygiene, and a deliberate mistake shows it. `build.zig` also builds a copy of 1.1 with one extra function, `tab_debug_dump`, exported "just for debugging", once **with** the version script and once **without** it:

<!-- run: for d in leak_map leak_nomap; do echo "$d: $(nm -D --defined-only zig-out/$d/libtab.so.1.1.0 | awk '{print $3}' | grep -c debug)"; done -->
```console
$ for d in leak_map leak_nomap; do echo "$d: $(nm -D --defined-only zig-out/$d/libtab.so.1.1.0 | awk '{print $3}' | grep -c debug)"; done
leak_map: 0
leak_nomap: 1
```

Without the script, the debugging function is part of the public interface the moment somebody calls it: a program can link against it, and you can never remove it without breaking that program. With the script it is local, and nobody can. **Make the interface a list you wrote, not a list the compiler found.**

```text
   source file:     tab_open  tab_put ...   tab_debug_dump   helper functions (not exported)
                       |         |               |
   version script   global:   global:        (not in global:)
                       |         |               |
   .dynsym              yes       yes             no   <- local: * hides it, even though the code exported it
```

## 23.6 Shared or static

The same code can also be an archive, `libtab.a`, an `ar` file of object files that the *linker* copies from at build time:

<!-- expect: ar t zig-out/static/libtab.a | wc -l => 1 -->
<!-- run: ar t zig-out/static/libtab.a | sed 's#.*/##' -->
```console
$ ar t zig-out/static/libtab.a | sed 's#.*/##'
tab_zcu.o
```

`demo_static` is the same C program linked against the archive. It no longer needs `libtab.so.1`, because the library's code is inside the program:

<!-- expect: ldd out/demo_static | grep -c libtab => 0 -->
<!-- run: ldd out/demo_static | grep -c libtab || true -->
```console
$ ldd out/demo_static | grep -c libtab || true
0
```

<!-- run: nm out/demo_static | grep -c ' T tab_' -->
```console
$ nm out/demo_static | grep -c ' T tab_'
10
```

The trade is the one you would expect. A shared library is one copy on disk and in memory, and fixing a bug in it fixes every program on the next start; the price is the whole of this chapter: a program and a library that were never built together must agree on an ABI. A static library is copied into each program: bigger files, no sharing, a bug fix means rebuilding every program, but the program and its copy of the code can never disagree, because they were linked at the same time. This is also why a distribution that ships a shared C library has to be so careful about compatibility: thousands of programs were never rebuilt against its next version.

## 23.7 Using it from other languages

An ABI is the contract that lets the library not care who calls it. The same 1.0 library, from four languages.

**C**, with the header (built against 1.0, run here against 1.0):

<!-- run: LD_LIBRARY_PATH=zig-out/v1_0 out/demo -->
```console
$ LD_LIBRARY_PATH=zig-out/v1_0 out/demo
libtab 1.0.0
get colour: blue (ok)
get weight: no such key
entries:
  colour = blue
  shape = round
  size = small
stats: 3 entries, 35 bytes
after del: 2 entries, 23 bytes
allocator calls: 9 allocs, 9 frees
```

`allocator calls: 9 allocs, 9 frees` is the allocator hook at work: the program's own counting functions saw every allocation the library made for it, and every one was released. (Nine is one table, one array of entries, six strings for three keys and values, and one more string for the replacement `blue`.)

**Zig**, without writing a declaration by hand: `build.zig` runs `translate-c` on the header (Chapter 3's `addTranslateC`), and the result is a module. These are the pieces of it that matter:

<!-- run: zig translate-c -lc include/v1_1/tab.h 2>/dev/null | grep -E '^pub (extern fn|const tab_options|const tab_visit_fn|const struct_tab_options)' -->
```console
$ zig translate-c -lc include/v1_1/tab.h 2>/dev/null | grep -E '^pub (extern fn|const tab_options|const tab_visit_fn|const struct_tab_options)'
pub const struct_tab_options = extern struct {
pub const tab_options = struct_tab_options;
pub const tab_visit_fn = ?*const fn (key: [*c]const u8, value: [*c]const u8, user: ?*anyopaque) callconv(.c) c_int;
pub extern fn tab_open(opts: [*c]const tab_options, out: [*c]?*tab_t) c_int;
pub extern fn tab_close(tab: ?*tab_t) void;
pub extern fn tab_put(tab: ?*tab_t, key: [*c]const u8, value: [*c]const u8) c_int;
pub extern fn tab_get(tab: ?*const tab_t, key: [*c]const u8, value: [*c][*c]const u8) c_int;
pub extern fn tab_del(tab: ?*tab_t, key: [*c]const u8) c_int;
pub extern fn tab_count(tab: ?*const tab_t) usize;
pub extern fn tab_foreach(tab: ?*const tab_t, visit: tab_visit_fn, user: ?*anyopaque) c_int;
pub extern fn tab_stats_get(tab: ?*const tab_t, out: [*c]tab_stats) c_int;
pub extern fn tab_strerror(code: c_int) [*c]const u8;
pub extern fn tab_version() [*c]const u8;
```

Note that `tab_t` is `opaque`: the Zig side cannot look inside it either. `consumer/demo.zig` calls `tab_open`, `tab_put`, `tab_foreach` and `tab_count` through that module:

<!-- run: LD_LIBRARY_PATH=zig-out/v1_1 zig-out/bin/demo_zig 2>&1 -->
```console
$ LD_LIBRARY_PATH=zig-out/v1_1 zig-out/bin/demo_zig 2>&1
  colour = green
  shape = round
visited 2, count 2, version 1.1.0
```

**Python**, with `ctypes`. There is no header: the ABI is written out by hand, once, in the program. Everything the C compiler checked for you is now your responsibility: the argument types (`argtypes`), the result type (`restype`; the default is `int`, which silently cuts a 64-bit pointer in half), the structure layout, and keeping the callback object alive while the library might call it:

<!-- run: python3 consumer/demo.py zig-out/v1_1/libtab.so.1 -->
```console
$ python3 consumer/demo.py zig-out/v1_1/libtab.so.1
libtab 1.1.0
get colour: green (ok)
visited: [('colour', 'green'), ('shape', 'round')]
stats: 2 entries, 25 bytes
```

**Rust**, with an `extern "C"` block, also by hand, and a `#[link(name = "tab")]`:

<!-- run: LD_LIBRARY_PATH=zig-out/v1_0 out/demo_rs -->
```console
$ LD_LIBRARY_PATH=zig-out/v1_0 out/demo_rs
libtab 1.0.0
get colour: green
stats: 1 entries, 13 bytes
```

Four languages, one library, no change to it. And two of the four have *no compiler check at all* on the match between their declaration of `tab_stats` and the library's. Keep that in mind for section 23.9.

## 23.8 Versions: what may change, and what the loader checks

Here are the four revisions, as differences between their headers:

<!-- run: diff include/v1_0/tab.h include/v1_1/tab.h | grep '^[<>]' | grep -v 'tab.h -' -->
```console
$ diff include/v1_0/tab.h include/v1_1/tab.h | grep '^[<>]' | grep -v 'tab.h -'
>     size_t max_entries;                     /* since 1.1: 0 = unlimited */
< #define TAB_OPTIONS_INIT { sizeof(tab_options), 0, 0 }
> #define TAB_OPTIONS_INIT { sizeof(tab_options), 0, 0, 0 }
> size_t tab_count(const tab_t *tab);                                  /* since 1.1 */
```

**1.0 → 1.1** adds a function and a field at the *end* of the extensible `tab_options`. Both are compatible changes: old programs do not use either one. This is the usual shape of a compatible release: *things are added, nothing that exists changes*.

<!-- run: diff include/v1_1/tab.h include/v1_2/tab.h | grep '^[<>]' | grep -v 'tab.h -' -->
```console
$ diff include/v1_1/tab.h include/v1_2/tab.h | grep '^[<>]' | grep -v 'tab.h -'
< typedef struct tab_stats { uint32_t entries; uint32_t bytes; } tab_stats;
> typedef struct tab_stats { uint64_t entries; uint64_t bytes; } tab_stats;
```

**1.1 → 1.2** changes `tab_stats` from two 32-bit counters to two 64-bit ones, "so that a very large table can be counted". It is a one-line change and it is an ABI break, and this revision exists to show what happens when it ships under the same soname.

<!-- run: diff include/v1_2/tab.h include/v2_0/tab.h | grep '^[<>]' | grep -v 'tab.h -' -->
```console
$ diff include/v1_2/tab.h include/v2_0/tab.h | grep '^[<>]' | grep -v 'tab.h -'
< int tab_del(tab_t *tab, const char *key);
> int tab_remove(tab_t *tab, const char *key);
```

**1.2 → 2.0** is the honest version of 1.2: the widened `tab_stats` *and* a renamed function, with a new major version and a new soname.

Start with the compatible change. A program built against 1.1 that uses `tab_count`, run against a 1.0 library:

<!-- run: LD_LIBRARY_PATH=zig-out/v1_1 out/demo11 -->
```console
$ LD_LIBRARY_PATH=zig-out/v1_1 out/demo11
libtab 1.1.0
put a: ok
put b: ok
put c: table is full
count: 2
```

<!-- run[1]: LD_LIBRARY_PATH=zig-out/v1_0 out/demo11 -->
```console
$ LD_LIBRARY_PATH=zig-out/v1_0 out/demo11
out/demo11: zig-out/v1_0/libtab.so.1: version `TAB_1.1' not found (required by out/demo11)
```

The second run never gets as far as `main`. The loader refused it, with a message that says exactly what is wrong: the program needs the version node `TAB_1.1` of `libtab.so.1`, and this library does not have one. Where does the program record that? In a *version needs* section, which `readelf -V` prints, and which the compiler and linker filled in from the library the program was linked against:

<!-- run: readelf -V out/demo | sed -n '/Version needs/,$p' | grep -A1 libtab -->
```console
$ readelf -V out/demo | sed -n '/Version needs/,$p' | grep -A1 libtab
  000000: Version: 1  File: libtab.so.1  Cnt: 1
  0x0010:   Name: TAB_1.0  Flags: none  Version: 3
```

`out/demo` was linked against 1.0, so it needs only `TAB_1.0`, and the loader accepts it with 1.0, 1.1 and 1.2 (whether it then *behaves* is the question of the next section). `out/demo11` uses `tab_count`, which lives in `TAB_1.1`, so it needs `TAB_1.1`. The program records the *oldest* node that has everything it uses. That is the mechanism: **the version node is a promise the loader can check**, so that an "old library, new program" mistake becomes a clear message at start-up rather than a crash in the middle.

```text
   starting  out/demo   (needs: libtab.so.1, version TAB_1.0)
        |
        v
   1. is there a file whose SONAME is libtab.so.1 on the search path?   no -> "cannot open shared object file"
        |  yes
        v
   2. does it define every version node the program needs (TAB_1.0)?    no -> "version `TAB_1.x' not found"
        |  yes
        v
   3. is every symbol the program imports defined in it?                no -> "undefined symbol: ..."
        |  yes
        v
   run main   <-- nothing has checked the SIZE or LAYOUT of any structure
```

Which node and which library did each of the program's calls end up in? `LD_DEBUG=bindings` (Chapter 9) records it:

<!-- run: cat out/trace_v1_1.txt -->
```console
$ cat out/trace_v1_1.txt
tab_close TAB_1.0
tab_del TAB_1.0
tab_foreach TAB_1.0
tab_get TAB_1.0
tab_open TAB_1.0
tab_put TAB_1.0
tab_stats_get TAB_1.0
tab_strerror TAB_1.0
tab_version TAB_1.0
```

Every `tab_` function was bound to the `libtab.so.1` found through `LD_LIBRARY_PATH`, each with its version node.

## 23.9 An ABI break, demonstrated

`stats_demo.c` was written against 1.1. It puts a `tab_stats` on its stack, right in front of a guard value, and asks the library to fill it in:

<!-- listing: consumer/stats_demo.c:5-15 -->
```c
int main(void)
{
    tab_t *t = NULL;
    tab_open(NULL, &t);
    tab_put(t, "k", "value");                          /* 2 + 6 = 8 bytes of text in the table */
    struct { tab_stats st; uint64_t guard; } g = { { 0, 0 }, 0x1111111111111111ull };
    tab_stats_get(t, &g.st);
    printf("libtab %s: entries %u, bytes %u, guard %#llx\n", tab_version(), g.st.entries, g.st.bytes, (unsigned long long)g.guard);
    tab_close(t);
    return 0;
}
```

Against 1.1, it works:

<!-- run: LD_LIBRARY_PATH=zig-out/v1_1 out/stats_demo -->
```console
$ LD_LIBRARY_PATH=zig-out/v1_1 out/stats_demo
libtab 1.1.0: entries 1, bytes 8, guard 0x1111111111111111
```

Against 1.2, the *same program, not rebuilt*, with the library file replaced:

<!-- expect: LD_LIBRARY_PATH=zig-out/v1_2 out/stats_demo | grep -c 'bytes 0' => 1 -->
<!-- run: LD_LIBRARY_PATH=zig-out/v1_2 out/stats_demo -->
```console
$ LD_LIBRARY_PATH=zig-out/v1_2 out/stats_demo
libtab 1.2.0: entries 1, bytes 0, guard 0x8
```

```text
   main's stack frame (the consumer's view: tab_stats = 8 bytes)      what 1.2 wrote (tab_stats = 16 bytes)
   +-------------------------------+ low address
   | g.st.entries  (4 bytes)       | <---------------------------------- entries  (8 bytes, = 1)
   | g.st.bytes    (4 bytes)       |                                      (the upper half of entries: 0)
   +-------------------------------+
   | g.guard       (8 bytes)       | <---------------------------------- bytes    (8 bytes, = 8)
   +-------------------------------+ high address
   the program reads bytes from offset 4 (0) and the guard from offset 8 (8)
```

Look at it carefully. The loader had no complaint (same soname, every function present, every version node present). The program ran to the end. And it printed a wrong answer, `bytes 0`, and its guard variable, which nothing in the program ever wrote to, now holds `0x8`. The library believed `tab_stats` was 16 bytes and wrote both counters into it; the program had allocated 8. The first 8-byte value (`entries`, 1) landed in the right place by luck, because a little-endian machine puts the low half of a 64-bit number where a 32-bit number would be, and the second counter overran into the guard. With a different stack layout the overrun could have landed on something far worse. This is how a silent ABI break presents: not as a crash with a message, but as wrong data in a place that has nothing to do with the cause.

The honest way to ship that change is a major version with a new soname:

```text
   out/demo wants libtab.so.1                       libtab 2.0 is named libtab.so.2

   $ LD_LIBRARY_PATH=zig-out/v2_0 out/demo
   out/demo: error while loading shared libraries: libtab.so.1: cannot open shared object file
```

<!-- expect: LD_LIBRARY_PATH=zig-out/v2_0 out/demo 2>&1 | grep -c 'cannot open shared object file' => 1 -->

The old program does not find a `libtab.so.1` and refuses to start. That is the soname doing its only job. And if someone *forces* the issue, by copying 2.0 to the name `libtab.so.1`, the version nodes catch it, because 2.0 has no `TAB_1.0`:

<!-- run[1]: LD_LIBRARY_PATH=out/lie20 out/demo 2>&1 -->
```console
$ LD_LIBRARY_PATH=out/lie20 out/demo 2>&1
out/demo: out/lie20/libtab.so.1: version `TAB_1.0' not found (required by out/demo)
```

Two layers of protection, then. The soname protects against the whole library changing. The version nodes protect against one symbol changing. **Neither protects against a change in the layout of a structure under an unchanged name.** For that the maintainers need a tool, and that is the next section.

## 23.10 A tool that checks an ABI

Real projects use tools such as `libabigail`'s `abidiff` for this, which compares the debug information of two builds. Ours is `abicheck.py`, a short script, and it compares three things between two revisions: the soname, the exported symbols with their version nodes, and the layout of the public structures as each header describes it (it compiles `consumer/abi_layout.c` against each header and reads the sizes and offsets the compiler computed). Compatible, first:

<!-- run: python3 abicheck.py v1_0 v1_1 -->
```console
$ python3 abicheck.py v1_0 v1_1
v1_0 (libtab.so.1) -> v1_1 (libtab.so.1)
  added: tab_count (TAB_1.1)
  added layout item: tab_options.max_entries.offset 24
  verdict: compatible (new symbols: bump the minor version)
```

(`tab_options.size` grew, but `tab_options` begins with `size`, so growth at the end is allowed by design; the script knows which structures are extensible.) The mistaken release:

<!-- run[1]: python3 abicheck.py v1_1 v1_2 -->
```console
$ python3 abicheck.py v1_1 v1_2
v1_1 (libtab.so.1) -> v1_2 (libtab.so.1)
  BREAK: layout changed: tab_stats.bytes.offset 4 -> 8
  BREAK: layout changed: tab_stats.size 8 -> 16
  verdict: INCOMPATIBLE and the soname is still libtab.so.1: nothing warns the consumers
```

Exit status 1: a break that the soname does not announce. The honest release:

<!-- run: python3 abicheck.py v1_1 v2_0 -->
```console
$ python3 abicheck.py v1_1 v2_0
v1_1 (libtab.so.1) -> v2_0 (libtab.so.2)
  BREAK: symbol tab_close moved from version TAB_1.0 to TAB_2.0
  BREAK: symbol tab_count moved from version TAB_1.1 to TAB_2.0
  BREAK: symbol removed: tab_del
  BREAK: symbol tab_foreach moved from version TAB_1.0 to TAB_2.0
  BREAK: symbol tab_get moved from version TAB_1.0 to TAB_2.0
  BREAK: symbol tab_open moved from version TAB_1.0 to TAB_2.0
  BREAK: symbol tab_put moved from version TAB_1.0 to TAB_2.0
  BREAK: symbol tab_stats_get moved from version TAB_1.0 to TAB_2.0
  BREAK: symbol tab_strerror moved from version TAB_1.0 to TAB_2.0
  BREAK: symbol tab_version moved from version TAB_1.0 to TAB_2.0
  BREAK: layout changed: tab_stats.bytes.offset 4 -> 8
  BREAK: layout changed: tab_stats.size 8 -> 16
  added: tab_remove (TAB_2.0)
  verdict: incompatible, announced by the soname change libtab.so.1 -> libtab.so.2
```

It reports a long list of breaks, but exits 0, because the soname changed from `libtab.so.1` to `libtab.so.2`: whoever installs 2.0 gets a library with a different name, and no old program picks it up by accident.

```text
   a release is ...                                      what you change
   compatible (same soname)         add a function (new version node, bump the minor number)
                                    add a field at the END of a size-prefixed structure
   incompatible (new soname)        remove or rename a function; change a layout or a signature;
                                    change what a result means
   incompatible AND same soname     <- the one that must never happen, and the one abicheck exists for
```

Keep the tool in the release process: run it between the last release and the candidate, and treat exit status 1 as a failed test. It would have stopped 1.2.

## 23.11 Milestone: libtab and its checker

The deliverable of the chapter is two things you can reuse. `libtab`, a library with a C ABI whose interface is a written list (`maps/*.map`), whose header documents every pointer's owner, and whose public structure can grow; and `abicheck.py`, which fails when a release changes something it should not. `make test` runs the Zig unit tests, builds and runs the consumers in four languages against four revisions, runs the solutions checker, and checks every number and listing in this chapter against the real programs.

## 23.12 Guided exercises

Each has a solution in `book_003/exercises/solutions/ch23/` (try it first).

1. **Audit the interface.** List the symbols `leak_nomap` exports. Which one is not in `tab.h`? Which tool output proves that the version script hides it? Write down, in two sentences, why a debugging helper must not be exported under a stable soname.
2. **A consumer.** Write `wordcount.c` against the 1.0 header: read words from standard input, count each with the table (store the count as a decimal string), print `word count` lines in first-seen order. It must follow the borrowed-pointer rule (copy a value before the next `tab_put`). Check it against `sort | uniq -c`.
3. **Break the rule on purpose.** `tab_get` returns a borrowed pointer. Write a short program that keeps one across a `tab_put` that replaces the same key, then prints it. Run it under `gcc -fsanitize=address` and read the report. Then fix the program.
4. **Predict, then check.** For each ordered pair of the four revisions (twelve pairs, from an older to a newer one and the other way), decide whether a program built against the first one runs correctly against the second. Then ask `abicheck.py` about the six older-to-newer pairs and confirm the soname column.
5. **Read the convention.** Add to `callconv.zig` a function `make_mixed(a: u64, x: f64)` that returns an `extern struct { n: u64, x: f64 }`, and find out from the disassembly which registers carry the two halves of the result. Name the rule of the psABI (section 3.2.3) that makes it so.
6. **Hand-written declarations.** Write the Python `Stats` class twice: with two 32-bit and two 64-bit fields. Run each against the 1.1 and 1.2 libraries. Which of the four combinations is correct, which one corrupts, and which one merely misreads?

## 23.13 Independent challenge

Release **1.3** of `libtab` with one new function, `tab_clear(tab_t *)` (removes every entry, keeps the table), as a *compatible* change: header, a new version node `TAB_1.3` in the map, the code. Build it, show `abicheck.py` agrees that 1.1 → 1.3 is compatible, show that the 1.0 consumer `out/demo` still runs against it, and show that a program that uses `tab_clear` refuses to run against 1.1 with a message that names `TAB_1.3`.

## 23.14 Documentation exercise

Find in the GNU linker manual ([`reference/manuals/gnu/ld.pdf`](../../../reference/manuals/gnu/ld.pdf), the `VERSION` command) what `local: *;` does and what the `TAB_1.1 { ... } TAB_1.0;` syntax means. Then verify, with `readelf -V` on `zig-out/v1_1/libtab.so.1.1.0`, that your reading is right: in particular, what the "dependency" at the end of the second node corresponds to in the output. The solution quotes the section, states the answer and shows the command.

## 23.15 Summary

- A library's *API* is what the programmer sees; its *ABI* is what a loaded binary depends on. A header change you rebuild for breaks loudly; an ABI change you do not rebuild for breaks silently.
- Design the interface to be able to grow: opaque handles, a size field at the front of option structures, error codes, a `void *user` with every callback, allocator hooks, and an owner written down for every pointer.
- In Zig, `export fn ... callconv(.c)` and `extern struct` give the C ABI; a version script makes the exported list explicit and hides everything else.
- A compatible release adds things (new function in a new version node, new field at the end of a size-prefixed structure). Changing the layout, the meaning or the name of anything that exists is incompatible and needs a new soname.
- The loader checks the soname and the version nodes; nothing checks the layout of a structure. A tool such as `abicheck.py` (or `abidiff`) has to.
- ctypes and `extern "C"` declarations are the ABI written by hand: nothing checks them either.

## 23.16 What to carry forward

[Chapter 24](../24-runtimes/README.md) looks at the library every program already links to without asking: the *runtime*, and what happens before `main`. Chapter 25 compiles a small language to code that calls a C-ABI library, and Project 6 asks you to ship a reusable component of your own with the discipline of this chapter: a public header, a version script, a size-prefixed option structure and an ABI check in the tests.
