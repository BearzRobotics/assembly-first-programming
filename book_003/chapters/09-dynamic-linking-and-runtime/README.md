# Chapter 9 — Dynamic Linking and Runtime Behavior

<!-- diagrams: 7 -->

Chapter 8 ended with a loader that starts a dynamically linked program by loading the interpreter, `ld-linux-x86-64.so.2`, and jumping to *its* entry point. This chapter is about what that interpreter does with the control it was given: it finds the shared libraries the program needs, maps them, decides which definition each undefined symbol means, patches the addresses that could not be known at link time, runs the libraries' initializers, and only then jumps to the program. You will build a shared library in Zig, a program that uses it, a program that loads libraries by name at run time, a library that interposes on another's functions, and a tool that looks inside a running program's jump tables. Every claim about what the dynamic loader does is checked against the glibc 2.43 `ld.so` of this machine with its own debugging switch, `LD_DEBUG`.

**Prerequisites.** [Chapter 8](../08-executable-loading/README.md) (the interpreter, `AT_BASE`, the auxiliary vector), [Book 2, Chapter 16](../../../book_002/chapters/16-linking-and-runtime-resolution/README.md) (the same machinery studied from the outside: PLT, GOT, `LD_PRELOAD`), and [Book 2, Chapter 14](../../../book_002/chapters/14-elf-internals/README.md) for the file structures. Book 2 took programs apart; here you build both sides.

**By the end of this chapter you can**

- build a shared library with a stable C ABI in Zig, with a soname, constructors and destructors;
- say which library a symbol will come from, and prove it with `LD_DEBUG=bindings`;
- explain relocations (`RELATIVE`, `GLOB_DAT`, `JUMP_SLOT`) and watch lazy binding rewrite a GOT slot;
- interpose on a function with `LD_PRELOAD` and `RTLD_NEXT`;
- predict where a library will be found, from `RUNPATH`, `LD_LIBRARY_PATH` and the system directories;
- load and unload a library at run time with `dlopen`, `dlsym` and `dlclose`;
- say what an ABI break is, show one, and say what a soname does about it;
- inspect a program's runtime dependencies without running it.

Everything builds with `make` (the first `zig build` in this directory is slow: Zig builds stubs for the C library it links against). `zig version` must print:

<!-- expect: zig version => 0.17.1 -->
<!-- run: zig version -->
```console
$ zig version
0.17.1
```

## 9.1 What the dynamic loader does

A dynamically linked executable is incomplete on purpose. It names the functions it needs from other files (its undefined symbols) and the files those probably live in (its `DT_NEEDED` entries), and leaves the rest to run time. The work, in the order the interpreter does it:

```text
 the interpreter starts (entered by the kernel, or by eload of Chapter 8; AT_PHDR locates the program)
   |
   |  1. read the program's dynamic section: DT_NEEDED, DT_RUNPATH, DT_SYMTAB, the relocations ...
   |  2. for each DT_NEEDED name: SEARCH (9.7), open, map; read ITS DT_NEEDED too: a graph of objects
   |  3. build the symbol SCOPE: the program, then LD_PRELOAD libraries, then the libraries in order
   |  4. RELOCATE each object (9.5): fix every address that depends on where things were mapped or
   |        on what a name means; RELATIVE and GLOB_DAT now, JUMP_SLOT at first use (unless BIND_NOW)
   |  5. run the INITIALIZERS: dependencies first, the program last (9.10)
   |  6. jump to the program's entry point (AT_ENTRY)
   v
 the program's _start -> main ...; at exit the finalizers run in the reverse order
```

None of this is visible to a program that works. The rest of the chapter makes it visible.

## 9.2 A shared library in Zig

`libgreet` is a library with three exported things: a function that reports the interface version, a function that builds a greeting, and a counter variable. It also has a constructor and a destructor. It is written in Zig with the C calling convention (`callconv(.c)`: the System V rules of Book 1, Chapter 9, so that any language can call it) and no C library: it writes with raw system calls, which is why it has no dependencies of its own.

<!-- listing: src/libgreet.zig:8-25 -->
```zig
pub export var greet_calls: u32 = 0;

pub export fn greet_version() callconv(.c) u32 {
    return options.abi;
}

/// Version 1 of the interface passes a Config of one field; version 2 added a second field.
pub const Config = if (options.abi == 1)
    extern struct { verbosity: u32 }
else
    extern struct { verbosity: u32, flags: u32 };

/// Write "hello, NAME" (and, in version 2, the flags) into buf; returns the length written.
pub export fn greet(cfg: *const Config, buf: [*]u8, len: usize, name: [*:0]const u8) callconv(.c) usize {
    greet_calls += 1;
    const out = buf[0..len];
    const n = name_len(name);
    var w: std.Io.Writer = .fixed(out);
```

Build option `abi` selects interface 1 or 2 (they differ in the `Config` struct; section 9.9). `zig build` makes both, in `zig-out/v1/` and `zig-out/v2/`: `libgreet.so.1.0.0` with the soname `libgreet.so.1`, and `libgreet.so.2.0.0` with `libgreet.so.2`, plus the symbolic links a linker and a loader use. What the file says about itself:

