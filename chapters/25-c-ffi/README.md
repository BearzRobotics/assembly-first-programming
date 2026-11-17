# Chapter 25 — C Foreign Function Interface and Compiler Output

**Prerequisites:** Chapter 9 (the calling convention), Chapter 10 (the stack at program start), Chapter 12 (records), Chapter 21 (files and system calls), Chapter 23 (reading documentation), and Chapter 24 (linking, relocations, `[rip + x]`).

**By the end of this chapter you can:**
- Say precisely how a **function call** differs from a **system call**, and which of the two you are making.
- Call C library functions (`puts`, `printf`, `fgets`, `sscanf`, `qsort`, `gmtime_r`, `fopen`, ...) from assembly, including **variadic** ones.
- Keep the stack **16-byte aligned** at every call, by counting, and recognize the crash when it is not.
- Write assembly functions that C (or Rust, Zig, Python) can call, and **test** that they obey the convention.
- Use `ltrace` and `strace` together to see the library calls and the system calls underneath them.
- Read what a C compiler writes (`-S`, `-O0`, `-O2`, Intel and AT&T syntax) and compare it with your own code.
- Read a linker map file and an assembler listing, and say what each one is for.
- (Optional) Build the same kind of program for **Windows**, and compare the Microsoft x64 convention and PE/COFF with System V and ELF.

## 25.1 Two kinds of call

Until now a program talked to the world in one way: the `syscall` instruction, which asks the **kernel** to do something. Everything else was your own code. The other way to get work done is a **function call** into a **library**: code somebody else wrote, already compiled, linked into your program. The standard C library (on this machine, glibc 2.43) is by far the most important one. Its `printf` formats numbers, buffers the output, and (eventually) makes the `write` system call you made by hand in Chapter 2.

> **Cheat sheet.** Appendix C §C.6 puts the two conventions side by side. This is the table from Chapter 9's point of view:

| | function call (System V AMD64) | system call (Linux) |
|---|---|---|
| instruction | `call name` | `syscall` |
| selected by | the function's address | the number in `rax` |
| arguments | `rdi rsi rdx rcx r8 r9`, then the stack | `rdi rsi rdx r10 r8 r9` |
| floating-point arguments | `xmm0`–`xmm7` | not used |
| result | `rax` (and `rdx`), or `xmm0` | `rax`, negative = `-errno` |
| callee-saved | `rbx rbp r12–r15` | everything except `rax rcx r11` |
| stack alignment | `rsp` multiple of 16 at the `call` | not required |

A C compiler follows the left column for every function it compiles, and so does any assembly function written to the same rules. That is the whole idea of an **ABI**: the compiler and your code never meet, but their object files fit together. Assembly can call C, and C can call assembly, with no special glue.

## 25.2 The first library call

File: [`hello_puts.asm`](hello_puts.asm).

```gas
.globl main
main:                               # int main(void)
    push  rbp                       # on entry rsp is 8 below a 16-byte boundary (the call pushed 8 bytes);
    mov   rbp, rsp                  # this push makes it a multiple of 16 again, ready for our own calls
    lea   rdi, [rip + msg]          # puts(const char *s): the first argument is in rdi
    call  puts@PLT
    xor   eax, eax                  # return 0 from main
    pop   rbp
    ret
```

Three things are new.

**There is no `_start` and no `exit`.** The program defines `main`, and the **C runtime** supplies `_start`. A C program starts in code from `crt1.o` (here `Scrt1.o`, the position-independent version), which sets things up, calls `main(argc, argv)`, and passes `main`'s return value to `exit`. `main` ends with a plain `ret`, and `eax` is the exit status.

**It is linked by the C compiler**, not by `ld` directly:

<!-- expect: ./hello_puts => Hello from assembly, printed by libc's puts -->
<!-- expect: ld -o /tmp/p25broken hello_puts.o 2>&1 => hello_puts.asm:13:(.text+0xc): undefined reference to `puts' -->
<!-- expect: ld -o /tmp/p25broken hello_puts.o 2>&1 => warning: cannot find entry symbol _start; defaulting to 0000000000401000 -->
```console
$ llvm-mc -filetype=obj -triple=x86_64-linux-gnu -g -o hello_puts.o hello_puts.asm
$ clang -o hello_puts hello_puts.o
$ ./hello_puts
Hello from assembly, printed by libc's puts
$ ld -o broken hello_puts.o
ld: warning: cannot find entry symbol _start; defaulting to 0000000000401000
ld: hello_puts.o: in function `main':
hello_puts.asm:13:(.text+0xc): undefined reference to `puts'
```

(On this machine each of those lines begins with the full path of the linker, `/usr/bin/x86_64-linux-gnu-ld.bfd:`; I shortened them.)

Plain `ld` knows neither where the C library is nor which start-up files to add. `clang` (and `gcc`: I linked the same object file with it and got the same result) is only a **driver**: it runs the linker for you with the right extra files. `clang -### hello_puts.o` prints the real linker command line. Among the arguments are `-pie`, `-dynamic-linker`, `Scrt1.o`, `crti.o`, `crtbeginS.o`, `-lc`, `crtendS.o`, and `crtn.o`: the start-up code, the C library, and the end-up code that Chapter 24's linker needs. The result is a dynamically linked, position-independent executable:

<!-- expect: readelf -d hello_puts | grep NEEDED => Shared library: [libc.so.6] -->
<!-- expect: LC_ALL=C nm hello_puts | grep -E ' _start| main| puts' => 0000000000001050 T _start -->
<!-- expect: LC_ALL=C nm hello_puts | grep -E ' _start| main| puts' => 000000000000113c T main -->
<!-- expect: LC_ALL=C nm hello_puts | grep -E ' _start| main| puts' => U puts@GLIBC_2.2.5 -->
```console
$ readelf -d hello_puts | grep NEEDED
 0x0000000000000001 (NEEDED)             Shared library: [libc.so.6]
$ nm hello_puts | grep -E ' _start| main| puts'
0000000000001050 T _start
000000000000113c T main
                 U puts@GLIBC_2.2.5
```

