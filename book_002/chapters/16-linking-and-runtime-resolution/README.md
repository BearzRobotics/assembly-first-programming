# Chapter 16 — Linking and Runtime Resolution

<!-- diagrams: 6 -->

**Prerequisites:** [Chapter 3](../03-identifying-an-executable/README.md) (what kind of file is it: `file`, `readelf -d`, `DT_NEEDED`), [Chapter 4](../04-reading-disassembly/README.md) (the PLT and GOT in a listing, `_start` and `__libc_start_main`), [Chapter 8](../08-dynamic-analysis-with-gdb/README.md) (breakpoints, reading memory), [Chapter 12](../12-control-flow-and-program-state/README.md) (`.init_array` and constructors) and [Chapter 13](../13-system-and-library-interfaces/README.md) (`strace`, `ltrace`, imports). From Book 1: [Chapter 24](../../../book_001/chapters/24-linking/README.md) (linking a program from objects) and [Chapter 25](../../../book_001/chapters/25-c-ffi/README.md) (calling C library functions).

**By the end of this chapter you can:**
- Say what happens between `execve` and the first instruction of `main`, and which tool shows each step.
- Tell a static program from a dynamic one by a few measurements, and say what each costs the person analysing it.
- Read a program's **relocations** (`readelf -r`) and name what each type does.
- Explain **lazy binding** through the PLT and GOT, watch a GOT slot change in GDB, and say when a program is not lazy (`BIND_NOW`).
- Use `LD_PRELOAD` to interpose on a library function, and say exactly which programs it cannot affect.
- Predict which copy of a library a program loads (`RPATH`, `LD_LIBRARY_PATH`, `RUNPATH`) and find out from the loader itself.
- Recognize a program that loads code at run time (`dlopen`, `dlsym`) and work out the plugin interface it expects.
- Find the code that runs **before** `main` and the environment variables that change what a program does.

## 16.1 Why "before main" is part of reverse engineering

In Chapters 7 to 13 you studied what a program does once `main` is running. But the program you run is not the file on disk: it is the file *plus* the libraries the loader chooses *plus* the environment it finds. Two machines can run the same bytes and execute different code, because one of them has another `libmylib.so` earlier on its search path. And a good deal of code runs before `main`: the loader's work, constructors, and in a malicious or merely odd program, a good deal more. If you start your investigation at `main`, you start late.

This chapter follows the path in order. The ordering matters, so here is the whole picture first.

```text
  execve("./prog")
       |
       v   the kernel maps the program's segments, finds PT_INTERP, maps the interpreter (ld.so) too,
       |   and starts at the INTERPRETER's entry point, not the program's
 +-----v--------------------------------------------------------------------------+
 | the dynamic loader (ld-linux-x86-64.so.2)                                      |
 |   1. read the program's DT_NEEDED list, find each library (§16.7), map it      |
 |   2. process relocations: fill the GOT with addresses (§16.3, §16.4, §16.5)    |
 |   3. run each library's initialisers (DT_INIT, .init_array) (§16.9)            |
 |   4. jump to the program's entry point                                         |
 +-----+--------------------------------------------------------------------------+
       v
   _start  ->  __libc_start_main  ->  the program's own .init_array (constructors)  ->  main
       |
       v   later: the first call of a lazily bound function re-enters the loader (§16.4);
           dlopen loads one more library at run time (§16.8)
```

A **static** program (§16.2) has no interpreter and no libraries: steps 1 to 3 do not exist, and its own start-up code does the little that remains. Everything below is observed on Ubuntu 26.04 with GCC 15.2.0, GNU ld 2.46, glibc 2.43, `patchelf` and GDB 17.1; where a number or an address depends on that toolchain, the text says so and the chapter's test fails when it changes. The samples are small programs written for this chapter (`samples/`, built by `make` into `out/`); the sources are the answer key and the programs the exercises hand you are stripped.

> **Look it up.** `man 8 ld.so` is the reference for everything the loader does and for every `LD_*` environment variable used here; the System V ABI for x86-64 (processor supplement) defines the relocation types and the PLT; `man 5 elf` describes `.dynamic`, `DT_NEEDED`, `DT_RPATH` and `DT_RUNPATH`. Read the first page of `man ld.so` now: this chapter is the same material turned into experiments.

## 16.2 Static against dynamic

The same ten lines of C, `samples/lazy.c`, linked two ways. Nothing in the source differs; every difference below is the linker's choice.