<!-- run: nm -D --defined-only zig-out/v1/libgreet.so.1.0.0 -->
```console
$ nm -D --defined-only zig-out/v1/libgreet.so.1.0.0
0000000000002ae0 D ctor_entry
0000000000002ad8 D dtor_entry
0000000000001756 T greet
0000000000003c28 B greet_calls
0000000000001a78 T greet_version
```

`T` is code, `B` is zero-initialized data (the counter), `D` is initialized data (the two constructor/destructor array entries, section 9.10). Two things the library does not have: any `U` (undefined) line, because it asks nothing of anybody, and a `NEEDED` entry:

<!-- expect: readelf -d zig-out/v1/libgreet.so.1.0.0 | grep -c NEEDED => 0 -->
<!-- run: readelf -d zig-out/v1/libgreet.so.1.0.0 | grep -E 'NEEDED|SONAME' -->
```console
$ readelf -d zig-out/v1/libgreet.so.1.0.0 | grep -E 'NEEDED|SONAME'
 0x000000000000000e (SONAME)             Library soname: [libgreet.so.1]
```

The **soname** is the name other files record when they are linked against the library. The file is called `libgreet.so.1.0.0`, a program built against it records `libgreet.so.1`, and the loader looks for *that*: the file name carries the full version, the soname the compatibility promise ("any 1.x.y will do"). Section 9.9 shows what happens when the promise is broken.

## 9.3 A program that uses it

`host` was linked against interface 1 of the library, calls `greet_version` and `greet`, and reads the counter:

<!-- listing: src/host.zig:8-23 -->
```zig
extern var greet_calls: u32;

pub fn main(init: std.process.Init) !void {
    var obuf: [512]u8 = undefined;
    var w = std.Io.File.stdout().writer(init.io, &obuf);
    const o = &w.interface;
    try o.print("the library says its interface version is {d}\n", .{greet_version()});
    var line: [128]u8 = undefined;
    // a buffer of 0xAA bytes with the config at its start: whatever the library reads beyond the fields the host knows about is visible
    var cfgbuf: [16]u8 align(8) = @splat(0xAA);
    const cfg: *Config = @ptrCast(@alignCast(&cfgbuf));
    cfg.verbosity = 3;
    const n = greet(cfg, &line, line.len, "world");
    try o.print("{s}\n", .{line[0..n]});
    try o.print("greet_calls (a variable in the library, read through the GOT): {d}\n", .{greet_calls});
    try o.flush();
```