`puts` is `U`, undefined: it will be found in `libc.so.6` when the program starts (Chapter 24's dynamic loader). The entry point is `_start`, not `main`.

**`puts@PLT`.** The **procedure linkage table** is a table of small stubs through which a program calls functions that live in shared libraries. Writing `@PLT` says so explicitly. Plain `call puts` produces the same relocation (`R_X86_64_PLT32`; I checked), so here `@PLT` documents intent and costs nothing; the PLT stub is what the dynamic loader fills in the first time.

> **Look it up.** [`puts`](https://man7.org/linux/man-pages/man3/puts.3.html) writes the string and a newline. What would `fputs` do differently? Check `man 3 puts` on your machine.

### What `_start` does: Chapter 10 from the other side

Chapter 10 walked the initial stack by hand: `argc` at the top, then the `argv` pointers. The C runtime does that walk for you. This is `_start` from the program above (`objdump -d -M intel hello_puts`):

```text
    xor    ebp,ebp
    mov    r9,rdx                       # the dynamic loader's cleanup function, passed along
    pop    rsi                          # argc  (the first thing on the stack)
    mov    rdx,rsp                      # argv  (what is left on the stack)
    and    rsp,0xfffffffffffffff0       # round rsp down to a multiple of 16
    push   rax
    push   rsp
    xor    r8d,r8d
    xor    ecx,ecx
    lea    rdi,[rip+0xcd]               # <main>
    call   QWORD PTR [rip+0x2f4b]       # <__libc_start_main@GLIBC_2.34>
    hlt
```

`__libc_start_main(main, argc, argv, ...)` initializes the library, calls `main(argc, argv)`, and calls `exit` with the result. Note the `and rsp, -16`: this is where the 16-byte alignment that everything in this chapter relies on begins.

### Three levels of tracing

You can now watch a program at two different levels. Appendix E §E.6 has the details; here is the result for this program:

```console
$ ltrace ./hello_puts                      # library calls
puts("Hello from assembly, printed by "...)      = 44
Hello from assembly, printed by libc's puts
+++ exited (status 0) +++
$ strace ./hello_puts 2>&1 | grep write    # system calls
write(1, "Hello from assembly, printed by "..., 44) = 44
```

`ltrace` shows what *your code* asked the library to do; `strace` shows what the library asked the *kernel* to do. `puts` returned 44 (43 characters plus the newline it added), and underneath it a single `write(1, ..., 44)`. The two traces are the chapter in miniature: the library is a layer of convenience over the system calls you already know.

## 25.3 Counting the stack: the alignment rule

The System V ABI promises every function that **`rsp` is a multiple of 16 just before the `call` instruction**. Since `call` pushes 8 bytes, `rsp` is 8 more than a multiple of 16 at the first instruction of the callee. Chapter 9 stated the rule. Library code is allowed to depend on it, and some does: the instruction `movaps` copies 16 bytes and *faults* unless its address is a multiple of 16. If your code breaks the promise, then sometimes nothing happens, and sometimes the program crashes inside the library, in a place that looks unrelated to your mistake.

How to keep the promise: count. Start from `rsp ≡ 8 (mod 16)` at the entry of your function (the return address), and add what you change:

| after... | rsp mod 16 | ready for a `call`? |
|---|---|---|
| entry (return address) | 8 | no |
| `push rbp` | 0 | **yes** |
| `push rbp` + `push rbx` | 8 | no |
| `push rbp` + `push rbx` + `sub rsp, 8` | 0 | **yes** |

Rather than trust my arithmetic I wrote [`ex5-align-probe.asm`](../../exercises/solutions/ch25/ex5-align-probe.asm) (an exercise), which records `rsp & 15` inside functions that push 0, 1, 2, and 3 registers; the numbers it prints are 8, 0, 8, 0. A function with an **odd** number of pushes needs no padding; with an **even** number, add `sub rsp, 8` (and the matching `add`) or one more `push`.

Local variables change the count too: a frame of `n` bytes is a multiple of 16 or it is not. In [`readname.asm`](readname.asm) the buffer is 64 bytes and the function has pushed `rbp` and `rbx`, so it reserves `64 + 8`: the 8 is padding, not data.

### When it goes wrong

[`misalign.asm`](misalign.asm) calls `printf` with a `double` twice: once with the stack aligned (`PAD = 8`), once not (`PAD = 0`). `make misalign_ok misalign_bad`:

<!-- expect: make -s misalign_ok misalign_bad >/dev/null 2>&1; ./misalign_ok => 1.500000 -->
<!-- expect: make -s misalign_ok misalign_bad >/dev/null 2>&1; ./misalign_bad >/dev/null 2>&1; echo $? => 139 -->
```console
$ ./misalign_ok
1.500000
$ ./misalign_bad
Segmentation fault
$ echo $?
139
```

The same call, one `sub rsp, 8` apart. A debugger stops on the faulting instruction inside `printf`, and the instruction is `movaps %xmm0, -0x80(%rbp)`: a 16-byte store that needs 16-byte alignment. Linux reports a fault of this kind as `SIGSEGV` although no wild address is involved. The broken program in §25.12 is this crash in a longer program, and its solution walks through the diagnosis with LLDB.

An integer-only `printf` with the same misalignment usually works, because that path never executes `movaps`. I tried it. That is exactly why the bug survives testing: the rule is checked only sometimes.

## 25.4 Variadic functions and floating point

`printf` takes any number of arguments. A **variadic** function is called the same way as any other, with two extra rules:

1. **`al` must hold an upper bound on the number of vector (`xmm`) registers used** by the call. For a call with no floating-point arguments, `xor eax, eax`. With one `double`, `mov eax, 1`. The callee uses `al` to decide whether to save the vector registers.
2. Floating-point arguments go in `xmm0`, `xmm1`, ... separately from the integer ones: the first integer argument is still in `rdi` or `rsi`, no matter how many `double`s come before it.

File: [`printf_demo.asm`](printf_demo.asm):

```gas
    lea   rdi, [rip + fmt_int]          # "%s is level %d, with %ld experience points\n"
    lea   rsi, [rip + name]             # %s
    mov   edx, 3                        # %d: an int is 32 bits, so edx
    mov   ecx, 2750                     # %ld: a long is 64 bits
    xor   eax, eax                      # al = 0: no vector registers used
    call  printf@PLT

    lea   rdi, [rip + fmt_dbl]          # "average ability score: %.2f\n"
    movsd xmm0, [rip + avg]             # the double goes in xmm0
    mov   eax, 1                        # al = 1: one vector register used
    call  printf@PLT
```

<!-- run: ./printf_demo -->
```console
$ ./printf_demo
Mira is level 3, with 2750 experience points
average ability score: 12.50
```

`ltrace` shows the same calls with the arguments decoded, doubles included:

```console
$ ltrace ./printf_demo 2>&1 >/dev/null
printf("%s is level %d, with %ld experie"..., "Mira", 3, 2750) = 45
printf("average ability score: %.2f\n", 12.500000) = 29
```

### What if `al` is wrong?

[`printf_noal.asm`](printf_noal.asm) is the second call above with `xor eax, eax` instead of `mov eax, 1`:

<!-- run: ./printf_noal -->
```console
$ ./printf_noal
average ability score: 0.00
```

No crash, no warning, and the wrong number. `printf` was told there were no vector registers in use, so it never looked at `xmm0`. This is the kind of bug that `strace` and `ltrace` cannot show you, since the arguments looked right in the registers when the call was made; it needs a debugger or careful reading. A `double` goes in `xmm0` *and* `al` counts it.

### More than six integer arguments

[`printf_many.asm`](printf_many.asm) passes the format and seven numbers. The first six arguments fill `rdi, rsi, rdx, rcx, r8, r9`; the rest go on the stack, **pushed from the last to the first**, so that the seventh argument ends up at `[rsp]` at the moment of the `call`. After the call the **caller** removes them again.

```gas
    push  7                         # the last argument first...
    push  6                         # ...the earliest stack argument last: it ends up at [rsp]
    xor   eax, eax
    call  printf@PLT
    add   rsp, 16                   # the caller cleans up
```

<!-- run: ./printf_many -->
```console
$ ./printf_many
1 2 3 4 5 6 7
```

Two pushes are 16 bytes, so the alignment is undisturbed. With an *odd* number of stack arguments, add an 8-byte pad first. (In my first version of this file I wrote eight `%d` and supplied seven numbers; `printf` printed the seventh and eighth fine and then a garbage number: the format string is the only thing that tells `printf` how many arguments exist, and it trusts it completely.)

> **Look it up.** [`printf`](https://man7.org/linux/man-pages/man3/printf.3.html): the conversion specifiers and length modifiers (`%d` for `int`, `%ld` for `long`, `%zu` for `size_t`). The register rules for variadic calls are in the System V psABI, §3.2.3, *Parameter Passing*.

## 25.5 Text in: `fgets`, `strcspn`, `sscanf`

Chapter 10 built `read_line` on the `read` system call. The C library offers the same service with buffering. File: [`readname.asm`](readname.asm).

```gas
    mov   rdi, rsp                  # fgets(char *buf, int size, FILE *stream)
    mov   esi, BUFSIZE
    mov   rax, [rip + stdin@GOTPCREL]   # stdin is a variable in libc holding a FILE*; the GOT holds its address
    mov   rdx, [rax]                    # so two loads: the address of the variable, then its value
    call  fgets@PLT
    test  rax, rax                  # NULL at end of input or on error
    jz    .Lmain_eof
    mov   rdi, rsp                  # strcspn(buf, "\n"): the index of the first newline, or the length if none
    lea   rsi, [rip + newline]
    call  strcspn@PLT
    mov   byte ptr [rsp + rax], 0   # cut the string there
```

<!-- expect: echo Zoe | ./readname => Name: Hello, Zoe! Your name has 3 characters. -->
<!-- expect: printf nonewline | ./readname => Name: Hello, nonewline! Your name has 9 characters. -->
<!-- expect: ./readname < /dev/null => Name: no input -->
```console
$ echo Zoe | ./readname
Name: Hello, Zoe! Your name has 3 characters.
$ printf 'nonewline' | ./readname
Name: Hello, nonewline! Your name has 9 characters.
$ ./readname < /dev/null; echo $?
Name: no input
1
```

Observe what the C library does that your `read_line` did by hand: `fgets` keeps the newline (so the program removes it), stops at `size - 1` characters and adds a NUL, and returns `NULL` at end of input. `strcspn(s, "\n")` is a neat way to find the newline: it returns the index of the first character in the set, which is the length if there is none.

**`stdin` is not a function.** It is a *variable* inside libc. A program that is position-independent reaches another library's variable through its **global offset table** (GOT): a table of addresses the dynamic loader fills in. `stdin@GOTPCREL` is the address of the table slot, relative to `rip`, so the first `mov` loads the variable's address and the second loads the `FILE *` stored there. `readelf -r readname` shows the entry the loader fills in: `R_X86_64_GLOB_DAT ... stdin@GLIBC_2.2.5`. (A single `mov rdx, [rip + stdin]` also links and works: the linker makes a private copy of the variable in the executable and records a different relocation, `R_X86_64_COPY`. Compilers emit the GOT form for position-independent code, so I show that one.)

**`sscanf`** reads values out of a string. It takes the *addresses* to store into, and returns how many conversions succeeded. File: [`scan_demo.asm`](scan_demo.asm) reads dice notation:

<!-- run: ./scan_demo -->
```console
$ ./scan_demo
sscanf matched 3 items: 3 dice, 6 sides, bonus 2
```

The three variables start at `-1`, so a conversion that did not happen would be visible; the return value is what to check, exactly as Chapter 10 checked `parse_uint`'s status. `scanf` and `sscanf` forgive more than a strict parser should: `%d` silently stops at the first non-digit and leaves the rest. `parse_uint` rejects `12x4` outright (status 2) while `sscanf("12x4", "%d")` accepts the `12`. For a program that checks its input, strict hand-written parsing, as in Chapter 10, is still the tool.

## 25.6 Records from the library: `time_t` and `struct tm`

Chapter 12 built records from offsets. The C library has them too: `<time.h>` defines `struct tm`, and libc fills one in. File: [`timefmt.asm`](timefmt.asm) names every offset:

```gas
.equ TM_SEC,   0                    # int tm_sec
.equ TM_MIN,   4
.equ TM_HOUR,  8
.equ TM_MDAY,  12                   # day of the month, 1-31
.equ TM_MON,   16                   # int tm_mon   (0 = January!)
.equ TM_YEAR,  20                   # int tm_year  (years since 1900!)
.equ TM_WDAY,  24                   # 0 = Sunday
.equ TM_YDAY,  28
.equ TM_ISDST, 32
.equ TM_GMTOFF, 40                  # long: offset 36 is padding, because a long needs an 8-byte boundary
.equ TM_ZONE,  48                   # const char *
.equ TM_SIZE,  56
```

Padding, again: `tm_isdst` ends at offset 36, and `tm_gmtoff` (8 bytes) starts at 40. I did not take these from memory: `check_ffi.py` compiles a C program that prints `sizeof` and every `offsetof` for `struct tm` and compares the numbers with the `.equ` lines. They agree on this machine (glibc 2.43, x86-64). On another platform the layout can differ, which is the reason C code uses the header, and assembly must look at it.

The program turns `time_t` 1,000,000,000 (a famous round number, 2001-09-09 01:46:40 UTC) into a `struct tm` with `gmtime_r` and prints it:

<!-- expect: ./timefmt => tm: year field 101, month field 8, day 9, weekday 0, day of year 251 -->
<!-- expect: ./timefmt => strftime: Sunday, 09 September 2001, 01:46:40 (35 bytes) -->
```console
$ ./timefmt
tm: year field 101, month field 8, day 9, weekday 0, day of year 251
strftime: Sunday, 09 September 2001, 01:46:40 (35 bytes)
$ date -u -d @1000000000
Sun Sep  9 01:46:40 UTC 2001
```

The raw fields show the C conventions: the year is counted from 1900 (101), the month from zero (8 = September), and the weekday from Sunday = 0. `strftime(buffer, size, format, &tm)` does the formatting and returns the length. I used `gmtime_r` (UTC) on a fixed time on purpose: `localtime_r` would depend on the time zone of the machine, and the output could not be checked.

The frame is the usual exercise in counting: `time_t` (8 bytes), `struct tm` (56), and a text buffer (64) are 128 bytes of locals. After `push rbp; push rbx` the stack is 8 off a multiple of 16, so the program reserves 136 (128 + 8 of padding).

> **Look it up.** [`gmtime`](https://man7.org/linux/man-pages/man3/gmtime.3.html) (the layout of `struct tm` is in `man 3type tm` and in `/usr/include/time.h`) and [`strftime`](https://man7.org/linux/man-pages/man3/strftime.3.html) for the format letters.

## 25.7 Passing a function: `qsort` and `call rax`

Some library functions take **a function**: the library calls it back. [`qsort_demo.asm`](qsort_demo.asm) sorts seven scores, highest first, by giving `qsort` a pointer to an assembly comparator:

```gas
# int compare_desc(const void *a, const void *b): qsort passes ADDRESSES of two elements.
compare_desc:
    mov   eax, [rsi]                # *b
    cmp   eax, [rdi]                # compare *b with *a
    mov   eax, 0
    seta  al                        # *b > *a  ->  1   (a belongs after b)
    mov   ecx, 0
    setb  cl                        # *b < *a  ->  1
    sub   eax, ecx                  # +1, 0, or -1
    ret

    ...
    lea   rdi, [rip + scores]       # qsort(base, nmemb, size, compar)
    mov   esi, offset COUNT
    mov   edx, 4
    lea   rcx, [rip + compare_desc] # a function's address is just a label's address
    call  qsort@PLT
```

<!-- run: ./qsort_demo -->
```console
$ ./qsort_demo
18 17 14 12 9 8 3
-1
```

Three points. First, a function pointer is an address; `lea rcx, [rip + compare_desc]` is all it takes. Second, the comparator returns `+1`, `0`, or `-1` rather than subtracting the two values: `a - b` overflows for extreme values, and this version cannot. Third, the **callee** here is *my* function, called by `qsort`, so it must follow the whole convention, including preserving `rbx` and the others; this comparator uses only `rax`, `rcx`, `rsi`, `rdi`, which are free to change.

(The `offset COUNT` is Chapter 4's rule again: `COUNT` is made with `.equ` from a label difference, and without `offset` the assembler would treat it as a memory read. My first version of this program crashed on exactly that, which is why the rule is in the book.)

The program also calls the comparator **through a register**: `call rax`, an *indirect* call. It is the same `call` instruction, but the address comes from a register instead of the instruction, which is how a program picks a function at run time (tables of handlers, callbacks, and the PLT stubs themselves). `compare_desc(18, 17)` prints `-1`: 18 sorts before 17.

## 25.8 The buffered file layer

Chapter 21 wrote files with `open`, `write`, and `close`. The library's version is `fopen`, `fprintf`, `fclose`, working on a `FILE *`. File: [`fileio.asm`](fileio.asm) writes three lines.

<!-- expect: ./fileio; cat fileio.out => line 3 -->
<!-- expect: strace -e trace=openat,write,close ./fileio 2>&1 | grep -A2 fileio.out => openat(AT_FDCWD, "fileio.out", O_WRONLY|O_CREAT|O_TRUNC, 0666) = 3 -->
<!-- expect: strace -e trace=openat,write,close ./fileio 2>&1 | grep -A2 fileio.out => write(3, "line 1\nline 2\nline 3\n", 21) = 21 -->
```console
$ ./fileio; cat fileio.out
line 1
line 2
line 3
$ strace -e trace=openat,write,close ./fileio 2>&1 | grep -A2 fileio.out
openat(AT_FDCWD, "fileio.out", O_WRONLY|O_CREAT|O_TRUNC, 0666) = 3
write(3, "line 1\nline 2\nline 3\n", 21) = 21
close(3)                                = 0
$ ltrace ./fileio
fopen("fileio.out", "w")                         = 0x5d1a6953d010
fprintf(0x5d1a6953d010, "line %d\n", 1)          = 7
fprintf(0x5d1a6953d010, "line %d\n", 2)          = 7
fprintf(0x5d1a6953d010, "line %d\n", 3)          = 7
fclose(0x5d1a6953d010)                           = 0
```

Three `fprintf` calls, **one** `write` system call, of all 21 bytes, which happens at `fclose`. That is **buffering**: the library collects text in memory and writes it in large pieces, because a system call is far more expensive than a `memcpy`. Chapter 21's `write_all` made one system call per request. The cost of buffering is that the data is not in the file until the buffer is flushed (by `fclose`, `fflush`, or a full buffer): a program that crashes first loses it, as the broken program of §25.12 shows.

Standard output is buffered too, and *how* depends on where it goes:

<!-- expect: strace -e trace=write ./printf_demo 2>&1 >/dev/null | grep -c '^write' => 1 -->
```console
$ strace -e trace=write ./printf_demo 2>&1 >/dev/null | grep -c '^write'      # stdout is /dev/null (not a terminal)
1
```

Two `printf` calls: 45 and 29 bytes. On a pipe or file, the library writes them in **one** `write` of 74 bytes. On a terminal it flushes at every newline, and the same program makes **two** writes, of 45 and 29 bytes (I ran it under `script` to give it a terminal). The visible difference: when the output is redirected and the program crashes, text printed earlier can be lost. Chapter 21's lesson that "a successful call is not a finished write" shows up again, one layer higher.

The error handling differs from Chapter 21, too. `fopen` returns `NULL` on failure with the reason in the variable `errno` (read it with `perror` or `strerror`); the raw system call returned `-errno` in `rax`. Same information, different convention. That is one more reason to read the manual page's RETURN VALUE section for each function you call.

## 25.9 The other direction: C calls assembly

Everything so far was assembly calling C. For the reverse, write functions that follow the convention and give C a declaration. Files: [`mathlib.asm`](mathlib.asm), [`mathlib.h`](mathlib.h), [`use_mathlib.c`](use_mathlib.c).

```c
/* mathlib.h */
struct min_max { long min; long max; };

long sum_ints(const int *values, size_t count);
int clamp(int x, int low, int high);
struct min_max min_max(const long *values, size_t count);
size_t count_above(const int *values, size_t count, int limit);
```

<!-- expect: ./use_mathlib => sum_ints      = 81 -->
<!-- expect: ./use_mathlib => clamp(25,3,18) = 18, clamp(-4,3,18) = 3, clamp(10,3,18) = 10 -->
<!-- expect: ./use_mathlib => min_max       = -7 .. 1000000000000 -->
<!-- expect: ./use_mathlib => count_above(10) = 4 -->
```console
$ clang -Wall -Wextra -g -o use_mathlib use_mathlib.c mathlib.o
$ ./use_mathlib
sum_ints      = 81
clamp(25,3,18) = 18, clamp(-4,3,18) = 3, clamp(10,3,18) = 10
min_max       = -7 .. 1000000000000
count_above(10) = 4
```

Each function shows a rule:

- **`sum_ints`** reads `int`s (32 bits, signed) and returns a `long` (64 bits). It uses `movsxd` to sign-extend each element, because the C `int` is signed and the `rax` is 64 bits wide. It touches only caller-saved registers, so it saves nothing.
- **`clamp`** takes and returns `int`: `edi`, `esi`, `edx`, and the result in `eax`. The 32-bit register names matter: the upper half of a 64-bit argument register is not guaranteed to be anything when the C type is 32 bits wide.
- **`min_max`** returns a **struct of two `long`s**. A 16-byte structure made of two integers comes back in **`rax` and `rdx`**, the first eight bytes in `rax`, the second in `rdx`. I checked with the compiler: a C function returning such a struct compiles to `mov rax, rdi / mov rdx, rsi / ret`. Chapter 10's `parse_uint` returns value in `rax` and status in `edx`, which is the same shape. (Larger structs are returned through a hidden pointer that the caller passes in `rdi`.)
- **`count_above`** uses `rbx`, which is callee-saved, so it begins with `push rbx` and ends with `pop rbx`.

**The declaration is the whole contract.** The C compiler reads `mathlib.h` and generates calls accordingly, and the assembly can disagree with it silently: if the header says `int` and the code returns 64 bits, or the header says `long` and the code puts a 32-bit result in `eax` and leaves garbage in the upper half, nothing complains. Write the prototype before the function, and put the convention (which register is which argument) in a comment above the assembly, as Chapter 9 taught.

### Testing the convention

A function that clobbers a callee-saved register can pass every test written by someone who never relied on that register. [`abi_check.asm`](abi_check.asm) is a small tool for this:

```c
unsigned abi_check(void *function, long a, long b, long c);
```

It loads a distinctive value into each of `rbx rbp r12 r13 r14 r15`, calls `function(a, b, c)`, and returns a bit mask of the registers that changed (bit 0 = `rbx`, bit 1 = `rbp`, ... bit 5 = `r15`). A correct function gives 0. [`test_abi.c`](test_abi.c) uses it on every function in `mathlib.asm`, and also compares each function's results with a C implementation on 2,000 rounds of random data (including negative values and the whole range of `int`). Alongside is `bad_count.asm`, `count_above` without the `push rbx` and `pop rbx`:

<!-- expect: ./test_abi => abi_check(count_above_bad) = mask 1 (bit 0 = rbx) -->
<!-- expect: ./test_abi => all checks passed -->
```console
$ make test_abi && ./test_abi
abi_check(count_above_bad) = mask 1 (bit 0 = rbx)
all checks passed
```

The tool finds the bug at once, which a plain test of the *results* (still correct) would not; Broken program 2 in §25.12 shows the same bug in a real program where it kills the caller.

> **A note about `-O0`.** The compiled `main` in §25.12 works with the broken assembly when built with `-O0`, and crashes at `-O2`. At `-O0` the compiler keeps variables in memory and rarely relies on callee-saved registers; at `-O2` it keeps them in registers across calls. A function that breaks the convention can therefore survive a debug build and fail only in release. I tested both.

## 25.10 What compilers write

The best way to learn what good assembly looks like is to read the compiler's. Files: [`compiler/sum.c`](compiler/sum.c) (the same two functions as `mathlib.asm`, in C) and [`compiler/Makefile`](compiler/Makefile).

```c
long sum_ints(const int *values, unsigned long count) {
    long total = 0;
    for (unsigned long i = 0; i < count; i++)
        total += values[i];
    return total;
}
```

```console
$ gcc -O0 -S -masm=intel -o gcc_O0.s sum.c      # -S: stop after compiling, write assembly
$ make show                                      # all listings, without the directives
```

I used `-fno-asynchronous-unwind-tables -fcf-protection=none` to remove directives (stack-unwinding data, and `endbr64` instructions that Ubuntu's gcc adds) that would distract here. They are real and useful in production; they just are not the code.

**gcc at `-O0`** (no optimization): every variable lives in memory.

```gas
sum_ints:
    push   rbp
    mov    rbp, rsp
    mov    QWORD PTR [rbp-24], rdi          # values: stored on the stack
    mov    QWORD PTR [rbp-32], rsi          # count
    mov    QWORD PTR [rbp-16], 0            # total
    mov    QWORD PTR [rbp-8], 0             # i
    jmp    .L2
.L3:
    mov    rax, QWORD PTR [rbp-8]           # i is loaded from memory...
    lea    rdx, [0+rax*4]
    mov    rax, QWORD PTR [rbp-24]
    add    rax, rdx
    mov    eax, DWORD PTR [rax]             # values[i]
    cdqe                                    # sign-extend eax to rax
    add    QWORD PTR [rbp-16], rax          # ...and total is updated in memory
    add    QWORD PTR [rbp-8], 1
.L2:
    mov    rax, QWORD PTR [rbp-8]
    cmp    rax, QWORD PTR [rbp-32]
    jb     .L3
    mov    rax, QWORD PTR [rbp-16]
    pop    rbp
    ret
```

This is the style of Chapters 4–9 before you learned to keep values in registers: arguments saved to the frame, a frame pointer, a memory operand for every variable. It is easy to debug (every variable has an address) and slow.

**gcc at `-O2`:**

```gas
sum_ints:
    test   rsi, rsi
    je     .L4
    lea    rcx, [rdi+rsi*4]                 # rcx = the address one past the end of the array
    xor    eax, eax                         # total
.L3:
    movsxd rdx, DWORD PTR [rdi]
    add    rdi, 4                           # the pointer moves; there is no index
    add    rax, rdx
    cmp    rdi, rcx
    jne    .L3
    ret
.L4:
    xor    eax, eax
    ret
```

No frame, no memory variables, and a different loop: instead of an index `i`, the compiler advances the pointer `rdi` and compares it with the end address, so the loop has five instructions. Compare it with `sum_ints` in `mathlib.asm`: same idea, but mine kept an index and an address computation per element. The compiler's version is better, and the lesson is not to beat it but to *read* it: you now know every instruction in it.

**clang at `-O2`** (`clang -O2 -S -masm=intel -fno-asynchronous-unwind-tables`) takes a more aggressive path for the same function. It tests whether `count` is at least 4, and if so runs a loop using `xmm` registers (`movq`, `pcmpgtd`, `punpckldq`, `paddq`): SSE2 instructions that add several values at once, followed by a short scalar loop for the leftover elements. That is **vectorization**. The loop body is much longer, and for large arrays it is faster. I measured the sizes of `sum_ints` in the four builds with `make sizes`:

| build | size of `sum_ints` |
|---|---|
| gcc `-O0` | 82 bytes |
| gcc `-O2` | 35 bytes |
| clang `-O0` | 78 bytes |
| clang `-O2` | 136 bytes |

Optimized does not mean smaller; it means faster, for the compiler's idea of faster. All four builds, linked to the same small `main`, print the same answers (`make run`).

**`clamp`** at `-O2` has no branches at all: gcc writes `cmp / mov / cmovle / cmp / cmovge`, clang `mov / cmp / cmovl / cmp / cmovl`, all conditional moves, as in my hand-written version, but in five instructions each.

### AT&T syntax

Without `-masm=intel`, gcc writes **AT&T syntax**, the default of the GNU toolchain. The same instructions:

| Intel (this book) | AT&T |
|---|---|
| `test rsi, rsi` | `testq %rsi, %rsi` |
| `lea rcx, [rdi+rsi*4]` | `leaq (%rdi,%rsi,4), %rcx` |
| `xor eax, eax` | `xorl %eax, %eax` |
| `movsxd rdx, DWORD PTR [rdi]` | `movslq (%rdi), %rdx` |
| `add rdi, 4` | `addq $4, %rdi` |
| `cmp rdi, rcx` | `cmpq %rcx, %rdi` |

The differences: the **operand order is reversed** (source first, destination last), registers carry `%`, immediates carry `$`, the operand size is a **suffix** on the mnemonic (`q` 64 bits, `l` 32, `w` 16, `b` 8) rather than something implied by the registers, and memory is written `offset(base,index,scale)`. Appendix B §B.9 has the full guide and also the directive `.intel_syntax noprefix` that lets `llvm-mc` read the Intel form, which is how this whole book is written. Real code, error messages, and most documentation of the Linux kernel and of GCC use AT&T, so reading it is worth the hour. `objdump -d` prints AT&T by default; `-M intel` switches it.

## 25.11 Optional bonus: a linker map and an assembler listing

Two files that look alike and do different jobs.

**A listing** is produced by the *assembler*: for each source line, the bytes it became. `llvm-mc --show-encoding` prints it (add `-output-asm-variant=1` for Intel syntax). For `hello_puts.asm` (`make listing`):

```text
main:
        push    rbp                             # encoding: [0x55]
        mov     rbp, rsp                        # encoding: [0x48,0x89,0xe5]
        lea     rdi, [rip + msg]                # encoding: [0x48,0x8d,0x3d,A,A,A,A]
                                                #   fixup A - offset: 3, value: msg, kind: reloc_riprel_4byte_relax_rex
        call    puts@PLT                        # encoding: [0xe8,A,A,A,A]
                                                #   fixup A - offset: 1, value: puts@PLT, kind: FK_PCRel_4
        xor     eax, eax                        # encoding: [0x31,0xc0]
        pop     rbp                             # encoding: [0x5d]
        ret                                     # encoding: [0xc3]
```

The `A`s are the four blank bytes of Chapter 24: the assembler does not know the address of `msg` or `puts` and leaves a **fixup**, which becomes a relocation. Adding up the encodings (1 + 3 + 7 + 5 + 2 + 1 + 1) gives 20 bytes.

**A map** is produced by the *linker* (`make map`; the flag is `-Wl,-Map=hello_puts.map`, which tells the driver to pass `-Map` to the linker): where each input file's sections ended up in the output.

```text
 .text          0x000000000000113c       0x14 hello_puts.o
                0x000000000000113c                main
```

It says: `hello_puts.o` contributes 0x14 = 20 bytes of `.text` at address 0x113c, containing `main`. The same 20 bytes. The map is about *placement* (which file, which section, which address), the listing is about *translation* (which bytes for which line). The map is a few hundred lines long even for this program, because it also lists the C runtime's pieces: search it for your own object file's name.

## 25.12 OSE milestone: the library, called from C

The OSE library's functions were written to the System V convention in Chapter 9, and linked as separate object files in Chapter 24. Now a C program can use them. File: [`ose_from_c.c`](ose_from_c.c), which declares the functions it needs and links `io.o` and `random.o`:

<!-- expect: ./ose_from_c => parse_uint("4294967296") = 0, status 3 -->
<!-- expect: ./ose_from_c => 3d6 twice from the same seed: 9 and 9 (same) -->
<!-- expect: ./ose_from_c => 1000 d6 rolls average 3.44 -->
```console
$ clang -Wall -g -o ose_from_c ose_from_c.c io.o random.o
$ ./ose_from_c
parse_uint("1234") = 1234, status 0
parse_uint("") = 0, status 1
parse_uint("12x4") = 0, status 2
parse_uint("4294967296") = 0, status 3
parse_uint("4294967295") = 4294967295, status 0
written by the assembly write_buf
3d6 twice from the same seed: 9 and 9 (same)
1000 d6 rolls average 3.44
```

`parse_uint` returns two integers (value in `rax`, status in `rdx`), declared in C as a struct of two 64-bit integers, which makes the compiler read both registers. The five inputs are Chapter 10's cases. `rng_seed` and `roll_dice` give the same dice from the same seed, which is how the tests of Chapter 11 work, and a thousand d6 rolls average 3.44, close to the expected 3.5.

**This did not build the first time.** Linking `random.o` into a C program failed:

```text
ld: random.o: relocation R_X86_64_32S against `.bss' can not be used when making a PIE object; recompile with -fPIE
```

`rng_seed_system` had been written `mov rdi, offset rng_state`, which puts the *absolute* address of the variable into the instruction (a 32-bit field the loader would have to patch). The assembly-only programs of earlier chapters were linked as plain, fixed-address executables, where an absolute address is fine. A C toolchain builds position-independent executables by default, which can be loaded anywhere, and the linker refused. This is Chapter 24 §24.5 again, and it is the reason that chapter introduced `[rip + x]`. The fix is the instruction Chapter 24 told you to use for addresses:

```gas
    lea   rdi, [rip + rng_state]    # position-independent
```

The behavior of every earlier program is unchanged (I re-ran all the test suites after the change). A bug that only appeared when the code met a different toolchain is the usual reason to test your library with *another language*.

Two more observations. The library's `strlen` has the same name as the C library's: the linker accepted both without a word, and `readelf -s ose_from_c` lists `strlen` as a `GLOBAL` symbol defined by the program itself. My function does the same job, but a name clash that nobody reports is a reminder that names are global: Chapter 24's local labels exist for a reason. And `printf` buffers while `write_buf` does not, so the program calls `fflush(stdout)` before the assembly writes; without it the lines would appear in the wrong order when the output goes to a pipe.

## 25.13 Optional project: a greeting program for Windows

This section is optional. Nothing later depends on it. The curriculum does not need a Windows installation, and everything in this section builds on Linux with the tools already installed; I ran it with **Wine**, not on Windows (see the end of the section).

### What is different

A Windows program is a **PE** file (Portable Executable), the format built from **COFF** object files, as an ELF program is built from ELF object files. It runs in the same processor mode and uses the same instructions; the differences are in the conventions around them.

| | Linux (System V AMD64, ELF) | Windows (Microsoft x64, PE/COFF) |
|---|---|---|
| integer arguments | `rdi rsi rdx rcx r8 r9` | `rcx rdx r8 r9` |
| further arguments | stack | stack, **above 32 bytes of shadow space** |
| floating-point arguments | `xmm0`–`xmm7` | `xmm0`–`xmm3` (shared position with the integer ones) |
| caller must reserve | nothing | **32 bytes of shadow space** for the callee's register arguments |
| callee-saved | `rbx rbp r12–r15` | `rbx rbp rdi rsi rsp r12–r15`, and `xmm6–xmm15` |
| stack alignment | 16 at the `call` | 16 at the `call` |
| talks to the OS by | `syscall` (stable) | calling functions in DLLs (the stable interface) |
| imports | the dynamic loader, `NEEDED` | an **import table**, one entry per function, naming the DLL |

> **Look it up.** Microsoft's [x64 calling convention](https://learn.microsoft.com/en-us/cpp/build/x64-calling-convention) page (arguments in `RCX, RDX, R8, R9`; "the caller must always allocate sufficient space to store four register parameters"; which registers are nonvolatile) and [x64 software conventions](https://learn.microsoft.com/en-us/cpp/build/x64-software-conventions). The file format is documented in the [PE format](https://learn.microsoft.com/en-us/windows/win32/debug/pe-format) specification.

The most important difference is the last row of the middle part. On Linux this book calls the kernel directly. Windows does not offer that as a supported interface: programs call functions exported by DLLs. `kernel32.dll` (with `KernelBase.dll` beneath it) exports the everyday Win32 functions: `GetStdHandle`, `ReadFile`, `WriteFile`, `ExitProcess`. `ntdll.dll` sits below those and exports the lower-level **Native API** and the small stubs that finally execute the `syscall` instruction. I did not find the numbers of Windows system calls documented as a stable interface, and they differ between Windows versions, so a program that executes `syscall` itself is not portable even across Windows updates; the documented Win32 functions are the contract. (One more name to untangle: `System32` is a **directory**, `C:\Windows\System32`, which holds those DLLs on a 64-bit Windows; there is no file called `system32.dll`.)

### The program

File: [`windows/greet.asm`](windows/greet.asm). It asks for a name, reads a line from standard input, and writes `Hello, <name>!`, using four Win32 functions: `GetStdHandle`, `ReadFile`, `WriteFile`, and `ExitProcess`. It does not use the C library.

```gas
    mov   ecx, STD_INPUT_HANDLE
    call  [rip + __imp_GetStdHandle]    # HANDLE GetStdHandle(DWORD)   rcx = which; result in rax
    mov   rsi, rax                      # rsi = input handle   (rbx, rsi, rdi, r12-r15 survive calls on Windows)
    ...
    mov   rcx, rdi                      # BOOL WriteFile(HANDLE, LPCVOID buf, DWORD len, LPDWORD written, LPOVERLAPPED)
    lea   rdx, [rip + ask]              #   rcx, rdx, r8, r9, then the stack: NOT rdi, rsi, rdx, r10 as for a Linux syscall
    mov   r8d, offset ask_len
    lea   r9, [rsp + BYTES_DONE]
    mov   qword ptr [rsp + ARG5], 0     # the fifth argument lives just above the 32 bytes of shadow space
    call  [rip + __imp_WriteFile]
```

The new ideas:

- **`call [rip + __imp_Name]`**: an *indirect* call through a table slot, the same mechanism as §25.7's `call rax`. The linker builds an **import table** listing the DLLs and function names; at start-up the loader fills in the **import address table** with the real addresses; `__imp_Name` is the label of the slot for `Name`.
- **Shadow space.** The caller reserves 32 bytes at the bottom of its frame for the callee's four register arguments (the callee *may* use it, so the caller may not keep anything there), and the fifth argument goes just above, at `[rsp + 32]`.
- **The frame:** `start` begins with `sub rsp, 136`. The process enters with `rsp ≡ 8 (mod 16)` as on Linux (I measured this under Wine with a four-line program that exits with `rsp & 15`), and 8 + 136 = 144 is a multiple of 16, so every `call` is aligned. The layout (shadow space, fifth argument, a `DWORD` for the byte count, a 64-byte buffer) is documented in constants at the top of the file.
- **Handles in non-volatile registers.** The input and output handles are kept in `rsi` and `rdi`, which survive calls on Windows (they are *caller-saved* on Linux; the two conventions disagree about exactly these registers).
- **Line endings.** A console delivers `Zoe\r\n`; a pipe delivers `Zoe\n`. The program removes any trailing `\r` and `\n`, and writes `\r\n` itself.
- **No `main`.** The entry point is `start`, named on the linker's command line (`/entry:start`), and the program ends with `ExitProcess`, never returning.

(Constants made by label subtraction need `offset` in `mov r8d, offset ask_len`, as in §25.7. I forgot it once more while writing this program: it read memory at address 6 and crashed under Wine. A reminder that the rule has no exceptions.)

### Building it on Linux

```console
$ cd windows
$ make
llvm-mc -filetype=obj -triple=x86_64-pc-windows-msvc -g -o greet.obj greet.asm
llvm-dlltool -m i386:x86-64 -D kernel32.dll -d kernel32.def -l kernel32.lib
lld-link /entry:start /subsystem:console /nodefaultlib /out:greet.exe greet.obj kernel32.lib
$ make run
Name: Hello, Zoe!
```

(`make run` pipes `Zoe` into the program under Wine.) The steps:

- `llvm-mc -triple=x86_64-pc-windows-msvc` assembles for Windows: the output is a **COFF** object (`greet.obj`), and the relocation types have Windows names (`IMAGE_REL_AMD64_REL32`, listed by `llvm-objdump -r greet.obj`).
- An **import library** (`kernel32.lib`) tells the linker which DLL exports each name. On Windows the Windows SDK provides the real one; here `llvm-dlltool` builds one from the four names in `kernel32.def`.
- `lld-link` is LLVM's linker for Windows. It is in the `lld` package on Ubuntu (`sudo apt install lld`) and in the Windows LLVM release. If it is not installed, the Makefile falls back to GNU `ld -m i386pep`, which also links PE files; I built and ran the program with both linkers and got the same output.

`make show` prints the result in the inspection tools. `llvm-readobj --coff-imports greet.exe` lists the import table:

```text
Import {
  Name: kernel32.dll
  Symbol: GetStdHandle (0)
  Symbol: ReadFile (0)
  Symbol: WriteFile (0)
  Symbol: ExitProcess (0)
}
```

`file greet.exe` reports a `PE32+ executable` for `MS Windows`, `(console), x86-64`. That is the equivalent of `readelf -d` showing `NEEDED`: the executable names what it needs, and the loader finds it.

### Building it on Windows

Install LLVM from the official LLVM releases ([github.com/llvm/llvm-project/releases](https://github.com/llvm/llvm-project/releases); the Windows packages are named `clang+llvm-...-x86_64-pc-windows-msvc`) and the Windows SDK (it comes with Visual Studio or the Build Tools; the SDK's `kernel32.lib` is the import library). In an "x64 Native Tools Command Prompt", which sets the `LIB` variable to the SDK's library directories:

```text
llvm-mc -filetype=obj -triple=x86_64-pc-windows-msvc -o greet.obj greet.asm
lld-link /entry:start /subsystem:console /nodefaultlib greet.obj kernel32.lib
greet.exe
```

I have not run these three commands on a Windows machine: my build used Linux and Wine, as above. They follow LLVM's [Windows support](https://lld.llvm.org/windows_support.html) documentation and the Microsoft pages on [`/ENTRY`](https://learn.microsoft.com/en-us/cpp/build/reference/entry-entry-point-symbol) and [`/SUBSYSTEM`](https://learn.microsoft.com/en-us/cpp/build/reference/subsystem-specify-subsystem). If a step differs on your machine, it is the first thing to fix in the next edition of this book.

> **A C environment on Windows.** If you want to compile C on Windows itself, the two sensible choices are **MSYS2** ([msys2.org](https://www.msys2.org/); use the UCRT64 or CLANG64 environment) and **LLVM/Clang** from the official LLVM releases with the Windows SDK. Their own documentation is the reference for installing them.

> **Look it up.** The four functions: [`GetStdHandle`](https://learn.microsoft.com/en-us/windows/console/getstdhandle), [`ReadFile`](https://learn.microsoft.com/en-us/windows/win32/api/fileapi/nf-fileapi-readfile), [`WriteFile`](https://learn.microsoft.com/en-us/windows/win32/api/fileapi/nf-fileapi-writefile), [`ExitProcess`](https://learn.microsoft.com/en-us/windows/win32/api/processthreadsapi/nf-processthreadsapi-exitprocess). Which register holds each argument? Which argument goes on the stack?

## 25.14 Guided exercises

Solutions are in `exercises/solutions/ch25/`; `python3 -I check_ch25.py` there builds and checks them.

1. **Two traces.** Run `hello_puts` and `printf_demo` under `ltrace` and `strace` (on a pipe: `... | cat`). Before you do, predict: how many `write` system calls does each program make, and how many bytes in each? Then run them on a terminal too and compare.
2. **Reverse the arguments.** Change `args.asm` so it prints the arguments in reverse order with `puts`. (Watch the alignment and what you keep in callee-saved registers.)
3. **Dice from the library.** Write `rolls.asm`: `srand(42)`, then print five rolls of `rand() % 6 + 1` with `printf`. Write the same program in C and compare the output.
4. **A date.** Modify `timefmt.asm` to print time 0 as `1970-01-01` using `strftime` with `%Y-%m-%d`. Count the frame size on paper first.
5. **Count the pushes.** Write four tiny functions that push 0, 1, 2, and 3 registers, each recording `rsp & 15`, and print the four numbers. Which of them could call `printf` without adjusting `rsp`?
6. **A function for C.** Write `max3(a, b, c)` in assembly, with a C test program that compares it with the obvious C version on 100,000 random triples (include negative numbers: which jump or `cmov` condition do you need?). Test it with `abi_check`.
7. **Windows (optional).** Change `greet.asm` so that the process exit code is the number of characters in the name. How do you read the exit code under Wine (`echo $?`)?

## 25.15 Independent challenge

Sort an array of **records** by name with `qsort`. Each record is 24 bytes: a 16-byte zero-terminated name, a 4-byte score, and 4 bytes of padding. The comparator receives the addresses of two records; because the name is the first field, the record's address is also the name's address, so it can pass both straight to `strcmp`. Print `name: score` for each record afterward. (What does the comparator have to do about the stack, given that it calls `strcmp`?)

## 25.16 Broken programs

Two, in `debugging/broken/`. Diagnose each with LLDB; the solutions explain what the debugger shows.

- [`25-misaligned-printf/`](../../debugging/broken/25-misaligned-printf/): the program crashes, and when its output goes to a pipe it prints *nothing at all*, though the first `printf` ran. Find the instruction that faults, and say what it needs. (Hint: §25.3, and the buffering of §25.8.)
- [`25-clobbered-rbx/`](../../debugging/broken/25-clobbered-rbx/): an assembly function called from C. The first result is right; then the program crashes with a fault address of `0x7`. The assembly function is not the only place to look. (Hint: §25.9; compile and run `main.c` with `-O0` and then with `-O2`.)

## 25.17 Documentation exercise

1. In `man 3 fgets`, find what the function returns at end of input, and what it does with the newline. Which of the two did `readname.asm` have to deal with?
2. In the System V psABI (§3.2.3), find what `%al` means for a variadic call. Does the specification say "the number of vector registers used", or an upper bound? Why does the difference matter?
3. On Microsoft's x64 calling convention page, find how many bytes of shadow space the caller must allocate, and which registers are nonvolatile. Compare them with the table in Appendix C §C.6.
4. In `man 3 qsort`, find what the comparison function must return, and what the standard says if two elements compare equal.

## 25.18 Summary

- A **function call** into a library follows the System V convention (`rdi rsi rdx rcx r8 r9`, result in `rax`, `rbx rbp r12–r15` preserved); a **system call** uses `syscall` and `r10` as its fourth argument.
- A program with `main` is linked by the C compiler driver, which adds the C runtime: `_start` calls `__libc_start_main`, which calls `main(argc, argv)`.
- `rsp` must be a multiple of 16 at every `call`. Count pushes and `sub`s; a misaligned call may work for months and then crash on a `movaps`.
- A variadic call needs `al` set to the number of vector registers used. Doubles go in `xmm0`, `xmm1`, ...; extra integer arguments go on the stack.
- The library's records (`struct tm`) have layouts you must take from the header, padding included.
- Function pointers are addresses; `call reg` calls through one. Callbacks must obey the convention too.
- Library I/O is **buffered**: `ltrace` shows the library calls, `strace` the system calls; three `fprintf` calls made one `write`.
- C can call assembly through a prototype that is trusted blindly. A function that returns two integers in a 16-byte struct uses `rax:rdx`. Test callee-saved registers with a tool like `abi_check`.
- Reading compiler output is learning: `-O0` keeps everything in memory; `-O2` removes the frame and may vectorize. AT&T syntax is Intel syntax with a different spelling.
- A listing says which bytes each source line became; a map says where each file's sections went.
- Windows differs in argument registers (`rcx rdx r8 r9`), shadow space, which registers are preserved, how it reaches the OS (DLL imports), and the file format (PE/COFF).

## 25.19 Transfer: other languages

C is the language whose ABI everyone else speaks. Rust, Zig, and Python all have a way to call the assembly functions of §25.9, which are written to the System V convention and know nothing about any of them. I built and ran all three from `reference/language-checks/` (`make ch25`) against the same `mathlib.o`. Tested with rustc 1.99.1, Zig 0.17.1, and Python 3.14.4.

**Rust** declares the foreign functions in an `unsafe extern "C"` block, and a `#[repr(C)]` struct for the two-`long` return value:

```rust
#[repr(C)]
struct MinMax { min: c_long, max: c_long }

unsafe extern "C" {
    fn sum_ints(values: *const c_int, count: usize) -> c_long;
    fn min_max(values: *const c_long, count: usize) -> MinMax;
}
```

**Zig** is the same idea: `extern fn` and `extern struct`; the C types are `c_int`, `c_long`.

```zig
const MinMax = extern struct { min: c_long, max: c_long };
extern fn sum_ints(values: [*]const c_int, count: usize) c_long;
extern fn min_max(values: [*]const c_long, count: usize) MinMax;
```

Both printed the same lines as the C program (`sum_ints = 81`, `clamp(25,3,18) = 18`, `min_max = -7 .. 1000000000000`), and both can call `puts` the same way. Both languages have their own output buffers, apart from libc's: when I mixed `puts` with Rust's `println!`, the lines came out of order until I called `fflush` on libc's side, the same effect as §25.12's `fflush(stdout)`. In both languages the declaration is `unsafe` (Rust) or simply trusted (Zig): the compiler cannot check the assembly against it, exactly as the C compiler cannot.

**Python** calls into a shared library with `ctypes`. I built one from the same object file (`clang -shared -o libmath.so mathlib.o`; the assembly is position-independent, so this works) and declared each function's types:

```python
lib = ctypes.CDLL("./libmath.so")
lib.sum_ints.argtypes = [ctypes.POINTER(ctypes.c_int), ctypes.c_size_t]
lib.sum_ints.restype = ctypes.c_long
```

The declaration is not decoration: it **is** the call. Python cannot read your assembly, so it assumes every function returns a 32-bit `int` unless told otherwise. I tested what that costs, with three numbers that add up to 6,000,000,000:

```console
sum_ints of three 2e9 values, declared correctly: 6000000000
... with the default restype (int):  1705032704
```

1,705,032,704 is 6,000,000,000 minus 2³²: the upper 32 bits of `rax` were thrown away, with no error. C has this problem too, if the header lies; Python simply makes it easy to forget the header.

The pattern across all four languages: the **ABI is a data format for function calls**, written once, and any language that can describe a function to it, with the right integer sizes, can call any other.