<!-- listing: samples/lazy.c -->
```c
/* lazy.c: calls puts twice and strlen once, so the lazy binding of puts can be watched. */
#include <stdio.h>
#include <string.h>

int main(void) {
    puts("first");
    puts("second");
    return (int)strlen("abc");
}
```

Build lines (from the Makefile): `gcc -O0 -fno-stack-protector -fcf-protection=none -no-pie -Wl,-z,lazy -Wl,-z,norelro -o out/lazy samples/lazy.c`, and the same with `-static` for `out/lazy_static`. What `measure.sh` prints for the two programs:

<!-- run: ./measure.sh out/lazy out/lazy_static -->
```text
$ ./measure.sh out/lazy out/lazy_static
out/lazy: dynamically linked, 12480 bytes, 1 NEEDED, 28 symbols
out/lazy_static: statically linked, 816880 bytes, 0 NEEDED, 1925 symbols
```

<!-- expect: stat -c %s out/lazy => 12480 -->
<!-- expect: stat -c %s out/lazy_static => 816880 -->
<!-- expect: nm out/lazy_static | wc -l => 1925 -->

The dynamic program is 12,480 bytes and needs one library, `libc.so.6`; the static program is 816,880 bytes and needs none, because the C library's code is *inside* it, and its symbol table has 1,925 entries. (The sizes belong to this toolchain.) What each choice means for the analyst:

| | dynamic | static |
|---|---|---|
| the C library's functions | imported by **name** (`nm -D`, the PLT): `puts` tells you what is called | present as **ordinary code with no marker**: a stripped static program does not say which function is `memcpy` |
| `ltrace` | works (it traces the PLT) | cannot see library calls (Chapter 13 §13.4) |
| `LD_PRELOAD` and `LD_LIBRARY_PATH` | work (§16.6, §16.7) | have no effect: nothing is loaded |
| what you must trust | the libraries on the machine | only the file |

The size difference also hands you a rule of thumb: when a tiny source produces a program of several hundred kilobytes, look for `statically linked` in `file`, and expect to spend the first hour recognizing the library's functions (Chapter 10) before reaching the program's own.

## 16.3 Relocations: the loader's to-do list

The compiler and linker cannot know where a shared library will be mapped, and in a position-independent program they cannot even know where the program itself will be. They record the gaps as **relocations**: "at this address, store the address of that symbol (plus this addend)". The loader reads the list and does the stores. `readelf -r` prints it:

<!-- run: readelf -r out/lazy | grep -E 'Relocation|R_X86' -->
```text
$ readelf -r out/lazy | grep -E 'Relocation|R_X86'
Relocation section '.rela.dyn' at offset 0x458 contains 2 entries:
0000004032f0  000100000006 R_X86_64_GLOB_DAT 0000000000000000 __libc_start_main@GLIBC_2.34 + 0
0000004032f8  000300000006 R_X86_64_GLOB_DAT 0000000000000000 __gmon_start__ + 0
Relocation section '.rela.plt' at offset 0x488 contains 1 entry:
000000403318  000200000007 R_X86_64_JUMP_SLO 0000000000000000 puts@GLIBC_2.2.5 + 0
```

Two sections, two different jobs: `.rela.dyn` holds the relocations the loader must do before the program runs, and `.rela.plt` holds those that may be deferred (§16.4). The types you will see most:

| type | what the loader stores | typical use |
|---|---|---|
| `R_X86_64_GLOB_DAT` | the address of a symbol | a GOT slot for a data symbol or a function whose address is taken (above: `__libc_start_main`) |
| `R_X86_64_JUMP_SLOT` | the address of a function | a PLT slot (above: `puts`); may be lazy |
| `R_X86_64_RELATIVE` | the load address of the file **plus** an addend | pointers inside a position-independent program or library (no symbol involved) |
| `R_X86_64_IRELATIVE` | the **result of calling** a resolver function | GNU indirect functions: `memcpy` and friends choose an implementation for this CPU |

A position-independent build of the same program shows the difference: no fixed addresses, so it needs `RELATIVE` relocations, which the fixed-address build did not.

<!-- run: readelf -r out/pie_hello | awk '/R_X86/ {print $3}' | sort | uniq -c | tr -s ' ' -->
```text
$ readelf -r out/pie_hello | awk '/R_X86/ {print $3}' | sort | uniq -c | tr -s ' '
 5 R_X86_64_GLOB_DAT
 1 R_X86_64_JUMP_SLO
 3 R_X86_64_RELATIVE
```