Run it (standard error and standard output merged: the library writes with `write` on descriptor 2 at once, the program's output appears when `main` flushes it at the end):

<!-- expect: ./zig-out/bin/host 2>&1 => libgreet: constructor -->
<!-- run: ./zig-out/bin/host 2>&1 -->
```console
$ ./zig-out/bin/host 2>&1
libgreet: constructor (runs when the library is loaded)
the library says its interface version is 1
hello, world (verbosity 3)
greet_calls (a variable in the library, read through the GOT): 1
libgreet: destructor (runs when the library is unloaded or the program exits)
```

How did the program find the library? Not through its name: through its dynamic section.

<!-- run: readelf -d zig-out/bin/host | grep -E 'NEEDED|RUNPATH' -->
```console
$ readelf -d zig-out/bin/host | grep -E 'NEEDED|RUNPATH'
 0x0000000000000001 (NEEDED)             Shared library: [libm.so.6]
 0x0000000000000001 (NEEDED)             Shared library: [libc.so.6]
 0x0000000000000001 (NEEDED)             Shared library: [ld-linux-x86-64.so.2]
 0x0000000000000001 (NEEDED)             Shared library: [libgreet.so.1]
 0x000000000000001d (RUNPATH)            Library runpath: [$ORIGIN/../v1]
```

Four `NEEDED` entries (the first three are what Zig adds when it links the C library: `libm`, `libc` and the interpreter itself; a program built by gcc would list `libc.so.6` only) and a `RUNPATH` of `$ORIGIN/../v1`. `$ORIGIN` is a token the loader expands to the directory of the executable, so the library is found relative to the program, wherever the pair is installed. `ldd` asks the loader to print the result of the whole search (I show the paths relative to this directory):

<!-- run: ldd zig-out/bin/host | sed 's/ (0x[0-9a-f]*)//; s/^\t//' | python3 ldfilter.py -->
```console
$ ldd zig-out/bin/host | sed 's/ (0x[0-9a-f]*)//; s/^\t//' | python3 ldfilter.py
linux-vdso.so.1
libm.so.6 => /usr/lib/x86_64-linux-gnu/libm.so.6
libc.so.6 => /usr/lib/x86_64-linux-gnu/libc.so.6
/lib64/ld-linux-x86-64.so.2
libgreet.so.1 => ./zig-out/bin/../v1/libgreet.so.1
```

(`linux-vdso.so.1` is not a file: it is the kernel's `vdso` page, which Chapter 8 passed along in `AT_SYSINFO_EHDR`.) One caution from `ldd(1)`: "you should never employ ldd on an untrusted executable, since this may result in the execution of arbitrary code" (some versions run the program's interpreter on it); `objdump -p FILE | grep NEEDED` is the safe way to see the direct dependencies, and section 9.11 builds a tool that does it without running anything.

## 9.4 Symbol resolution

The program's undefined symbols are the entries of its dynamic symbol table whose section index is `UND`:

<!-- run: readelf --dyn-syms -W zig-out/bin/host | grep greet -->
```console
$ readelf --dyn-syms -W zig-out/bin/host | grep greet
   101: 0000000000000000   341 FUNC    GLOBAL DEFAULT  UND greet
   102: 0000000000000000     4 OBJECT  GLOBAL DEFAULT  UND greet_calls
   103: 0000000000000000    11 FUNC    GLOBAL DEFAULT  UND greet_version
```

They say what the program wants (`greet`, a function; `greet_calls`, an object; `greet_version`). The sizes (341, 4 and 11 bytes) are the sizes the *library* declared: `nm -D -S` on `libgreet.so.1.0.0` says `0x155`, `0x4` and `0xb` for the same three names, so the linker copied them in when it linked the program. They do not say *where* the symbol will come from; the loader decides that when it binds, and `LD_DEBUG=bindings` prints each decision:

<!-- expect: LD_DEBUG=bindings ./zig-out/bin/host 2>&1 | python3 ldfilter.py greet_version => normal symbol `greet_version' -->
<!-- run: LD_DEBUG=bindings ./zig-out/bin/host 2>&1 | python3 ldfilter.py greet "calling init" constructor -->
```console
$ LD_DEBUG=bindings ./zig-out/bin/host 2>&1 | python3 ldfilter.py greet "calling init" constructor
binding file ./zig-out/bin/host [0] to ./zig-out/bin/../v1/libgreet.so.1 [0]: normal symbol `greet_calls'
calling init: ./zig-out/bin/../v1/libgreet.so.1
libgreet: constructor (runs when the library is loaded)
calling init: /lib64/ld-linux-x86-64.so.2
calling init: /usr/lib/x86_64-linux-gnu/libc.so.6
calling init: /usr/lib/x86_64-linux-gnu/libm.so.6
binding file ./zig-out/bin/host [0] to ./zig-out/bin/../v1/libgreet.so.1 [0]: normal symbol `greet_version'
binding file ./zig-out/bin/host [0] to ./zig-out/bin/../v1/libgreet.so.1 [0]: normal symbol `greet'
greet_calls (a variable in the library, read through the GOT): 1
calling fini: ./zig-out/bin/../v1/libgreet.so.1 [0]
libgreet: destructor (runs when the library is unloaded or the program exits)
```

(The output is filtered to the lines that mention `greet`, the initializer call and the constructor's message; `ldfilter.py` removes the process id and shows this directory as `.`.) Read the order: `greet_calls` is bound *before* the library's constructor runs; `greet_version` and `greet` only after it, at the moment `main` first calls each. Why the difference is section 9.5. 

```text
 reference to "greet" from host            search order (the scope)                 first match wins
 -------------------------------------     ------------------------------------     -----------------
 host   (the program itself)       --1-->  does host define greet?  no
 libshim.so   (LD_PRELOAD)         --2-->  does libshim define greet?  yes  (when preloaded)  -> bound here
 libgreet.so.1  (DT_NEEDED)        --3-->  does libgreet define greet?  yes                    -> bound here
 libm.so.6, libc.so.6 ...          --4-->  (never reached for greet)
```

A symbol is looked up in the **scope**: the program itself first, then any `LD_PRELOAD` libraries (section 9.6), then each `NEEDED` library in breadth-first order; the first definition wins. That is why "interposition" works, and why two libraries that define the same name do not conflict but silently shadow one another.

Symbol *versioning* is a second mechanism: glibc's functions carry versions (`getpid@GLIBC_2.2.5` in the relocation listing below), so that glibc can change a function's behaviour without breaking old programs. Our library has none: its interface can only be versioned as a whole, by its soname.

## 9.5 Relocations and lazy binding

A program's code and data contain addresses that cannot be known until load time: where a library was mapped, where a function it imports lives. The **relocation** entries are the work list. The three kinds this program has:

<!-- expect: readelf -rW zig-out/bin/host | grep -c 'R_X86_64_JUMP_SLOT' => 98 -->
<!-- run: readelf -rW zig-out/bin/host | grep -E 'greet|getpid' | awk '{print $3, $5}' -->
```console
$ readelf -rW zig-out/bin/host | grep -E 'greet|getpid' | awk '{print $3, $5}'
R_X86_64_GLOB_DAT greet_calls
R_X86_64_JUMP_SLOT getpid@GLIBC_2.2.5
R_X86_64_JUMP_SLOT greet
R_X86_64_JUMP_SLOT greet_version
```

- `R_X86_64_GLOB_DAT`: "put the address of this *symbol* in this GOT slot". The program reads `greet_calls` through a pointer in the global offset table (GOT), because it does not know where the variable will be; the loader fills the slot when it maps the library, before any code runs.
- `R_X86_64_JUMP_SLOT`: the same for a *function*, but allowed to wait. The call `call greet@plt` goes to a stub in the procedure linkage table (PLT), and the stub jumps through a GOT slot.
- `R_X86_64_RELATIVE` (the library has six; `host` has none, because Zig links an executable at a fixed address by default): "add the load address to the value already in this word", for pointers inside one object, which need no symbol lookup. This is what makes position-independent code work when the whole object slides.

The program has 98 jump slots in all (the count is `98`): Zig's start-up code and standard library import that many C library functions, and `awk` above shows only the three that matter here.

```text
 what each relocation kind patches            who does it, and when
 --------------------------------------      ---------------------------------------------------
 RELATIVE    word := load_base + addend       at load; no symbol involved (pointers inside one object)
 GLOB_DAT    GOT slot := &symbol              at load; the program reads greet_calls through this slot
 JUMP_SLOT   GOT slot := &function            at the first call (lazy), or at load with BIND_NOW
```

Lazy binding means the JUMP_SLOT entries are not resolved at start-up. The slot initially points *back into the PLT*:

```text
 call greet@plt   (in the program's code)

 .plt (code)                                .got.plt (data, writable with lazy binding)
 greet@plt:                                 GOT[greet]
     endbr64                                  at the start:        address of PLT0
     mov  r11d, 0x61   (the slot's index)     after the first call: address of greet
     jmp  [GOT[greet]] ----------------------------+
 PLT0:                                             |  first call: goes to PLT0
     endbr64                                       |
     push r11 ; push [GOT+8]  (the link map)  <----+
     jmp  [GOT+16] --> _dl_runtime_resolve in ld.so: find "greet", write GOT[greet], jump to it

 second call and later:   jmp [GOT[greet]]  ------------------->  greet, in libgreet.so.1
```

I read this off the binary (`objdump -d -j .plt`; Zig's linker, `lld`, writes the variant for processors with IBT, `endbr64`, and passes the index in `r11`; gcc's `ld` writes a slightly different stub) and off the file (`objdump -s -j .got.plt`: every slot starts as `0x1028030`, the address of PLT0). It matters because it costs: a program that imports a hundred functions and uses ten resolves ten, and pays for ten lookups, only when they are first called.

`gotwalk` is a program that looks at its own jump slots. It finds its own dynamic section through `dl_iterate_phdr`, walks the `JUMP_SLOT` relocations and prints for the three symbols you name where the GOT slot points: still inside the program (the PLT, not resolved yet), or already in some library. It calls `greet_version` and `greet`, once each, and looks again after each call. (`getpid` is imported by the program's start-up code and never called, which makes it the control.)

<!-- listing: src/gotwalk.zig:29-45 -->
```zig
fn callback(info: *c.dl_phdr_info, _: usize, data: ?*anyopaque) callconv(.c) c_int {
    const st: *State = @ptrCast(@alignCast(data));
    const bias = info.addr;
    var dynamic: ?[*]const Dyn = null;
    var lo: u64 = std.math.maxInt(u64);
    var hi: u64 = 0;
    for (info.phdr[0..info.phnum]) |p| {
        if (p.type == .DYNAMIC) dynamic = @ptrFromInt(bias + p.vaddr);
        if (p.type == .LOAD) {
            lo = @min(lo, bias + p.vaddr);
            hi = @max(hi, bias + p.vaddr + p.memsz);
        }
    }
    var jmprel: u64 = 0;
    var size: u64 = 0;
    var symtab: u64 = 0;
    var strtab: u64 = 0;
```

<!-- run: ./zig-out/bin/gotwalk 2>&1 -->
```console
$ ./zig-out/bin/gotwalk 2>&1
libgreet: constructor (runs when the library is loaded)
jump slots at the start of main:
  getpid         slot -> inside the program (the PLT stub: not resolved yet)
  greet          slot -> inside the program (the PLT stub: not resolved yet)
  greet_version  slot -> inside the program (the PLT stub: not resolved yet)
calling greet_version(): 1
after the first call:
  getpid         slot -> inside the program (the PLT stub: not resolved yet)
  greet          slot -> inside the program (the PLT stub: not resolved yet)
  greet_version  slot -> resolved, in libgreet.so.1
calling greet(): hello, slots (verbosity 1)
after the second call:
  getpid         slot -> inside the program (the PLT stub: not resolved yet)
  greet          slot -> resolved, in libgreet.so.1
  greet_version  slot -> resolved, in libgreet.so.1
libgreet: destructor (runs when the library is unloaded or the program exits)
```

The slots are rewritten exactly when the first call happens, one at a time, and `getpid` stays a stub forever because nobody asks. With the environment variable `LD_BIND_NOW=1` (or a program linked with `-z now`, which sets `BIND_NOW` in its dynamic section; many distributions build everything that way for security reasons, which is why this program was linked with `-z lazy` for the demonstration: `readelf -d /usr/bin/ls` on this machine shows `FLAGS BIND_NOW`, and `host` has no `FLAGS` entry) the loader resolves every slot before `main`:

<!-- run: LD_BIND_NOW=1 ./zig-out/bin/gotwalk 2>&1 | sed -n 1,6p -->
```console
$ LD_BIND_NOW=1 ./zig-out/bin/gotwalk 2>&1 | sed -n 1,6p
libgreet: constructor (runs when the library is loaded)
jump slots at the start of main:
  getpid         slot -> resolved, in libc.so.6
  greet          slot -> resolved, in libgreet.so.1
  greet_version  slot -> resolved, in libgreet.so.1
calling greet_version(): 1
```

That the GOT slot is *writable* at run time is itself a security fact: an attacker who can write one pointer can redirect every later call through it. Full RELRO (linking with `-z relro -z now`) makes the GOT read-only after the loader is done, and it requires binding everything at start-up. Chapter 26 returns to it.

## 9.6 Interposition: replacing a function without touching the program

The loader searches `LD_PRELOAD` libraries *before* the libraries the program asked for, so a preloaded library can define a function with the same name as one in `libgreet` and every call in the program will go there. `libshim.so` defines two: it replaces `greet_version` completely, and wraps `greet`, calling the original through `dlsym(RTLD_NEXT, "greet")`, which means "the next definition after mine in the search order".

<!-- listing: src/shim.zig:16-27 -->
```zig
pub export fn greet_version() callconv(.c) u32 {
    say("shim: greet_version() was replaced\n");
    return 99;
}

pub export fn greet(cfg: *const Config, buf: [*]u8, len: usize, name: [*:0]const u8) callconv(.c) usize {
    say("shim: greet() called, passing it on\n");
    const real: GreetFn = @ptrCast(@alignCast(dlsym(RTLD_NEXT, "greet") orelse return 0));
    return real(cfg, buf, len, name);
}
```

<!-- run: LD_PRELOAD=./zig-out/lib/libshim.so ./zig-out/bin/host 2>&1 -->
```console
$ LD_PRELOAD=./zig-out/lib/libshim.so ./zig-out/bin/host 2>&1
libgreet: constructor (runs when the library is loaded)
shim: greet_version() was replaced
shim: greet() called, passing it on
the library says its interface version is 99
hello, world (verbosity 3)
greet_calls (a variable in the library, read through the GOT): 1
libgreet: destructor (runs when the library is unloaded or the program exits)
```

The program, which was not modified or rebuilt, now reports interface version 99 and went through the wrapper for `greet`. `LD_PRELOAD` is a standard way to replace `malloc` or to fake the clock for a test, and it is also how a malicious library works (I only built the shim above): `LD_PRELOAD` is an input to the program that the program cannot see. That is why the loader ignores it in **secure-execution mode** (`AT_SECURE`, the entry you looked at in Chapter 8's documentation exercise; `ld.so(8)` lists `LD_PRELOAD`, `LD_LIBRARY_PATH` and `LD_DEBUG` among the variables it voids). Interposition has a limit that matters: it only affects calls that go *through* the PLT or GOT. Whether a call from one function of a library to another does depends on how the library was compiled and linked (symbol visibility, `-Bsymbolic`, `-fno-semantic-interposition`); I did not test that here.

## 9.7 Where libraries are found

```text
 dependency "libgreet.so.1"  (no slash in the name)
   |
   +--> 1. DT_RPATH        (only if the program has no DT_RUNPATH)
   +--> 2. LD_LIBRARY_PATH (not in secure-execution mode)
   +--> 3. DT_RUNPATH      ($ORIGIN = the directory of the program; direct dependencies only)
   +--> 4. /etc/ld.so.cache
   +--> 5. the default directories: /lib/x86_64-linux-gnu, /usr/lib/x86_64-linux-gnu, /lib, /usr/lib
   |
   +--> not found anywhere: "error while loading shared libraries: ...", exit status 127
```

`ld.so(8)` gives the order for a dependency name that contains no slash: (1) `DT_RPATH`, but only if there is no `DT_RUNPATH`; (2) `LD_LIBRARY_PATH` (ignored in secure-execution mode); (3) `DT_RUNPATH` (and only for the program's *direct* dependencies, unlike `RPATH`, which applied to the whole tree); (4) the cache `/etc/ld.so.cache`, built by `ldconfig` from `/etc/ld.so.conf`; (5) the default directories `/lib` and `/usr/lib` (here `/lib/x86_64-linux-gnu` and `/usr/lib/x86_64-linux-gnu` come first). `LD_DEBUG=libs` shows the search. To make it interesting I copied `host` to a directory where `$ORIGIN/../v1` leads nowhere (`out/moved/bin/host`):

<!-- run[127]: ./out/moved/bin/host -->
```console
$ ./out/moved/bin/host
./out/moved/bin/host: error while loading shared libraries: libgreet.so.1: cannot open shared object file: No such file or directory
```

Status 127 and a one-line error that every Linux user has met. The search that produced it (the long lists of `glibc-hwcaps` subdirectories, which the loader tries first in every directory for processors that support the newer x86-64 instruction-set levels, are removed from the output; they are there in the real one):

<!-- run: LD_DEBUG=libs ./out/moved/bin/host 2>&1 | python3 ldfilter.py "RUNPATH" "system search path" "find library=libgreet" | sed -E 's#[^:[:space:]]*/glibc-hwcaps/[^:[:space:]]*:?##g' -->
```console
$ LD_DEBUG=libs ./out/moved/bin/host 2>&1 | python3 ldfilter.py "RUNPATH" "system search path" "find library=libgreet" | sed -E 's#[^:[:space:]]*/glibc-hwcaps/[^:[:space:]]*:?##g'
 search ./out/moved/bin/../v1		(RUNPATH from file ./out/moved/bin/host)
find library=libgreet.so.1 [0]; searching
 search /lib/x86_64-linux-gnu:/usr/lib/x86_64-linux-gnu:/lib:/usr/lib		(system search path)
```

The program's `RUNPATH` pointed at `out/moved/v1`, which does not exist; then the system directories (the cache has no `libgreet`; if it had, it would be consulted between the two), and failure. Now the variable, which comes *before* `RUNPATH`:

<!-- run: LD_DEBUG=libs LD_LIBRARY_PATH=out/lie ./out/moved/bin/host 2>&1 | python3 ldfilter.py "trying file" "calling init" -->
```console
$ LD_DEBUG=libs LD_LIBRARY_PATH=out/lie ./out/moved/bin/host 2>&1 | python3 ldfilter.py "trying file" "calling init"
  trying file=out/lie/glibc-hwcaps/x86-64-v4/libm.so.6
  trying file=out/lie/glibc-hwcaps/x86-64-v3/libm.so.6
  trying file=out/lie/glibc-hwcaps/x86-64-v2/libm.so.6
  trying file=out/lie/libm.so.6
  trying file=./out/moved/bin/../v1/glibc-hwcaps/x86-64-v4/libm.so.6
  trying file=./out/moved/bin/../v1/glibc-hwcaps/x86-64-v3/libm.so.6
  trying file=./out/moved/bin/../v1/glibc-hwcaps/x86-64-v2/libm.so.6
  trying file=./out/moved/bin/../v1/libm.so.6
  trying file=/usr/lib/x86_64-linux-gnu/libm.so.6
  trying file=out/lie/glibc-hwcaps/x86-64-v4/libc.so.6
  trying file=out/lie/glibc-hwcaps/x86-64-v3/libc.so.6
  trying file=out/lie/glibc-hwcaps/x86-64-v2/libc.so.6
  trying file=out/lie/libc.so.6
  trying file=/usr/lib/x86_64-linux-gnu/libc.so.6
  trying file=out/lie/glibc-hwcaps/x86-64-v4/libgreet.so.1
  trying file=out/lie/glibc-hwcaps/x86-64-v3/libgreet.so.1
  trying file=out/lie/glibc-hwcaps/x86-64-v2/libgreet.so.1
  trying file=out/lie/libgreet.so.1
calling init: out/lie/libgreet.so.1
calling init: /lib64/ld-linux-x86-64.so.2
calling init: /usr/lib/x86_64-linux-gnu/libc.so.6
calling init: /usr/lib/x86_64-linux-gnu/libm.so.6
```

`out/lie/` contains one file, named `libgreet.so.1`. It was found at once. (What it really is, and why it is called `lie`, is the next sections but one.) Two practical points. First, a `RUNPATH` with `$ORIGIN` is how a relocatable package (a program and its libraries in one directory tree) is built; an absolute `RUNPATH` bakes the build machine's layout into the file. Second, `LD_LIBRARY_PATH` is an input from the environment and wins over what the program says: convenient when debugging, and a way to make a program load something other than its authors intended, which is why setuid programs ignore it.

## 9.8 Loading at run time: `dlopen`

A program does not have to list its libraries at link time. `dlopen(path)` asks the loader to do steps 2 to 5 of section 9.1 for one more library, `dlsym(handle, name)` looks a symbol up in it (the same scope rules, now rooted at that library), and `dlclose` releases it, running its destructors if it was the last user. `loadhost` is a 40-line program around Zig's `std.DynLib`; I read `lib/std/dynamic_library.zig` to be sure what it does with libc linked: it calls `dlopen` with `RTLD_LAZY`, `dlsym` and `dlclose`. (Without libc, `std.DynLib` is a different implementation, `ElfDynLib`, written in Zig, which maps and relocates an ELF library itself, the way section 9.1 describes. I did not test it.)

<!-- listing: src/loadhost.zig:18-37 -->
```zig
    try w.writeAll("before dlopen\n");
    try w.flush();
    var lib = std.DynLib.open(args[1]) catch {
        try w.print("dlopen failed: {s}\n", .{std.mem.span(std.c.dlerror() orelse "?")});
        try w.flush();
        std.process.exit(1);
    };
    try w.writeAll("after dlopen\n");
    try w.flush();
    const g = lib.lookup(GreetFn, "greet") orelse {
        try w.writeAll("no symbol greet\n");
        try w.flush();
        std.process.exit(1);
    };
    var buf: [128]u8 = undefined;
    const cfg: Config = .{ .verbosity = 2, .flags = 0xf };
    const n = g(&cfg, &buf, buf.len, "dlopen");
    try w.print("{s}\n", .{buf[0..n]});
    try w.writeAll("before dlclose\n");
    try w.flush();
```

<!-- run: ./zig-out/bin/loadhost zig-out/v2/libgreet.so.2 -->
```console
$ ./zig-out/bin/loadhost zig-out/v2/libgreet.so.2
before dlopen
after dlopen
hello, dlopen (verbosity 2, flags 0xf)
before dlclose
after dlclose
libgreet: constructor (runs when the library is loaded)
libgreet: destructor (runs when the library is unloaded or the program exits)
```

Note the order. The constructor runs inside `dlopen`, before it returns; the destructor runs inside `dlclose`. And `loadhost` was built knowing nothing about libgreet: it passed a `Config` with two fields, matching *interface 2*, so it must be run with the version-2 library; handing it version 1 is the topic of the next section. A failed load is an ordinary return value, with a message from `dlerror`:

<!-- run[1]: ./zig-out/bin/loadhost /nonexistent.so -->
```console
$ ./zig-out/bin/loadhost /nonexistent.so
before dlopen
dlopen failed: /nonexistent.so: cannot open shared object file: No such file or directory
```

## 9.9 ABI compatibility

The **API** is what the source code says: function names, argument types. The **ABI** is what the compiled code depends on: symbol names, calling convention, the *layout of every structure* passed between the two sides, the meaning of every constant. 

```text
 the 16 bytes the host allocated and filled with 0xAA, with its idea of Config at the start

 interface 1 (what host believes)       +-----------+---------------------------------------+
                                        | verbosity |  0xAA ...  (not part of Config)       |
 offset                                 | 4 bytes   |                                       |
                                        +-----------+---------------------------------------+
 interface 2 (what the library reads)   | verbosity |  flags    |  0xAA ...                 |
                                        | 3         |  0xAAAAAAAA  <- read past the host's field
                                        +-----------+-----------+
```

An update that keeps the API and changes the ABI breaks every program that was compiled before it, silently, because nothing checks the layout at run time. We built exactly that on purpose. Interface 1 passes `struct Config { verbosity }` to `greet`; interface 2 added a field: `struct Config { verbosity, flags }`, and its `greet` reads both.

`host` was compiled against interface 1 in spirit (it sets one field), though for the demonstration its configuration lives in a 16-byte buffer filled with `0xAA`, so that anything the library reads past the field the host wrote is visible. The honest library, interface 1, gives:

<!-- expect: ./zig-out/bin/host 2>&1 => hello, world (verbosity 3) -->

`out/lie/libgreet.so.1` is the *version-2 library under the version-1 file name*: the situation after a maintainer changes a structure and forgets to change the soname. `host` asks for `libgreet.so.1`, the loader finds a file with that name, and:

<!-- expect: LD_LIBRARY_PATH=out/lie ./out/moved/bin/host 2>&1 => flags 0xaaaaaaaa -->
<!-- run: LD_LIBRARY_PATH=out/lie ./out/moved/bin/host 2>&1 | grep -v -E 'constructor|destructor' -->
```console
$ LD_LIBRARY_PATH=out/lie ./out/moved/bin/host 2>&1 | grep -v -E 'constructor|destructor'
the library says its interface version is 2
hello, world (verbosity 3, flags 0xaaaaaaaa)
greet_calls (a variable in the library, read through the GOT): 1
```

The library read a field the program never wrote. Here the field happened to contain our `0xAA` filler, which makes the bug visible; in a real program it contains whatever was on the stack, and the greeting shows "flags 0x7ffd0a31" or is quietly different on a different day. The program printed `version is 2`: it *had* been told, it never checked. This is the failure the soname exists to prevent. The version-2 library built as it should be has the soname `libgreet.so.2`; a program linked against it records `libgreet.so.2`; and `host`, which recorded `libgreet.so.1`, finds nothing and refuses to start, loudly, before it can do damage (that is what the error of section 9.7 looked like). The rules of thumb that follow are all about discipline: never remove or reorder fields; add only at the end of a structure the *library* allocates; pass a size or a version in structures the *caller* allocates (Linux's `clone3` takes `struct clone_args *` and a `size_t size`, and `perf_event_attr` starts with a `size` field, both documented in their manual pages); and bump the soname the day any of that is not true. glibc keeps old programs running with the symbol versions of section 9.4.

## 9.10 Initialization and finalization

```text
 time ---->

 program start                                              exit
 |-- ld.so: map host, libgreet ------|-- init: libgreet.ctor --|-- main ... --|-- fini: libgreet.dtor --|
                                                                 ^ dlopen("x") inside main: map x, run x's ctor
                                                                 ^ dlclose(x):  x's dtor runs, x is unmapped
```

A constructor is not magic. The dynamic section of a library may have `DT_INIT_ARRAY`: a list of function pointers, in a section called `.init_array`; the loader calls each one after relocating the library. `DT_FINI_ARRAY` is the same for unloading. Our library puts a pointer in each by naming the section (`linksection(".init_array")`, lines 54 and 55 of `libgreet.zig`), which is all that C's `__attribute__((constructor))` does. The order, as I understand the rule and as the one library here is consistent with: a library's initializers run *after* those of the libraries it depends on, and the program's own come last; finalizers run in the reverse order. `LD_DEBUG=bindings` showed the `calling init:` line between the data binding and the function bindings in section 9.4, and `loadhost` showed that `dlopen` and `dlclose` run them at the moment of the call. (I did not test what the loader does with a dependency cycle, which cannot be ordered.)

Two cautions. Constructors run *before `main`*, with the process only half set up: no standard library state, no arguments in a library-friendly form, and any failure there kills the process before the program has said anything. Keep them minimal (this one writes a line and returns). And an initializer that allocates, calls into another library, or spawns a thread is relying on the order above holding; the order of the *same-level* libraries is not specified.

## 9.11 Inspecting runtime dependencies

Four ways, from safest to most informative:

| question | tool | runs the program's code? |
|---|---|---|
| what libraries does this file name? | `readelf -d FILE \| grep NEEDED` or `objdump -p` | no |
| where would they be found? | `ldd FILE` (the loader's own search) | not normally, but see the warning in `ldd(1)` |
| what happens at start-up? | `LD_DEBUG=libs,bindings,statistics` | yes |
| what is mapped right now? | `/proc/PID/maps`, `pmap` | yes |

The tool of the independent challenge is the first row plus the search order of section 9.7: read the dynamic section of an ELF file yourself and say where each dependency would be found, without running anything.

## 9.12 Milestone: libgreet and the tools

`libgreet` (two versions of one interface), `host`, `loadhost`, `libshim.so` and `gotwalk` are the milestone. The pattern generalises: *a library is a contract with three parts* (the symbols, the layouts, the soname) and *the loader is the party that enforces only the third*. Chapter 23 (system libraries, APIs and ABIs) builds a library for other people on top of this, including the C-header side, and Part VII's last project (a reusable systems component) makes the compatibility decisions of section 9.9 for real.

## 9.13 Guided exercises

Solutions are in [`book_003/exercises/solutions/ch09/`](../../exercises/solutions/ch09/); `check_ch09.py` re-runs every one.

1. **Read the dynamic sections.** For `libgreet.so.1.0.0` and `host` list from `readelf -d` every tag that matters to loading (`SONAME`, `NEEDED`, `RUNPATH`, `INIT_ARRAY`, `FINI_ARRAY`, `RELA`, `JMPREL`, flags). Which tag is the library's promise, which the program's request? Why does the library have no `NEEDED`?
2. **Predict, then read.** Before running `readelf -rW` on `host`, predict the relocation type of `greet_version`, `greet_calls` and `getpid`, and say why. Then check. Which of the three would a *pointer to a function*, stored in the program's own data, need instead?
3. **Lazy against eager.** Run `gotwalk` with and without `LD_BIND_NOW=1`, and with the three symbols `__errno_location greet greet_version`. Explain the differences between the runs slot by slot. Which tag of the dynamic section would show that a program was linked with `-z now`?
4. **Which library wins?** Put a version-2 library named `libgreet.so.1` in one directory and the real version 1 in the `RUNPATH` directory. Which is loaded when `LD_LIBRARY_PATH` names the first directory? Prove it with `LD_DEBUG=libs`. Then use `patchelf --force-rpath --set-rpath` to store the same directory as `DT_RPATH` instead of `DT_RUNPATH`, and run the same command: does the answer change? Why? (Work in a temporary copy of the program and the two libraries.)
5. **Count the calls.** Write an `LD_PRELOAD` library, `libcount.so`, that counts the calls to `greet` and prints the number when the program exits (a destructor in `.fini_array`). Run it with `host` and with `loadhost`. Do both programs get counted? Explain.

## 9.14 Independent challenge

Write `deps FILE`, a tool that lists the shared libraries an ELF file asks for and says where the loader would find each, *without running anything and without calling the loader*: read the dynamic section yourself (it is at `PT_DYNAMIC`; `DT_STRTAB` is an address, not an offset: map it through the `PT_LOAD` that contains it), apply the search order of `ld.so(8)` (`RPATH` only without `RUNPATH`, `LD_LIBRARY_PATH`, `RUNPATH` with `$ORIGIN` expanded, the default directories), and print `NAME => PATH` or `not found`. You may skip `/etc/ld.so.cache`; say what that costs. Compare your answers with `ldd` for `host`, for the moved copy and for `/usr/bin/ls`. `ldd` prints the whole dependency tree and you print only the direct dependencies: compare the direct ones, and say which libraries `ldd` shows that you do not and why.

## 9.15 Documentation exercise

`ld.so(8)` describes the environment variable `LD_DEBUG` and its categories. Find the category that shows the order in which initializers run, and the one that prints statistics about relocation processing. Then find the sentence about `LD_BIND_NOW` and `-z now`, and show by experiment that they have the same effect on `gotwalk` (you saw one half in section 9.5; do the other: link `gotwalk` with `-z now` and show it without the environment variable).

## 9.16 Summary

- The interpreter finds, maps and relocates a program's libraries, runs their initializers in dependency order, and jumps to the program; the kernel (or Chapter 8's loader) only gets it started.
- A symbol is bound to the first definition in the scope: the program, then `LD_PRELOAD`, then the libraries in breadth-first order. That is what interposition uses.
- Relocations: `RELATIVE` slides a pointer inside an object, `GLOB_DAT` fills a GOT slot for a data symbol at load time, `JUMP_SLOT` is resolved lazily on the first call through a PLT stub unless `BIND_NOW`.
- Libraries are found in a fixed order: `RPATH`, `LD_LIBRARY_PATH`, `RUNPATH`, the cache, the default directories; `$ORIGIN` makes a package relocatable.
- `dlopen` and `dlclose` are the loader's work on request, with the same initializers.
- An ABI is the layout of everything the two sides share. Nothing checks it at run time; the soname is the only guard, and only if you change it.

## 9.17 What to carry forward

- The distinction between *what the file says* (`readelf`) and *what the loader did* (`LD_DEBUG`, `gotwalk`) is the debugging method for every "works on my machine" linking problem.
- Chapter 24 (runtimes) meets the same machinery from the language side: a Zig or Go or Python runtime is, among other things, a loader with a policy about initialization order.
- Chapter 26 (systems security) returns to `LD_PRELOAD`, the writable GOT, RELRO and secure-execution mode as attack surface.
- The soname and layout discipline is the first rule of the reusable component of Part VII.