<!-- expect: readelf -r out/pie_hello | grep -c RELATIVE => 3 -->

And the **static** program has none of the first two kinds and 22 of the last:

<!-- expect: readelf -r out/lazy_static | grep -c IRELATIV => 22 -->
<!-- run: readelf -r out/lazy_static | awk '/R_X86/ {print $3}' | sort | uniq -c | tr -s ' ' -->
```text
$ readelf -r out/lazy_static | awk '/R_X86/ {print $3}' | sort | uniq -c | tr -s ' '
 22 R_X86_64_IRELATIV
```

Twenty-two: even a static program has a small loader inside it. Each `IRELATIVE` entry names a *resolver* (for example for `memcpy`, which has a version for each instruction-set level); the start-up code calls each resolver once and stores the answer. If you ever see a static program's `.rela.plt` with entries like these, that is not a bug in the analysis, it is the C library choosing among its own functions.

```text
   relocation entry (24 bytes)                         what the loader does
   +-----------------+----------------+------------+
   | r_offset        | r_info         | r_addend   |   *(r_offset) = value, where value is:
   | where to store  | symbol + type  | constant   |      GLOB_DAT / JUMP_SLOT:  address of symbol
   +-----------------+----------------+------------+      RELATIVE:             load address + addend
                                                           IRELATIVE:            call (load address + addend)
```

## 16.4 The PLT and the GOT: lazy binding

A call to a library function cannot be `call puts` with `puts`'s address in the instruction: the address is unknown at link time, and the program's code is supposed to be read-only. Instead the call goes to a small stub in the **PLT** (procedure linkage table), which jumps through a slot in the **GOT** (global offset table), a table of addresses that the loader fills in. Here is the whole PLT of `out/lazy`:

<!-- run: objdump -d --no-show-raw-insn -j .plt out/lazy | sed -n '/^Disassembly/,$p' | expand -->
```text
$ objdump -d --no-show-raw-insn -j .plt out/lazy | sed -n '/^Disassembly/,$p' | expand
Disassembly of section .plt:

0000000000401020 <puts@plt-0x10>:
  401020:       push   0x22e2(%rip)        # 403308 <_GLOBAL_OFFSET_TABLE_+0x8>
  401026:       jmp    *0x22e4(%rip)        # 403310 <_GLOBAL_OFFSET_TABLE_+0x10>
  40102c:       nopl   0x0(%rax)

0000000000401030 <puts@plt>:
  401030:       jmp    *0x22e2(%rip)        # 403318 <puts@GLIBC_2.2.5>
  401036:       push   $0x0
  40103b:       jmp    401020 <_init+0x20>
```

Read it as three pieces:

* `puts@plt` at `0x401030` starts with `jmp *0x22e2(%rip)`, a jump **through the GOT slot** at `0x403318` (that is what `# 403318 <puts@GLIBC_2.2.5>` says; `readelf -r` above listed this exact slot as the `JUMP_SLOT` for `puts`).
* The two instructions after it (`push $0x0; jmp 401020`) are only reached if the slot does not yet hold `puts`'s address. The `0` is the *number of the relocation* the loader should perform.
* The block at `0x401020` pushes one word of identification (the GOT's second word) and jumps through the GOT's third: the loader's own **resolver**, which looks `puts` up, stores the address in the slot, and jumps to it.

The trick that makes it lazy: before the first call the slot holds the address of the stub's own second instruction (`0x401036`), so the `jmp` falls straight into the `push` and the resolver. After the first call the slot holds the address of `puts` in libc, and every later call is one indirect jump.

```text
   before the first call                         the first call                   every later call
   ---------------------                         --------------                   ----------------
   main: call puts@plt                            puts@plt: jmp *GOT[puts]       puts@plt: jmp *GOT[puts]
   puts@plt: jmp *GOT[puts] --+                              |  (slot = 0x401036)             |  (slot = libc's puts)
        GOT[puts] = 0x401036 -+> push 0                      v                                v
   +--------------------------+  jmp 0x401020  --> resolver: finds puts in libc.so.6,    puts (in libc.so.6)
                                                    writes its address into GOT[puts],
                                                    jumps to puts
```

Do not take it on trust: stop at `main`, read the slot, stop after the first call, read it again. `gdb/got.gdb` (listed in full below) does it, and `gdbb.sh` is Chapter 8's batch wrapper:

<!-- listing: gdb/got.gdb -->
```text
break *0x40112a
commands
silent
end
break *0x401139
commands
silent
end
run
printf "before the first call: the GOT slot holds %#lx\n", *(long*)0x403318
continue
printf "after  the first call: the GOT slot holds a libc address: %s\n", (*(long*)0x403318 >> 40) == 0x7f ? "yes" : "no"
info symbol *(long*)0x403318
kill
```

<!-- run: ./gdbb.sh gdb/got.gdb out/lazy | grep -v '^Breakpoint' -->
```text
$ ./gdbb.sh gdb/got.gdb out/lazy | grep -v '^Breakpoint'
before the first call: the GOT slot holds 0x401036
after  the first call: the GOT slot holds a libc address: yes
puts in section .text of /usr/lib/x86_64-linux-gnu/libc.so.6
```

Before the first call the slot holds `0x401036`, the address of the second instruction of the stub, exactly as read from the listing; after it the slot holds an address in `libc.so.6` (the address itself differs from run to run and machine to machine, so only the fact is pinned). There is a security side to this: a writable GOT is a table of function pointers an attacker can overwrite, so linkers offer **RELRO** (read-only relocations, `-z relro`) and **bind now** (`-z now`), which resolves everything at start-up and then makes the GOT read-only. The lab program was linked with `-z norelro` and `-z lazy` on purpose, to show the old behavior.

## 16.5 Bind now: no lazy work at all

Most distributions link programs with `-z now` today. Ubuntu does, for position-independent programs; the proof is in the dynamic section:

<!-- run: ./bindflags.sh out/lazy out/lazy_now out/pie_hello -->
```text
$ ./bindflags.sh out/lazy out/lazy_now out/pie_hello
out/lazy: 0 BIND_NOW, 0 NOW
out/lazy_now: 1 BIND_NOW, 1 NOW
out/pie_hello: 1 BIND_NOW, 1 NOW
```

`lazy_now` is `lazy.c` linked with `-Wl,-z,now`; `pie_hello` is the default PIE build. With bind-now the loader resolves every PLT slot before it hands control to the program, so the three-state picture above collapses into the last state from the start. A debugger or a tracer sees the difference only in *when* the resolution happens, and the loader will tell you if you ask. `ldorder.py` runs a program with the loader's own log switched on (`LD_DEBUG=bindings,files`, see `man 8 ld.so`) and reports whether the binding of `puts` came before or after the line `transferring control`:

<!-- listing: ldorder.py:5-10 -->
```python
env = dict(os.environ, LD_DEBUG="bindings,files")
p = subprocess.run([sys.argv[1]], env=env, capture_output=True, text=True)
lines = [re.sub(r"^\s*\d+:\s*", "", l) for l in p.stderr.splitlines()]
start = next(i for i, l in enumerate(lines) if l.startswith("transferring control"))
bound = next(i for i, l in enumerate(lines) if "normal symbol `puts'" in l)
print("puts is bound %s the loader hands control to the program" % ("BEFORE" if bound < start else "AFTER"))
```

<!-- run: python3 ldorder.py out/lazy; python3 ldorder.py out/lazy_now; LD_BIND_NOW=1 python3 ldorder.py out/lazy -->
```text
$ python3 ldorder.py out/lazy; python3 ldorder.py out/lazy_now; LD_BIND_NOW=1 python3 ldorder.py out/lazy
puts is bound AFTER the loader hands control to the program
puts is bound BEFORE the loader hands control to the program
puts is bound BEFORE the loader hands control to the program
```

The third line is the documentation exercise (§16.13): the environment variable `LD_BIND_NOW` gives a lazily linked program bind-now behavior without relinking it. That is useful to you: a lazy program resolves symbols *during* the run, which makes a trace with `ltrace` or a breakpoint on the resolver full of loader noise, and `LD_BIND_NOW=1` moves all of it to the start.

## 16.6 Symbol resolution and interposition

When the loader resolves a name it searches the loaded objects **in order**: the program itself, then the objects named in `LD_PRELOAD`, then the libraries in the order of their `DT_NEEDED` entries (breadth first), and the **first definition wins**. This is what makes `LD_PRELOAD` work: put your own `time` in a library, preload it, and the program's PLT slot for `time` is filled with *your* function instead of libc's. `samples/shim_time.c`:

<!-- listing: samples/shim_time.c -->
```c
/* shim_time.c: a shared library that defines time(), so the loader finds it before the C library's. */
#include <time.h>

time_t time(time_t *out) {
    if (out) *out = 86400 * 365;
    return 86400 * 365;
}
```

and `samples/clock.c`, which prints a year computed from `time()`:

<!-- listing: samples/clock.c -->
```c
/* clock.c: prints the time it gets from time(), and says what it did. */
#include <stdio.h>
#include <time.h>

int main(void) {
    time_t t = time(NULL);
    printf("year %d\n", 1970 + (int)(t / 31556952));
    return 0;
}
```

<!-- run: ./out/clock | sed 's/year 20[0-9][0-9]/year THIS-YEAR/' -->
```text
$ ./out/clock | sed 's/year 20[0-9][0-9]/year THIS-YEAR/'
year THIS-YEAR
```
<!-- run: LD_PRELOAD=./out/libshim_time.so ./out/clock -->
```text
$ LD_PRELOAD=./out/libshim_time.so ./out/clock
year 1970
```

The first line is the real year (hidden here, because it changes every year); the second is `year 1970`, the shim's lie (it returns 31,536,000 seconds, 365 days after the epoch, which is just under the 31,556,952 seconds the program counts as a year, so the integer division gives 0 and the year 1970). Nothing was changed on disk. For a reverse engineer this is a research tool (give a program a fixed clock, a fixed random number, a failing `connect`) and a **detection** to remember: if a program behaves oddly only under certain environments, check what it reads from the environment, and what a preloaded library can be doing (§16.10). Its limits are just as important, because they are the conditions under which a program is *immune*:

* **Static programs** do not use the loader for their C library: `LD_PRELOAD=./out/libshim_time.so ./out/clock_static` prints the real year (exercise 4 does this).
* **Direct system calls** (the `syscall` instruction written by the program itself, as in Chapter 13 §13.4) never pass through a library function.
* **Calls inside a library** to another function of the *same* library are usually bound inside it: interposing on `time` does not change what another libc function does internally with its own copy.
* **Set-user-ID programs** run in secure-execution mode, where the loader ignores `LD_PRELOAD` and `LD_LIBRARY_PATH` for unprivileged paths (`man 8 ld.so`, section *Secure-execution mode*; not run here).

A shim can also *observe* instead of lie. `samples/shim_getenv.c` logs the name of every environment variable the program asks for and then calls the real `getenv` through `dlsym(RTLD_NEXT, ...)`. It is what you use in exercise 3.

## 16.7 Where do the libraries come from?

The dynamic section lists libraries by name (`DT_NEEDED`), and a name has to become a file. The order the loader uses is in `man 8 ld.so`; here is the part that matters for the analyst, in order:

1. `DT_RPATH` of the program, **but only if it has no `DT_RUNPATH`**;
2. the environment variable `LD_LIBRARY_PATH`;
3. `DT_RUNPATH` of the program;
4. the cache `/etc/ld.so.cache`;
5. the default directories (`/lib`, `/usr/lib`).

The lab uses `out/libuser`, a program that calls `mylib_twice(21)` in a library `libmylib.so` and prints the answer. Its source is `samples/libuser.c`; its library is `samples/mylib.c`. It was linked normally and then given a `RUNPATH` of `$ORIGIN/lib` (the directory `lib` next to the program) with `patchelf`. `out/alt/libmylib.so` is an impostor with the same name that multiplies by 3 instead of 2.

<!-- run: readelf -d out/libuser | grep -E 'NEEDED|RUNPATH|RPATH' -->
```text
$ readelf -d out/libuser | grep -E 'NEEDED|RUNPATH|RPATH'
 0x000000000000001d (RUNPATH)            Library runpath: [$ORIGIN/lib]
 0x0000000000000001 (NEEDED)             Shared library: [libmylib.so]
 0x0000000000000001 (NEEDED)             Shared library: [libc.so.6]
```

<!-- run: ./out/libuser; cd /; "$OLDPWD/out/libuser" -->
```text
$ ./out/libuser; cd /; "$OLDPWD/out/libuser"
42
42
```

It prints 42 whatever directory you run it from: `$ORIGIN` is the program's own directory, not the current one. Now `libsearch.py` asks the loader (again through its own log, `LD_DEBUG=libs`) where it looked and what it loaded. Only the non-system search paths are shown, and this machine's absolute path is replaced by `.`:

<!-- run: python3 libsearch.py ./out/libuser libmylib.so -->
```text
$ python3 libsearch.py ./out/libuser libmylib.so
search path=./out/lib  (RUNPATH from file ./out/libuser)
loaded ./out/lib/libmylib.so
```

And with the impostor first on `LD_LIBRARY_PATH`:

<!-- run: LD_LIBRARY_PATH=$PWD/out/alt python3 libsearch.py ./out/libuser libmylib.so; LD_LIBRARY_PATH=$PWD/out/alt ./out/libuser -->
```text
$ LD_LIBRARY_PATH=$PWD/out/alt python3 libsearch.py ./out/libuser libmylib.so; LD_LIBRARY_PATH=$PWD/out/alt ./out/libuser
search path=./out/alt  (LD_LIBRARY_PATH)
search path=./out/lib  (RUNPATH from file ./out/libuser)
loaded ./out/alt/libmylib.so
63
```

`LD_LIBRARY_PATH` came before `RUNPATH` and the program printed 63: the answer changed without touching the program. A program with the older `RPATH` entry instead of `RUNPATH` would have searched `$ORIGIN/lib` first and not been fooled; exercise 1 asks you to check this. Both entries are only a few bytes in the dynamic section, but they decide *which code runs*; when you analyse a program, read them first, and never assume the library on your machine is the one the program's author used.

```text
   DT_NEEDED "libmylib.so"
        |
        v   has a slash?  --yes-->  open it as a path
        |no
        v   (1) DT_RPATH (only without DT_RUNPATH)   (2) LD_LIBRARY_PATH   (3) DT_RUNPATH
        v   (4) /etc/ld.so.cache                    (5) /lib, /usr/lib
        v   first file whose SONAME matches wins
```

Two cautions. First, the **SONAME**: the loader identifies a library by the `DT_SONAME` in its dynamic section (we linked with `-Wl,-soname,libmylib.so`), not by the file name alone. Second, **do not use `ldd` on a program you do not trust**: `man ldd` states that `ldd` may run the program or its interpreter, and recommends `objdump -p program | grep NEEDED` instead. For the same list from a safe tool, `patchelf --print-needed` and `readelf -d` only read the file.

## 16.8 Libraries loaded at run time: `dlopen`

Everything so far was fixed in the file. A program can also decide at run time: `dlopen(path, flags)` loads a library, `dlsym(handle, name)` finds a symbol in it, and the program calls the result through a pointer. Plugin systems, language runtimes and, yes, some malware, work this way. The signs in a binary are the imports and the strings; `out/plughost` is the lab, shipped stripped:

<!-- run: nm -D out/plughost | grep -E 'dlopen|dlsym|getenv' -->
```text
$ nm -D out/plughost | grep -E 'dlopen|dlsym|getenv'
                 U dlopen@GLIBC_2.34
                 U dlsym@GLIBC_2.34
                 U getenv@GLIBC_2.2.5
```
<!-- run: strings -n 4 out/plughost | grep -E '^(usage|PLUG_DIR|%s|no plugin|plugin)' -->
```text
$ strings -n 4 out/plughost | grep -E '^(usage|PLUG_DIR|%s|no plugin|plugin)'
usage: plughost NAME NUMBER
PLUG_DIR
%s/lib%s.so
%s_apply
no plugin %s
plugin %s has no %s
```

The imports say "loads code at run time and looks up symbols"; the strings say how it builds the file name and the symbol name (`%s/lib%s.so` and `%s_apply`) and which environment variable it reads (`PLUG_DIR`). You can confirm the hypothesis without reading any code, by watching the two calls:

<!-- run: ./plugtrace.sh greet 5 -->
```text
$ ./plugtrace.sh greet 5
plughost->dlopen("./out/libgreet.so", 2)         = <address>
plughost->dlsym(<handle>, "greet_apply")        = <address>
16
+++ exited (status 0) +++
```

<!-- expect: ./out/plughost greet 5 => 16 -->

`greet` was turned into `./out/libgreet.so` and `greet_apply`; the program printed 16. Ghidra sees the same thing statically; its function list contains the PLT thunks under the *imported* names, which is the quickest way to spot the run-time loading:

<!-- run: ../../tools/ghidra.sh out/plughost functions | grep -E ' (dlopen|dlsym|getenv)$' -->
```text
$ ../../tools/ghidra.sh out/plughost functions | grep -E ' (dlopen|dlsym|getenv)$'
00401030     6 getenv
00401050     6 dlopen
00401080     6 dlsym
00405000     1 getenv
00405018     1 dlopen
00405038     1 dlsym
```

(Ghidra does not find `main` in this stripped program; Chapter 4's `findmain.py` does.) What it cannot show you statically is *which* libraries will be loaded, because the names are computed. That is the general lesson of run-time loading: a static view lists the program's *capacity*, and only a run (or a good guess about the inputs) shows its *use*. The independent challenge (§16.12) asks you to write the interface of `plughost` and test it with a plugin of your own.

A library loaded with `dlopen` runs its constructors **at the call**, before `dlopen` returns; that is the same mechanism as §16.9, applied later.

## 16.9 Code that runs before `main`

The loader finishes, jumps to `_start`, which calls `__libc_start_main`, which runs the program's initialisers, and only then calls `main`. Initialisers are the functions listed in `.init_array` (and the older `DT_INIT`). In C, `__attribute__((constructor))` puts a function there. `samples/ctor.c`:

<!-- listing: samples/ctor.c -->
```c
/* ctor.c: code that runs before main. */
#include <stdio.h>

__attribute__((constructor)) static void before_main(void) { puts("constructor"); }
int main(void) { puts("main"); return 0; }
```

<!-- run: ./out/ctor -->
```text
$ ./out/ctor
constructor
main
```

The constructor printed first. `nm` shows the function and the array that points to it, and `objdump -s` shows two 8-byte entries (`frame_dummy`'s and ours) in `.init_array`:

<!-- run: nm out/ctor | grep -E ' (before_main|frame_dummy)$'; objdump -s -j .init_array out/ctor | tail -1 | expand -->
```text
$ nm out/ctor | grep -E ' (before_main|frame_dummy)$'; objdump -s -j .init_array out/ctor | tail -1 | expand
0000000000401126 t before_main
0000000000401120 t frame_dummy
 403df0 20114000 00000000 26114000 00000000   .@.....&.@.....
```

Look at the two addresses in the second line: `0x401120` (`frame_dummy`, the C runtime's own initialiser) and `0x401126` (`before_main`), written little-endian as `20114000` and `26114000`. A debugger shows who called it:

<!-- listing: gdb/ctor.gdb -->
```text
break before_main
commands
silent
python
f = gdb.newest_frame(); names = []
while f is not None and len(names) < 4:
    names.append(f.name()); f = f.older()
print("the constructor was called from: " + " <- ".join(names))
end
end
run
kill
```
<!-- run: ./gdbb.sh gdb/ctor.gdb out/ctor | grep 'called from' -->
```text
$ ./gdbb.sh gdb/ctor.gdb out/ctor | grep 'called from'
the constructor was called from: before_main <- call_init <- __libc_start_main_impl <- _start
```

The constructor was called from `call_init`, in glibc's `__libc_start_main` implementation, called from `_start`: the order in the picture of §16.1. For an investigation this is a rule: **to find everything a program does, look at `main` and at `.init_array` (and `.fini_array`, and `DT_INIT`)**. A constructor is the usual place for work the author did not want in `main`: checking for a debugger, unpacking, patching a table. Ghidra lists them as `_INIT_0`-style functions or as pointers in `.init_array` (Chapter 12 showed the `.init_array` of a larger program).

## 16.10 The environment is an input

Everything in the last sections depends on the environment of the process, and so does much of what programs do on their own. `samples/greeter.c` reads two variables; you get it stripped. Without reading any code, how do you find out which? Interpose on `getenv`:

<!-- run: LD_PRELOAD=./out/libshim_getenv.so ./out/greeter -->
```text
$ LD_PRELOAD=./out/libshim_getenv.so ./out/greeter
hello world
getenv("GREET_MODE")
getenv("GREET_NAME")
```

<!-- expect: ./out/greeter => hello world -->

The first line is the program's answer to an empty environment (the run prints standard output before standard error). The last two lines, from the shim on standard error, are the questions the program asked, in order: `GREET_MODE`, then `GREET_NAME`. Which values matter you learn from `strings` (`loud`, `quiet`) and from trying them: exercise 3. The list of environment variables a loader and a C library honor is long (`LD_PRELOAD`, `LD_LIBRARY_PATH`, `LD_BIND_NOW`, `LD_DEBUG`, `LD_AUDIT`, `MALLOC_*`, `LANG`, `TZ`, `HOME`, `PATH`), and it is the reason Chapter 13's *interface census* has a row for each variable. A behavior that appears "only on that machine" is nearly always one of: a different library found by the search path, a different environment variable, a different file on disk, or a different kernel or CPU (the `IRELATIVE` resolvers of §16.3 choose by CPU features).

## 16.11 Guided exercises

Build with `make` in this chapter's directory; the programs are in `out/`. Write your finding for each, with the command that shows it, before you read [the answers](../../exercises/solutions/README.md).

1. **RPATH against RUNPATH.** `out/libuser` has a `RUNPATH`; `out/libuser_old` has an `RPATH` with the same directory. Predict, then test, what each prints with `LD_LIBRARY_PATH` pointing at `out/alt`. Explain the difference with `man 8 ld.so`.
2. **Is the GOT filled at `main`?** Take the slot address of `puts` in `out/lazy_now` from `readelf -r` and adapt `gdb/got.gdb` to read it at `main`. What does it hold, and which lines of the PLT does that make dead code? Then count the relocation types of `out/pie_hello` and say what each is for.
3. **The environment of `greeter`.** Use the `getenv` shim and `strings` to list the variables and the values that matter, then write the behavior as a table of environment against output.
4. **Static against dynamic, measured.** Fill in the table of §16.2 for `lazy` and `lazy_static` yourself (add the number of `JUMP_SLOT` and `IRELATIVE` relocations) and run the time shim against `clock` and `clock_static`. Which is affected, and why?

## 16.12 Independent challenge: the plugin host

`out/plughost` (stripped) is yours; `samples/plughost.c` is the answer key. Write an investigation report with the sections *imports*, *strings*, *interface* (how a plugin must be named, what it must export, what the host does with it), *behavior* of the two plugins in `out/`, *error cases* and *confidence*. Then prove the interface by writing a **third plugin from your findings alone**, compiling it with `gcc -shared -fPIC`, and running it through the host with `PLUG_DIR`. Only then read the source and mark what you got wrong or missed.

## 16.13 Documentation exercise

Read the `LD_BIND_NOW` entry in `man 8 ld.so` and the *DESCRIPTION* section's search order. Quote the sentence that says what `LD_BIND_NOW` does, then verify it by experiment with `ldorder.py` (§16.5). Then find in the manual what happens to `LD_PRELOAD` in secure-execution mode and say why this protects set-user-ID programs.

## 16.14 Summary

- Between `execve` and `main` the **loader** maps libraries, applies relocations, runs initialisers; only then do `_start`, `__libc_start_main` and the program's constructors run.
- A static program has no loader steps but a small loader inside (`IRELATIVE`); a dynamic program has imports by name, which is the analyst's gift; a static one hides them, and `LD_PRELOAD` cannot touch it.
- Relocations (`readelf -r`) are the loader's to-do list: `GLOB_DAT`, `JUMP_SLOT`, `RELATIVE`, `IRELATIVE`.
- Lazy binding: a PLT stub jumps through a GOT slot that first points back at the stub, which asks the loader to resolve it. `-z now` and `LD_BIND_NOW` move all of it to start-up.
- The first definition wins: `LD_PRELOAD` interposes; direct system calls, static linking and secure-execution mode are the exceptions.
- Libraries are found by name through `RPATH`, `LD_LIBRARY_PATH`, `RUNPATH`, the cache and the defaults, in that order; the loader's own log (`LD_DEBUG`) says what it did. Use `objdump -p`, not `ldd`, on a program you do not trust.
- `dlopen`/`dlsym` hide the libraries from a static view; read the strings, trace the calls.
- Look in `.init_array` as well as `main`. The environment is an input.

**Carry forward.** Chapter 14 is the format behind all of this: the program headers, sections and dynamic table you read with `readelf` here. Chapter 17 meets programs whose "code" is not machine code at all, where the equivalent of the loader is a virtual machine. Chapter 26's difficult samples use constructors, run-time loading and environment checks, and you now know where to look.

**Not covered or not run.** Windows DLL loading (Chapter 22 compares it from documentation); `LD_AUDIT`; `ld.so.preload`; TLS relocations; `dlopen` with `RTLD_LAZY` for data; secure-execution mode (read from the manual only); other architectures' PLTs (Book 1 Chapters 29 and 30 touch AVR and RISC-V, which have no dynamic loader).

## 16.15 The commands behind the pinned output

Every helper this chapter uses is in its directory and is short enough to read: `gdbb.sh` (GDB in batch mode), `ldorder.py` (§16.5), `libsearch.py` (§16.7), the two GDB scripts in `gdb/`, and the loader shims in `samples/`. `make test` builds everything, runs the solution checker, and then re-runs every block of this file against the real programs. `README.md` is generated from `README.tmpl.md` (edit the template) by `make readme`.
