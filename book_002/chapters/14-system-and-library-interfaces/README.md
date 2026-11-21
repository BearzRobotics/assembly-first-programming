# Chapter 14 — System and Library Interfaces

<!-- diagrams: 6 -->

**Prerequisites:** [Chapter 1](../01-what-is-reverse-engineering/README.md) (the investigation loop, a first `strace` and `ltrace`), [Chapter 3](../03-identifying-an-executable/README.md) (imports and `DT_NEEDED`), [Chapter 4](../04-reading-disassembly/README.md) (the PLT and GOT), [Chapter 6](../06-working-in-ghidra/README.md) (Ghidra scripts), and from Book 1: [Chapter 2](../../../book_001/chapters/02-first-executable/README.md) (system calls), [Chapter 21](../../../book_001/chapters/21-files/README.md) (files), [Chapter 22](../../../book_001/chapters/22-debugging/README.md) (`strace` as a first look) and [Chapter 25](../../../book_001/chapters/25-c-ffi/README.md) (calling C library functions, `ltrace`).

**By the end of this chapter you can:**
- Say where a program meets the operating system and the C library, and which tool sees which boundary.
- Read an `strace` and an `ltrace` fluently: filter them, follow children, get a stack trace for any call, and decode what the arguments mean.
- Find the system calls of a program that has **no C library** (a static program), by reading the `syscall` instruction and the number loaded before it, with a Ghidra script.
- Rebuild a process's **table of file descriptors** from a trace, and explain why the numbers repeat.
- Observe sockets, processes, signals and memory, and read what `/proc` says about a live process.
- Take an **interface census** of an unknown program and write it up as a table: interface, evidence, purpose, confidence.
- Connect a runtime observation back to the function that caused it in a stripped program.

## 14.1 The boundary

In the earlier chapters you looked **inside** a program: its bytes, its instructions, its functions. A program is not only what is inside it. Everything it does that matters to anyone else (reads a file, opens a connection, starts another program, asks for memory) it does by asking something outside itself: the C library, and below it the kernel. These requests cross a **boundary**, and a boundary is a good place to stand. You do not have to understand the program's own logic to see what it asks for, and what a program asks for says a great deal about what it is.

```text
        your program's own code          what you reverse engineer in Chapters 4 to 13
   +------------------------------+
   |  main, parse_args, hash, ... |
   +--------------+---------------+
                  |  call fopen("tool.conf", "r")           <-- ltrace sees this boundary
   +--------------v---------------+       (library calls: names, arguments, results)
   |  the C library (libc.so.6)   |
   |  fopen -> open -> openat     |
   +--------------+---------------+
                  |  syscall   (rax = 257, rdi = AT_FDCWD, ...)   <-- strace sees this boundary
   +--------------v---------------+       (system calls: numbers, arguments, results, errors)
   |  the kernel                  |
   |  files, sockets, processes,  |
   |  memory, signals, time       |
   +------------------------------+
        gdb (catch syscall) and Ghidra (the SYSCALL instruction) can see it from inside and from the file
```

Three facts organize this chapter:

1. **A system call is the only way to do anything outside your own memory.** A C library function such as `fopen` is code in the library that ends in a `syscall` instruction. The kernel's numbered list of system calls is short (385 on this machine) and stable, which makes it the most reliable thing you can observe.
2. **A library call is a clue, not a fact.** `ltrace` shows the program's *intentions* (`fopen`), `strace` shows what actually reached the kernel (`openat`), and the two do not always match one to one. §14.3 and §14.7 show cases where they differ.
3. **A program that is statically linked, or avoids the C library, hides its library calls but not its system calls.** The `syscall` instruction cannot be hidden; it can only be disguised. §14.4 shows how to find it anyway.

Every sample in this chapter is a small program written for it, listed in `samples/`; the sources are the answer key (the two the exercises ask you to investigate, `unknown2` and the exercises' programs, are given to you only as binaries). The running case study ([curl 8.23.0](../../case-study/README.md)) appears from §14.7 on. The toolchain is pinned: GCC 15.2.0, glibc 2.43, `strace` 6.19, `ltrace` 0.7.91, Ghidra 12.2. A different version may print different numbers; where a number depends on one, the text says so, and the chapter's tests fail if it changes.

> **Look it up.** `man 2 syscalls` lists the kernel's system calls and when each appeared; `man 2 syscall` gives the register convention for the x86-64 `syscall` instruction (`rax` number, then `rdi rsi rdx r10 r8 r9`); `man 1 strace` and `man 1 ltrace` are the references for every option used below. The number-to-name table this chapter uses is generated from the kernel header `/usr/include/x86_64-linux-gnu/asm/unistd_64.h` by `syscall-table.sh`:

<!-- expect: ./syscall-table.sh | wc -l => 385 -->

<!-- run: ./syscall-table.sh | sed -n '/^1 /p;/^39 /p;/^60 /p;/^257 /p' -->
```text
$ ./syscall-table.sh | sed -n '/^1 /p;/^39 /p;/^60 /p;/^257 /p'
1 write
39 getpid
60 exit
257 openat
```

## 14.2 System calls, observed

The first sample is **`unknown2`**, a small tool. You get it stripped; its source is the answer key for the challenge in §14.12, so do not open `samples/unknown2.c` yet. Run it under `strace` with a configuration file we make for it (the demonstration scripts are in [`demos.sh`](demos.sh); each one is a short pipeline whose core is the `strace`, `ltrace`, `gdb` or Ghidra command described in the text):

```console
$ TOOL_CONF=out/demo/tool.conf strace -e trace=openat,read,write,connect,nanosleep ./out/unknown2
```

(The pipeline in `demos.sh` removes the loader's own opens and the program's standard output; everything it prints is below.)

<!-- run: ./demos.sh unknown_strace -->
```text
$ ./demos.sh unknown_strace
openat(AT_FDCWD, "out/demo/tool.conf", O_RDONLY) = 3
read(3, "log=out/demo/tool.log\npeer=18399"..., 4096) = 33
read(3, "", 4096)                       = 0
openat(AT_FDCWD, "out/demo/tool.log", O_WRONLY|O_CREAT|O_APPEND, 0666) = 3
connect(4, {sa_family=AF_INET, sin_port=htons(18399), sin_addr=inet_addr("127.0.0.1")}, 16) = -1 ECONNREFUSED
write(3, "start on Linux\npeer unreachable\n", 32) = 32
+++ exited with 0 +++
```

Read it line by line, as in Chapter 1: the **observation** is the line, the **hypothesis** is what it means.

| Line | What it tells you |
|---|---|
| `openat(AT_FDCWD, "out/demo/tool.conf", O_RDONLY) = 3` | The program opens a file whose name it was *given*. We never typed that name on its command line: it came from the environment variable `TOOL_CONF`, which `strace` does not show (the library call `getenv` does: §14.3). The result `3` is a **file descriptor**, the program's handle for the file. |
| `read(3, "log=out/demo/tool.log\npeer=18399"..., 4096) = 33` | It reads the whole file in one call (33 bytes) and the contents are shown: a configuration file of `key=value` lines. `strace` shows only the first 32 bytes by default (`-s` changes that). |
| `read(3, "", 4096) = 0` | A read that returns 0 means end of file. |
| `openat(... "out/demo/tool.log", O_WRONLY\|O_CREAT\|O_APPEND, 0666) = 3` | It opens a log file named *in* the configuration, for appending, creating it if needed. The descriptor number 3 is reused: the configuration file was closed in between (not shown, because the filter above hides `close`). |
| `connect(4, {sa_family=AF_INET, sin_port=htons(18399), sin_addr=inet_addr("127.0.0.1")}, 16) = -1 ECONNREFUSED` | A TCP connection to the local machine, to the port that the configuration's `peer=` line named. Nothing was listening, so it failed with a decoded error. |
| `write(3, "start on Linux\npeer unreachable\n", 32) = 32` | It wrote its log in one piece, at the end. |

Three habits make `strace` output readable:

- **Filter.** `-e trace=openat,read,write` shows only those calls; `-e trace=file` (anything with a file name), `-e trace=network`, `-e trace=process` and `-e trace=memory` are *groups*. A full trace of even a tiny program is dozens of lines (about 50 for `unknown2`), most of them start-up noise (the dynamic loader, Chapter 3) before the first line of interest.
- **Make the strings long enough.** `-s 200` shows 200 bytes of each string instead of 32.
- **Add the time and the cost.** `-tt` prints a timestamp, `-T` the time each call took, `-c` a summary table; a call that took a second is where the program waits.

A trace of a failing run is as informative as one of a working run. Take away the configuration file:

<!-- run: ./demos.sh unknown_strace_noconf -->
```text
$ ./demos.sh unknown_strace_noconf
openat(AT_FDCWD, "/nonexistent", O_RDONLY) = -1 ENOENT (No such file or directory)
write(2, "no configuration\n", 17no configuration
)      = 17
+++ exited with 4 +++
```

The program asked for `/nonexistent` (the value we gave `TOOL_CONF`), got `ENOENT` ("no such file or directory"), printed a message to descriptor **2** (standard error), and exited with status **4**. Two things to carry forward: the exit status is a *return value you can read straight off the trace* (`exited with 4`), and a program's error messages are strings in the binary, so `strings` ([Chapter 1](../01-what-is-reverse-engineering/README.md)) would have found `no configuration` before you ran anything.

## 14.3 Library calls, and what a binary imports

`ltrace` shows the *library* boundary. The same run, with only the calls of interest and the pointers and process numbers made repeatable (`norm.py`):

<!-- run: ./demos.sh unknown_ltrace -->
```text
$ ./demos.sh unknown_ltrace
unknown2->getenv("TOOL_CONF")                    = "out/demo/tool.conf"
unknown2->fopen("out/demo/tool.conf", "r")       = PTR
unknown2->fgets("log=out/demo/tool.log\n", 128, PTR) = PTR
unknown2->fgets("peer=18399\n", 128, PTR) = PTR
unknown2->fgets("peer=18399\n", 128, PTR) = nil
unknown2->uname(PTR)                  = 0
unknown2->fopen("out/demo/tool.log", "a")        = PTR
unknown2->fprintf(PTR, "start on %s\n", "Linux") = 15
unknown2->connect(4, PTR, 16, PTR) = -1
unknown2->nanosleep({0, 10000000}, nil)          = 0
+++ exited (status 0) +++
```

This answers what `strace` could not. `getenv("TOOL_CONF")` is how the program learned the file name, and `fgets` shows the configuration file *line by line*, as the program sees it. `fopen(..., "a")` is the log opened in append mode: `"a"` is a library-level word that `strace` showed as `O_WRONLY|O_CREAT|O_APPEND`. `connect(4, PTR, 16, PTR) = -1` does not decode the address, because `ltrace` does not know the structure's layout: it shows a pointer. The two tools are complementary: `ltrace` shows *intent*, `strace` shows *effect*. The program here is stripped (`unknown2`): `ltrace` still names every call, because it reads the **dynamic symbol table**, the part of the file that must survive stripping. You met it in [Chapter 3](../03-identifying-an-executable/README.md); it is also an inventory of what the program imports:

<!-- run: ./demos.sh imports -->
```text
$ ./demos.sh imports
U atoi@GLIBC_2.2.5
U close@GLIBC_2.2.5
U connect@GLIBC_2.2.5
w __cxa_finalize@GLIBC_2.2.5
U fclose@GLIBC_2.2.5
U fgets@GLIBC_2.2.5
U fopen@GLIBC_2.2.5
U fprintf@GLIBC_2.2.5
U fwrite@GLIBC_2.2.5
U getenv@GLIBC_2.2.5
w __gmon_start__
U htons@GLIBC_2.2.5
U inet_pton@GLIBC_2.2.5
w _ITM_deregisterTMCloneTable
w _ITM_registerTMCloneTable
U __libc_start_main@GLIBC_2.34
U nanosleep@GLIBC_2.2.5
U send@GLIBC_2.2.5
U socket@GLIBC_2.2.5
U strcspn@GLIBC_2.2.5
U strncmp@GLIBC_2.2.5
U strncpy@GLIBC_2.2.5
U uname@GLIBC_2.2.5
```

`U` means "undefined here, to be provided by a library": a **import**; `w` means "weak". The `@GLIBC_2.2.5` suffix is a **symbol version**: the program was linked against the interface of glibc 2.2.5 for that function, which is why a binary built today still runs against a library from twenty years ago. The list is already a summary of the program: `getenv`, `fopen`, `fgets`, `fprintf` (reads and writes text files), `inet_pton`, `htons`, `socket`, `connect`, `send` (a client of the network), `uname`, `nanosleep`. And which libraries are required:

<!-- run: ./demos.sh needed -->
```text
$ ./demos.sh needed
[libc.so.6]
```

Two more ways to watch the loader and the libraries: `ldd program` lists the libraries and where they were found (it *runs the loader*, so never use `ldd` on a program you do not trust: use `readelf -d` as above), and the environment variable `LD_DEBUG=libs` (or `=symbols`, `=bindings`) makes the loader print what it does. `ltrace` and `LD_DEBUG` need the program to be dynamically linked; the next section is about the programs for which that is not true.

> **Look it up.** `man 7 ld.so` (the dynamic loader and `LD_DEBUG`); `man 3 getenv`; and for `ltrace`, which the book uses as an *observation* tool and not as a reference, `man 1 ltrace`, section "BUGS".

## 14.4 No library to name the calls: the `syscall` instruction

A statically linked program contains its C library, and its imports table is empty: there is no `fopen` to read in the dynamic symbol table. A program written without the C library at all has nothing but its own code. Neither can be examined with `ltrace`. The system calls are still there, and the instruction that makes them is always the same, `syscall` (bytes `0f 05`), with the call number in `eax`. `rawsys` is such a program (`-static -nostdlib`, [`samples/rawsys.c`](samples/rawsys.c)):

<!-- listing: samples/rawsys.c:1-15 -->
```c
/* rawsys.c - a program with NO C library: it asks the kernel for things with the syscall instruction itself.
   Built static, -nostdlib. Its disassembly has no "write" to read: only a number in eax before each syscall. */
static long sys3(long n, long a, long b, long c) {
    long r;
    __asm__ volatile("syscall" : "=a"(r) : "a"(n), "D"(a), "S"(b), "d"(c) : "rcx", "r11", "memory");
    return r;
}
static const char msg[] = "raw hello\n";
void _start(void) {
    sys3(39, 0, 0, 0);                 /* getpid  */
    sys3(1, 1, (long)msg, sizeof msg - 1); /* write(1, msg, 10) */
    sys3(2, (long)"/no/such/file", 0, 0);  /* open("/no/such/file", O_RDONLY) -> -ENOENT */
    sys3(60, 3, 0, 0);                 /* exit(3) */
    for (;;) {}
}
```

Under `strace` the calls are named for you, because `strace` watches the kernel:

<!-- run: ./demos.sh rawsys_strace -->
```text
$ ./demos.sh rawsys_strace
getpid()                                = P1
write(1, "raw hello\n", 10)             = 10
open("/no/such/file", O_RDONLY)         = -1 ENOENT (No such file or directory)
exit(3)                                 = ?
+++ exited with 3 +++
```

But suppose you have only the file, not a running program. Read the disassembly and look for the number loaded just before each `syscall`:

<!-- run: ./demos.sh rawsys_dis -->
```text
$ ./demos.sh rawsys_dis
mov    eax,0x27
syscall
mov    eax,0x1
mov    edx,0xa
syscall
mov    eax,0x2
syscall
mov    eax,0x3c
mov    edi,0x3
syscall
```

`mov eax, 0x27` is 39, `getpid`; `mov eax, 0x1` is 1, `write` (with `edx = 0xa` as its length: ten bytes); `0x2` is `open`; `0x3c` is 60, `exit`, with `edi = 3` its status. The table of §14.1 turns the numbers into names, and you have recovered the program's system-call behavior from the bytes alone. This is **static** system-call analysis, and the script `ReSyscalls.java` automates it in Ghidra: for each `SYSCALL` instruction, look back up to twelve instructions for a `MOV` of a constant into `eax` or `rax`.

<!-- listing: ghidra-scripts/ReSyscalls.java:25-43 -->
```java
        while (it.hasNext()) {
            Instruction ins = it.next();
            if (!ins.getMnemonicString().equals("SYSCALL")) continue;
            Long num = null;
            Instruction p = ins.getPrevious();
            for (int back = 0; p != null && back < 12 && num == null; back++, p = p.getPrevious()) {
                if (!p.getMnemonicString().equals("MOV") || p.getNumOperands() != 2) continue;
                Register dst = p.getRegister(0);
                if (dst == null || !(dst.getName().equals("EAX") || dst.getName().equals("RAX"))) continue;
                Scalar s = p.getScalar(1);
                if (s != null) num = s.getUnsignedValue();
                break;
            }
            Function f = getFunctionContaining(ins.getAddress());
            String fn = f == null ? "?" : f.getName();
            if (num != null) known++; else unknown++;
            println(String.format("%s %-14s %5s %s", ins.getAddress(), fn, num == null ? "?" : num.toString(),
                    num == null ? "(not a constant here)" : names.getOrDefault(num, "?")));
        }
```

<!-- run: ./syscalls.sh out/rawsys -->
```text
$ ./syscalls.sh out/rawsys
00401014 _start            39 getpid
0040102a _start             1 write
0040103e _start             2 open
0040104a _start            60 exit
sites: 4, resolved: 4, unresolved: 0
```

(The script runs Ghidra headless as in [Chapter 6](../06-working-in-ghidra/README.md); `syscalls.sh` is the wrapper.) Now the harder case: the same analysis of an ordinary program (`fetchsample`, a network client) linked statically, with a C library inside it. It takes about a minute, because Ghidra analyzes the whole library:

<!-- run: ./demos.sh static_ghidra -->
```text
$ ./demos.sh static_ghidra
sites: 137, resolved: 133, unresolved: 4
most common calls:
     51 futex
     13 rt_sigprocmask
      5 arch_prctl
      5 tgkill
      4 fcntl
      3 brk
```

137 sites, 133 resolved. The most common call is `futex`, which is the library's thread locking, nothing the program's own code asked for: **in a static program the system calls of the library drown the program's own**, so you must look at the callers of the interesting ones. And 4 sites are "not a constant here". They are in the library's wrappers for *cancellable* calls (`__syscall_cancel` and its relatives; this is glibc 2.43, and other versions arrange it differently): the *cancellable* calls (`read`, `write`, `connect`, `send`, `recv` and others) all go through one wrapper, which receives the number as an **argument** and makes the `syscall` itself. No constant sits next to that instruction. The number is chosen by the *caller*, as the seventh argument, which an x86-64 call pushes on the stack. `ReCallers.java` follows it:

<!-- run: ./demos.sh static_callers -->
```text
$ ./demos.sh static_callers
0041d71d close                          3 close
0041d7d4 fcntl                         72 fcntl
0041d8a2 open                         257 openat
0041d909 read                           0 read
0041d929 write                          1 write
0041ea7b connect                       42 connect
0041eaaa recv                          45 recvfrom
0041eada send                          44 sendto
0043df92 getrandom_vdso               318 getrandom
004680f6 openat                       257 openat
callers: 10
```

Now `connect` is 42, `recv` calls `recvfrom` (45) and `send` calls `sendto` (44), and, a surprise worth remembering, **`open` calls `openat` (257)**: a C program that calls `open` has no `open` system call in it. Reading the kernel's numbers off the callers is the general technique when a wrapper hides them: find the function that makes the `syscall`, find who calls it, and read the constants. Chapter 11 returns to recovering the arguments of calls the same way.

## 14.5 Return values and `errno`

The system call convention returns its result in `rax`, and a **failure is a small negative number**: `-errno`. The C library turns that into the familiar pair: it stores the positive number in the thread-local `errno` and returns `-1`. In `rawsys` there is no library, so the raw value is visible. A `catch syscall` in `gdb` stops at the return from the `open` call and shows `rax`:

<!-- run: ./demos.sh errno_gdb -->
```text
$ ./demos.sh errno_gdb
Catchpoint 1 (returned from syscall open), _start ()
$1 = -2
$2 = 0xfffffffffffffffe
```

`-2` is `-ENOENT`: error number 2, "no such file or directory" (`man 3 errno` has the table; `strace` prints it decoded). In a program that uses the library, the *check* appears in the disassembly as a comparison of the return value with `-1`, and the *use* of `errno` as a call to `__errno_location`, which returns the address of the thread's `errno`. When you read a function in Ghidra and see `*(int *)__errno_location()`, the program is deciding what to do about the error; that decision (retry on `EINTR`, give up on `ENOENT`, report on anything else) is a significant part of its behavior.

## 14.6 File descriptors are the program's state

Every open file, socket, pipe and device is a small integer index into a table the kernel keeps for the process. The program refers to it only by that number, so **the meaning of a number depends on the history of the calls that created it**. A trace tells you the history. The table is state you can *rebuild*: `fdtable.py` reads a trace (`strace -f -o FILE`) and applies each call that creates, copies or closes a descriptor (the rules are in its header). The sample `fdwalk` does a little of each, and then prints its own real table, so the answer is known:

<!-- listing: samples/fdwalk.c:11-35 -->
```c
int main(void) {
    int a = open("/etc/hostname", O_RDONLY);          /* a regular file                       */
    int b = open("/dev/null", O_WRONLY);              /* a device                             */
    int c = dup(a);                                   /* a second name for the same file      */
    int p[2];
    pipe(p);                                          /* two descriptors, a pipe              */
    int sv[2];
    socketpair(AF_UNIX, SOCK_STREAM, 0, sv);          /* two connected sockets                */
    dup2(b, 12);                                      /* a descriptor at a chosen number      */
    close(a);                                         /* closed: its number (3) is free again ...        */
    close(p[1]);
    int d = open("/etc/passwd", O_RDONLY | O_CLOEXEC); /* ... the LOWEST free number: 3 */
    (void)c; (void)d;
    DIR *dir = opendir("/proc/self/fd");
    int dfd = dirfd(dir);
    struct dirent *e;
    printf("open at the end:");
    while ((e = readdir(dir)))
        if (e->d_name[0] != '.' && atoi(e->d_name) != dfd) {
            printf(" %s", e->d_name);
        }
    printf("\n");
    closedir(dir);
    return 0;
}
```

<!-- run: ./demos.sh fdwalk_real -->
```text
$ ./demos.sh fdwalk_real
open at the end: 0 1 2 3 4 5 6 8 9 12
```

(Descriptors `0 1 2` are the standard streams; `7` is missing because the program, by design, excludes the descriptor it uses to list the others.) Now the same table, **rebuilt from the trace alone**:

<!-- run: ./demos.sh fdwalk_rebuilt -->
```text
$ ./demos.sh fdwalk_rebuilt
descriptors open at the end:
    0  stdin
    1  stdout
    2  stderr
    3  /etc/passwd
    4  /dev/null
    5  /etc/hostname (dup of 3)
    6  pipe (read end)
    8  socket pair
    9  socket pair
   12  /dev/null (dup of 4)
```

The reconstruction agrees with the real table, number for number, and says what each descriptor is. Two things in the program defeat a first guess and both appear in the step-by-step trace:

<!-- run: ./demos.sh fdwalk_steps -->
```text
$ ./demos.sh fdwalk_steps
dup(3) -> 5   table: 0, 1, 2, 3, 4, 5
pipe2 -> 6, 7   table: 0, 1, 2, 3, 4, 5, 6, 7
socketpair -> 8, 9   table: 0, 1, 2, 3, 4, 5, 6, 7, 8, 9
dup2(4) -> 12   table: 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 12
close(3)   table: 0, 1, 2, 4, 5, 6, 7, 8, 9, 12
close(7)   table: 0, 1, 2, 4, 5, 6, 8, 9, 12
openat -> 3   table: 0, 1, 2, 3, 4, 5, 6, 8, 9, 12
openat -> 7   table: 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 12
close(7)   table: 0, 1, 2, 3, 4, 5, 6, 8, 9, 12
```

- **The kernel gives out the lowest free number.** After `close(3)` the next `openat` returns `3` again, now for a different file: the number 3 was `/etc/hostname`, and is now `/etc/passwd`. If you track descriptors by number alone, instead of by *history*, you will confuse them. This is why a trace says "descriptor 3" only in context.
- **`dup`, `dup2` and `pipe` make several numbers for one thing.** Descriptors 3 and 5 were the same open file for a while (`dup`); `dup2(4, 12)` put `/dev/null` at a number the program chose.

```text
   after openat, openat, dup        after close(3), then openat (the number is reused)

   0 1 2 stdin out err              0 1 2 stdin out err
   3 ---> /etc/hostname             3 ---> /etc/passwd          <- a NEW file under an OLD number
   4 ---> /dev/null                 4 ---> /dev/null
   5 ---> /etc/hostname (dup of 3)  5 ---> /etc/hostname (the dup survives)
```

For a program you cannot rerun, the same table for a **live process** is in `/proc` (§14.10).

## 14.7 Sockets: reading a conversation

The network is an interface too, and the kernel is where you can see it. The sample `fetchsample` is a tiny HTTP client. We run it against a local web server (`with-server.sh` starts `miniserver.py`, a 40-line web server of our own, on `127.0.0.1:18313` and stops it afterwards; it exists because Python's `http.server` sends the headers and the body in separate pieces and adds a `Date:` header, so the number of reads a client made, and the bytes it saw, changed from run to run), and watch the network calls:

<!-- run: ./demos.sh fetch_strace -->
```text
$ ./demos.sh fetch_strace
socket(AF_INET, SOCK_STREAM, IPPROTO_IP) = 3
connect(3, {sa_family=AF_INET, sin_port=htons(18313), sin_addr=inet_addr("127.0.0.1")}, 16) = 0
sendto(3, "GET /hello.txt HTTP/1.0\r\nHost: localhost"..., 44, 0, NULL, 0) = 44
recvfrom(3, "HTTP/1.0 200 OK\r\nServer: miniserver\r\nCon"..., 4096, 0, NULL, NULL) = 107
recvfrom(3, "", 4096, 0, NULL, NULL)    = 0
+++ exited with 0 +++
```

The shape of every TCP client is here: `socket`, `connect`, `sendto` (the request, 44 bytes, whose first bytes are printed), `recvfrom` (the response, 107 bytes), `recvfrom` returning `0` when the server closes. `strace -yy` would add the addresses to every descriptor; `-s` would show more of the data. Now the **case study**: curl asked for the same page.

<!-- run: ./demos.sh curl_strace -->
```text
$ ./demos.sh curl_strace
socket(AF_UNIX, SOCK_STREAM|SOCK_CLOEXEC|SOCK_NONBLOCK, 0) = 3
connect(3, {sa_family=AF_UNIX, sun_path="/var/run/nscd/socket"}, 110) = -1 ENOENT
socket(AF_UNIX, SOCK_STREAM|SOCK_CLOEXEC|SOCK_NONBLOCK, 0) = 3
connect(3, {sa_family=AF_UNIX, sun_path="/var/run/nscd/socket"}, 110) = -1 ENOENT
socket(AF_INET, SOCK_STREAM|SOCK_CLOEXEC|SOCK_NONBLOCK, IPPROTO_TCP) = 4
connect(4, {sa_family=AF_INET, sin_port=htons(18313), sin_addr=inet_addr("127.0.0.1")}, 16) = -1 EINPROGRESS
sendto(4, "GET /hello.txt HTTP/1.1\r"..., 88, MSG_NOSIGNAL, NULL, 0) = 88
recvfrom(4, "HTTP/1.0 200 OK\r\nServer:"..., 102400, 0, NULL, NULL) = 107
recvfrom(4, "", 1024, 0, NULL, NULL)    = 0
+++ exited with 0 +++
```

Compare the two. curl does a great deal more, and each addition is a fact about it. It **connects a Unix socket to `/var/run/nscd/socket` twice** and fails, although the program never asked for a socket like that. Whose call is it? `strace -k` says, in the build that has names (§14.12 explains the technique):

<!-- run: ./demos.sh curl_nscd -->
```text
$ ./demos.sh curl_nscd
connect(3, {sa_family=AF_UNIX, sun_path="/var/run/nscd/socket"}, 110) = -1 ENOENT
   libc.so.6  __syscall_cancel+0xa6
   libc.so.6  __libc_connect+0x20
   libc.so.6  open_socket+0xd4
   libc.so.6  __nscd_get_mapping+0xbb
   libc.so.6  __nscd_get_map_ref+0xdf
   libc.so.6  nscd_getpw_r+0x66
   libc.so.6  __nscd_getpwuid_r+0x64
   libc.so.6  __new_getpwuid_r+0x15d
   libc.so.6  getpwuid+0x9e
   curl  findfile+0xe5
   curl  parseconfig+0x682
   curl  operate+0x1a1
```

The C library's `getpwuid` (looking up a user's record, which first asks the name-service cache daemon) was called by curl's `findfile`, which is called by `parseconfig`: the code that searches for the user's `.curlrc`. A trace of a library call often shows the *library's* behavior, not the program's; the stack tells you which of the program's own functions to blame. The TCP socket is **non-blocking** (`SOCK_NONBLOCK`), so `connect` returns `EINPROGRESS` and curl waits for the connection with a different call. (Depending on timing, a `recvfrom` that returns `EAGAIN`, "try again", can appear before the one that gets the response, because the response had not arrived yet; the listing leaves it out because whether it appears changes from run to run.) And the request line is `HTTP/1.1`, not `HTTP/1.0`. None of this is visible in the source until you know to look for it; all of it is visible in the trace.

### A capture, without a capture

A real protocol analyzer would show the bytes on the wire. On this machine **`tcpdump` and `tshark` cannot capture on the loopback interface** (`tcpdump: lo: You don't have permission to perform this capture on that device`: the capture needs a privilege, `CAP_NET_RAW`, that an ordinary account does not have). The same information is available without it: put a *recording proxy* between the client and the server. `recproxy.py` forwards one connection and logs every chunk and its direction:

<!-- run: ./demos.sh proxy_log -->
```text
$ ./demos.sh proxy_log
C>S 88 b'GET /hello.txt HTTP/1.1\r\nHost: 127.0.0.1:18314\r\nUser-Agent: curl/8.23.0\r\nAccept: */*\r\n\r\n'
S>C 107 b'HTTP/1.0 200 OK\r\nServer: miniserver\r\nContent-Type: text/plain\r\nContent-Length: 22\r\n\r\nhello
```

That is the client's request (`C>S`, 88 bytes) and the server's response (`S>C`, 107 bytes) exactly as they crossed. A log is enough to learn a protocol, and Chapter 25 does that. And because `tshark` can read a *saved* capture, `mkpcap.py` writes the log as one, with a made-up TCP handshake and correct checksums. It is a **reconstruction, not a recording** (no real timing, no retransmissions), and the text says so wherever it is used:

<!-- run: ./demos.sh pcap_http -->
```text
$ ./demos.sh pcap_http
4 GET /hello.txt
6  /hello.txt 200
```

Frame 4 is the request (`GET /hello.txt`), frame 6 the response (`200`). (`tshark -r - < file` reads the capture from standard input: on this Ubuntu, `tshark` refused to open the file by name in this directory, with "You don't have permission to read the file", and reading it from standard input worked; I did not investigate why.)

## 14.8 Processes and signals

A program that starts another one does it in two steps: `fork` (in the kernel, `clone`) makes a copy of itself, and the copy calls `execve` to become a different program. `spawner` does that, waits for the child, and signals itself. With `-f`, `strace` follows the children and prefixes every line with the process number (shown here as `P1`, `P2`, in order of appearance). Raw `strace -f` output interleaves the processes in an order that changes from run to run, and splits a call that blocks into two halves (`<unfinished ...>` and `resumed>`); `norm.py --tidy` puts each call where it started and groups the lines by process, which is repeatable:

<!-- run: ./demos.sh spawn -->
```text
$ ./demos.sh spawn
P1 clone(child_stack=NULL, flags=CLONE_CHILD_CLEARTID|CLONE_CHILD_SETTID|SIGCHLD, child_tidptr=PTR) = P2
P1 wait4(P2, [{WIFEXITED(s) && WEXITSTATUS(s) == 0}], 0, NULL) = P2
P1 --- SIGCHLD {si_signo=SIGCHLD, si_code=CLD_EXITED, si_pid=P2, si_uid=UID, si_status=0, si_utime=0, si_stime=0} ---
P1 kill(P1, SIGUSR1) = 0
P1 --- SIGUSR1 {si_signo=SIGUSR1, si_code=SI_USER, si_pid=P1, si_uid=UID} ---
P1 +++ exited with 0 +++
P2 execve("/bin/echo", ["echo", "child says hi"], PTR /* N vars */) = 0
P2 +++ exited with 0 +++
```

The story: `P1` clones itself (the result, `= P2`, is the child's process number); `P1` waits for the child (`wait4`); the child `P2` **executes `/bin/echo`** with the argument `child says hi`, and exits; the parent's wait returns, and the kernel sends it `SIGCHLD`; then `P1` **sends `SIGUSR1` to itself** (`kill(P1, SIGUSR1)`) and receives it. Every signal appears as a line starting with `---`. Which programs a program runs, with which arguments, is an `execve` census, and it is often the quickest way to learn what a large program does: many programs are mostly orchestrators.

A program that handles signals has installed handlers with `rt_sigaction` (a `sigaction` call in C). The names are the clue: a handler for `SIGINT` or `SIGTERM` means cleanup; for `SIGPIPE`, a network or pipe program that expects its reader to disappear; `SIGALRM`, a timer. curl installs 22 handlers or settings at start-up (§14.11).

## 14.9 Memory

Memory comes from the kernel in two ways, as Book 1 ([Chapter 14](../../../book_001/chapters/14-dynamic-memory/README.md)) showed: `brk` moves the end of the data segment (the **heap**), and `mmap` asks for a new region. `malloc` in the C library chooses between them: **small requests come from the heap; large ones get their own mapping**. `memuser` allocates 100 bytes, then 1 MiB, then maps 8 KiB itself, then frees. `strace` shows what the kernel is asked for (from the heap's creation on; the earlier lines are the loader's):

<!-- run: ./demos.sh memory_strace -->
```text
$ ./demos.sh memory_strace
brk(NULL)                               = PTR
brk(PTR)                     = PTR
mmap(NULL, 1052672, PROT_READ|PROT_WRITE, MAP_PRIVATE|MAP_ANONYMOUS, -1, 0) = PTR
mmap(NULL, 8192, PROT_READ|PROT_WRITE, MAP_PRIVATE|MAP_ANONYMOUS, -1, 0) = PTR
munmap(PTR, 8192)            = 0
munmap(PTR, 1052672)         = 0
+++ exited with 0 +++
```

Read it in order. The first `malloc(100)` found no heap yet, so the library **created one**: `brk(NULL)` asks where the end of the data segment is, and the second `brk` moves it up by 135168 bytes (132 KiB; the addresses change from run to run, so they are shown as `PTR`, but the difference does not: the check in this chapter's tests reads it from the real numbers). The 100 bytes came out of that area, and later small requests would too, without asking the kernel again. Then `malloc(1048576)` became `mmap(NULL, 1052672, ...)`: **1 MiB plus 4096**, the extra page being the allocator's bookkeeping (the size is rounded up to whole pages). The 8192-byte mapping is the program's own `mmap`. The two `munmap` calls are the program's `munmap` and the `free` of the large block returning its mapping at once; the small block's `free` does not call the kernel at all, because it returns to the heap. `ltrace` shows the other side, the library calls:

<!-- run: ./demos.sh memory_ltrace -->
```text
$ ./demos.sh memory_ltrace
memuser->malloc(100)                             = PTR
memuser->malloc(1048576)                         = PTR
memuser->mmap(nil, 8192, 0b11, 0x22, -1, 0)      = PTR
memuser->munmap(PTR, 8192)            = 0
memuser->free(PTR)                    = <void>
memuser->free(PTR)                    = <void>
+++ exited (status 0) +++
```

`malloc(100)` and `malloc(1048576)` are the library calls; which of them reached the kernel, and how, is what `strace` showed (the first through `brk`, the second through `mmap`). The program's own `mmap` appears here as well (`ltrace` shows `0x22` and `0b11`: the raw flag values, `MAP_PRIVATE|MAP_ANONYMOUS` and `PROT_READ|PROT_WRITE`, because `ltrace` does not decode them; `strace` does). The pattern to look for in an unknown program: **a stream of `mmap`/`munmap` pairs of the same size is a program that allocates and frees large buffers repeatedly**; a steady `brk` growth with no `munmap` is a program that accumulates (or leaks).

## 14.10 A live process, through `/proc`

A trace shows the past. For a process that is running now, the kernel keeps a directory `/proc/PID` that describes its *present*. `procinfo.sh` starts the sample `holder`, which holds a file open and a file mapped, and reads three pieces of it:

<!-- run: ./demos.sh procinfo -->
```text
$ ./demos.sh procinfo
--- /proc/PID/status (two fields)
Name: holder
State: S (sleeping)
--- /proc/PID/fd (descriptors 3 and above)
3 -> /etc/hostname
4 -> /dev/null
--- /proc/PID/maps (the program's own file and the file it mapped)
r--p holder
r--p hostname
rw-p holder
r-xp holder
```

- **`status`** has the name, the state (`S` sleeping, `R` running, `Z` zombie, `T` stopped) and, if you read the whole file, the user id, the memory use and the signal masks.
- **`fd/`** is a directory of links, one per open descriptor: the table of §14.6, **live**, with the file each number refers to. Descriptors 3 and 4 are exactly what `holder` opened.
- **`maps`** lists every memory region with its permissions: `r-xp` is code, `r--p` read-only data, `rw-p` writable data; the file behind a region is the last column. The program's own file appears three times (code, read-only data, writable data: the three segments of Chapter 3), and the file it mapped (`/etc/hostname`) once.

Those three, plus `cmdline` (the arguments), `environ` (the environment, as it was at the start), `exe` (a link to the executable file), `cwd` and `limits`, are the standard first look at a running program. They need no privilege for a process of your own.

## 14.11 An interface census

Put the pieces together. An **interface census** is the summary of every way a program touches the world: what it opens, what it connects to, what it runs, what it signals, how it uses memory. `census.py` reads a trace (`strace -f -o FILE`) and prints one. For `unknown2`:

<!-- run: ./demos.sh census_unknown -->
```text
$ ./demos.sh census_unknown
48 calls, 24 different system calls
by interface: files 21, network 2, processes 3, memory 15, time 1, setup 6
libraries loaded: 1  (libc)
files opened:
  out/demo/tool.conf                       O_RDONLY   ok
  out/demo/tool.log                        O_WRONLY   ok
network:
  socket   AF_INET SOCK_STREAM          4
  connect  127.0.0.1:18399              ECONNREFUSED
exit status: 0
```

From this one page, and without reading any code: the program is a small **file-and-network** tool (21 file calls, 2 network calls, nothing else of note); it reads a file and writes a file; it makes one **TCP connection to the local machine** and the connection was refused; its only library is the C library. Now the census of the **case study**, curl, fetching the same page, run with an empty environment and a home directory that does not exist, so that the file search is visible and repeatable:

<!-- run: ./demos.sh census_curl -->
```text
$ ./demos.sh census_curl
114 calls, 36 different system calls
by interface: files 39, network 23, processes 3, memory 17, signals 22, setup 7, other 3
libraries loaded: 1  (libc)
files opened:
  /nonexistent-home/.curlrc                O_RDONLY   ENOENT
  /nonexistent-home/.config/curlrc         O_RDONLY   ENOENT
  /etc/nsswitch.conf                       O_RDONLY   ok
  /etc/passwd                              O_RDONLY   ok
  /home/USER/.curlrc                     O_RDONLY   ENOENT
network:
  socket   AF_UNIX SOCK_STREAM|SOCK_CLOEXEC|SOCK_NONBLOCK 3
  connect  /var/run/nscd/socket         ENOENT
  socket   AF_UNIX SOCK_STREAM|SOCK_CLOEXEC|SOCK_NONBLOCK 3
  connect  /var/run/nscd/socket         ENOENT
  socket   AF_INET SOCK_STREAM|SOCK_CLOEXEC|SOCK_NONBLOCK 4
  connect  127.0.0.1:18313              EINPROGRESS
exit status: 0
```

curl is a different scale (114 calls), and the **files** list is a map of its configuration: it looks for **`~/.curlrc`** (the first line: relative to `$HOME`, which we set), then **`~/.config/curlrc`**, and, when `$HOME` did not lead anywhere, it asked the C library for the user's home directory, which read **`/etc/nsswitch.conf`** and **`/etc/passwd`**, and it then tried the `.curlrc` there too. Those are the **configuration files the program reads**, found without the manual, and the manual agrees (`man curl`, "-q, --disable"). Note the `signals 22`: curl sets handlers for many signals. And its network list is the one from §14.7 (the name-service socket first, then the connection).

The census answers, in an afternoon, the questions that start every investigation: *what does this program need* (the files, the libraries, the network), *what does it change* (the files it opens for writing, the programs it runs), and *where does it read its instructions* (the environment variables it calls `getenv` on: `ltrace -e getenv`, as in §14.3; the files it opens; its arguments). It does **not** tell you why. For that you connect the observation to the code.

## 14.12 Back to the program

A trace line says *what*. The question for a reverse engineer is *which code did it*, and the answer is in the stack. `strace -k` prints, under every call, the **stack of the program at that moment**. On the stripped build of curl there are no names, but the offsets are stable, because the build is fixed (the case study's `sym` and `stripped` builds have the same code at the same addresses):

<!-- run: ./demos.sh curl_k_stripped -->
```text
$ ./demos.sh curl_k_stripped
curl() [0x602f5]
curl() [0x65528]
curl() [0x4d4e0]
curl() [0x43af4]
curl() [0x44753]
curl() [0x75239]
```

Those are return addresses inside curl, the call chain that led to the `sendto` of the request, innermost first. Look them up in the symbol table of the build that has names (`mapoffset.py`: the function that contains each offset):

<!-- run: ./demos.sh curl_names -->
```text
$ ./demos.sh curl_names
0x602f5 cf_socket_send+0x65
0x65528 Curl_conn_send+0x48
0x4d4e0 Curl_xfer_send+0x30
0x43af4 xfer_send+0xa4
0x44753 Curl_req_send+0xe3
0x75239 Curl_http+0xd69
```

The request was sent by `Curl_http` (in `lib/http.c`: the feature 2 of the case-study plan, the HTTP request on the wire), through `Curl_req_send`, `xfer_send`, `Curl_xfer_send`, `Curl_conn_send`, and finally `cf_socket_send`, which calls the C library's `send`. You have gone from a system call to a function in the stripped program **without a symbol**: in Ghidra, the same functions are at those offsets (plus Ghidra's image base `0x100000`), as unnamed functions that you can now rename (Chapter 6). This is what **connecting runtime observations to static analysis** means. The function that Ghidra's automatic analysis *misses* (`Curl_http` is called only through a table of function pointers; see the case-study README) is found here by the one thing that always works: someone called it, and the stack remembers.

The same idea runs the other way, from the code to the call. The case-study plan's **feature 5**, the data callback, can be caught as it runs, with `gdb`, in the build that has symbols:

<!-- run: ./demos.sh curl_gdb -->
```text
$ ./demos.sh curl_gdb
#0 tool_write_cb
#1 cw_out_cb_write
#2 cw_out_ptr_flush
#3 cw_out_do_write
#4 cw_out_write
#5 cw_download_write
#6 Curl_client_write
#7 Curl_xfer_write_resp
```

`tool_write_cb`, the function curl's command-line tool gives the library to receive the body, is called by the library's output layer, from `Curl_client_write`, from `Curl_xfer_write_resp`: the library delivers the data, and the tool decides what to do with it. And now see *when the bytes left the program*: in the earlier trace of `curl`, the `write(1, ...)` for the body did not come from `tool_write_cb`. It came later, from `post_output_handling` calling `fflush`. **`strace` tells you when bytes reach the kernel, not when the program produced them**; the standard library buffers in between. This is a reminder that a trace of the boundary and the code behind it are two views that you must reconcile, and that the reconciliation is often where the interesting thing is.

**Feature 7, exit statuses.** curl returns a *code* that says what happened. Ask for a port nothing listens on:

<!-- run: ./demos.sh curl_exit -->
```text
$ ./demos.sh curl_exit
exit status 7
```

<!-- run: ./demos.sh curl_exit_strace -->
```text
$ ./demos.sh curl_exit_strace
connect(4, {sa_family=AF_INET, sin_port=htons(1), sin_addr=inet_addr("127.0.0.1")}, 16) = -1 EINPROGRESS
getsockopt(4, SOL_SOCKET, SO_ERROR, [ECONNREFUSED], [4]) = 0
exit_group(7)                           = ?
+++ exited with 7 +++
```

The `connect` returns `EINPROGRESS` (the socket is non-blocking), curl asks the socket for its pending error (`getsockopt SO_ERROR` returns `ECONNREFUSED`), and the program ends with `exit_group(7)`. The seven is not a coincidence of this machine: it is curl's own error number `CURLE_COULDNT_CONNECT`, and the program's exit status is the library's error code. The header that defines them agrees:

<!-- expect: grep -n "CURLE_COULDNT_CONNECT," ../../case-study/src/curl-8.23.0/include/curl/curl.h => CURLE_COULDNT_CONNECT,         /* 7 */ -->

```text
curl-8.23.0/include/curl/curl.h:   CURLE_COULDNT_CONNECT,         /* 7 */
```

## 14.13 Documenting the interfaces

An interface census is only useful if it is written down in a form that someone else (or you, in six months) can check. The form this book uses has four columns:

| Interface | Evidence | Purpose | Confidence |
|---|---|---|---|
| (what the program touches: a file, an environment variable, an address, a program) | (the observation that shows it: the trace line, the call, the address) | (what it is for, in a few words; a guess if it is one) | **high** (seen directly, repeatable), **medium** (inferred from one observation), **low** (a guess from names or from the manual) |

For `unknown2`, the first rows would be:

| Interface | Evidence | Purpose | Confidence |
|---|---|---|---|
| environment variable `TOOL_CONF` | `ltrace`: `getenv("TOOL_CONF")` | names the configuration file | high |
| file `./tool.conf` (default) | `strace`: `openat` of it when `TOOL_CONF` is unset; `ltrace` shows `fopen(..., "r")` | read-only configuration, `key=value` lines | high |
| configuration keys `log`, `peer` | `read` of the file shows them; the program reacts to them (`fopen` of the log path; `connect` to the peer port) | the log file path, a loopback port | medium (seen with one value of each) |
| TCP `127.0.0.1:PEER` | `strace`: `connect` | contacts a peer; the answer decides a log line | high |
| exit status 4 | `strace`: `exited with 4` when the configuration file is missing | "cannot start: no configuration" | high |

Notice what the table does **not** claim: *why* the tool contacts a peer, or what it is meant to be part of. Confidence is not a courtesy: a column of "high" next to a guess is how reports go wrong. Chapter 30 turns this table into a *behavioral specification*.

## 14.14 Guided exercises

The programs are built by `make` in this chapter's directory (`out/`). Write your finding for each in a few lines, with the command that shows it, before you check [the answers](../../exercises/solutions/README.md).

1. **What does the configuration file look like?** Run `unknown2` under `strace` with a `tool.conf` that has only a `log=` line. Which system call shows you the file's format, and what happens to the `connect` call?
2. **Who is the child?** Take a census of `spawner` (`strace -f -o`, then `census.py`). Which program does it run, which signals does it receive, and what is its exit status?
3. **Why did descriptor 3 come back?** Rebuild the table of `fdwalk` with `fdtable.py --steps` and explain, in one sentence, why `/etc/passwd` is descriptor 3 although `/etc/hostname` was.
4. **Finding the calls of a static program.** Run `callers.sh out/rawsys_static_libc __syscall_cancel` and `syscalls.sh` on the same file. Which *network* system calls does the program make, and which of the two scripts finds each?
5. **One request, two clients.** Use the recording proxy and `mkpcap.py` on `fetchsample` (not curl). Which headers does it send that curl does not, and which does curl send that it does not? What differs in the request line?
6. **The cost of `malloc`.** With `ltrace` and `strace` on `memuser`, how do the two `malloc` calls reach the kernel (and how far does the heap grow on the first one), and by how many bytes does the large request grow?

## 14.15 Independent challenge: the interfaces of `unknown2`

You have used `unknown2` as the running example, but only through a configuration we made. Now investigate it properly: **`out/unknown2`** (stripped) is yours; `samples/unknown2.c` is the answer key and the checker's reference. Write the interface table of §14.13 for it, **complete**: every environment variable, file (and its default), key of the configuration file, network address, system call that you would call a "side effect", and **every exit status** the program can return, each with its evidence and your confidence. Do it by running it: with and without the variable, with a missing file, with a configuration that has no `log=`, with a log path in a directory that does not exist, with `peer=` pointing at a port where something is listening (`with-server.sh` starts one on `$PORT`). Then read the source and mark which rows you got wrong or missed; that comparison is the lesson.

## 14.16 Documentation exercise

1. In `man 1 strace`, find the option that adds **the file name** to every file descriptor shown in a trace (`-y`), and the one that adds **the addresses of sockets** (`-yy`). Verify it on `fetchsample` and record what `sendto(3...` looks like with each.
2. In `man 2 openat`, find what `O_CLOEXEC` does and why `fdwalk`'s last `openat` used it. Check with `strace` that the flag appears.
3. In `man 7 signal`, find which signals cannot be caught, and what `SIGCHLD`'s default action is; relate it to what `spawner`'s trace showed.

## 14.17 Summary

- A program meets the world at two boundaries: the C library (`ltrace`) and the kernel (`strace`). The kernel's is the more reliable, because everything has to cross it.
- A statically linked or library-free program hides its library calls but not the `syscall` instruction: find the number in `eax`, or, for glibc's wrappers, in the call's last argument. `ReSyscalls.java` and `ReCallers.java` do it in Ghidra.
- A failure is `-errno` in `rax`; the library turns it into `-1` and `errno`.
- File descriptors are the program's state, and the numbers are reused: rebuild the table from history, not from numbers.
- Sockets, processes, signals and memory each have a recognizable system-call signature; a recording proxy replaces a capture where capturing is not allowed.
- `/proc/PID` shows a live process: `status`, `fd`, `maps`, `cmdline`, `environ`, `exe`.
- An interface census, written as *interface, evidence, purpose, confidence*, says what a program needs and does without reading its code; `strace -k` and `gdb` connect each observation to a function, even in a stripped binary.

**Carry forward.** Chapter 15 opens the file the program *is* (ELF). In Chapter 18 the same census idea meets managed programs, and in Chapter 25 the recording proxy and the capture become the tools for recovering an undocumented network protocol.

## 14.18 The commands behind the pinned output

For reference, the whole of `demos.sh`: every pipeline in this chapter, so that nothing about how an output was produced is hidden.

<!-- listing: demos.sh -->
```bash
#!/bin/bash
# demos.sh NAME - the commands behind the chapter's pinned output, one function per demonstration.
# The heart of each is an strace, ltrace, gdb or Ghidra command; the rest trims the output to the lines the
# text talks about (grep, sed) or makes it repeatable (norm.py).
cd "$(dirname "$0")" || exit 2
CASE=../../case-study/out
CURL=$CASE/stripped/src/curl      # curl 8.23.0 without names (what you meet in the field)
SYM=$CASE/sym/src/curl            # the same code with names (the answer key)
export PORT=${PORT:-18313}
mkdir -p out/demo

# a configuration file for unknown2; $1 is the peer port
conf() { printf 'log=out/demo/tool.log\npeer=%s\n' "${1:-1}" > out/demo/tool.conf; rm -f out/demo/tool.log; }
# the loader's own noise in a trace
quiet() { grep -v -F -e ld.so.cache -e libc.so -e 'read(3, "\177ELF' -e 'execve('; }
# a shorter line: drop strace's decoded error text, keep the error name
short() { sed -E 's/ \((Connection refused|Operation now in progress|No such file or directory)\)$//'; }
# run a command with the local web server up (127.0.0.1:$PORT); the command sees $PORT
served() { ./with-server.sh bash -c "$1"; }

# ---- 13.2 system calls: the boundary of one small tool
unknown_strace() {
  conf 18399
  TOOL_CONF=out/demo/tool.conf \
    strace -e trace=openat,read,write,connect,nanosleep ./out/unknown2 2>&1 >/dev/null | quiet | short
}
unknown_strace_noconf() {
  TOOL_CONF=/nonexistent strace -e trace=openat,write ./out/unknown2 2>&1 | quiet
}
# ---- 13.3 library calls
unknown_ltrace() {
  conf 18399
  TOOL_CONF=out/demo/tool.conf \
    ltrace -e getenv+fopen+fgets+uname+fprintf+connect+nanosleep ./out/unknown2 2>&1 | ./norm.py
}
imports() { nm -D --undefined-only out/unknown2 | sed 's/^ *//'; }
needed() { readelf -d out/unknown2 | grep NEEDED | sed 's/.*Shared library: //'; }
# ---- 13.4 static programs and the syscall instruction
rawsys_strace() { strace ./out/rawsys 2>&1 >/dev/null | ./norm.py | grep -v '^execve'; }
rawsys_dis() {
  objdump -d -M intel --no-show-raw-insn out/rawsys | sed -n '/<_start>:/,$p' \
    | grep -E 'mov +(eax|edi|esi|edx),|syscall' | sed -E 's/^ +[0-9a-f]+:\t//' | head -16
}
rawsys_ghidra() { ./syscalls.sh out/rawsys; }
# the two Ghidra analyses of the static program take about a minute each: run once, reuse
static_sites() {
  [ out/demo/static.sites -nt out/rawsys_static_libc ] \
    || ./syscalls.sh out/rawsys_static_libc > out/demo/static.sites
}
static_callers_() {
  [ out/demo/static.callers -nt out/rawsys_static_libc ] \
    || ./callers.sh out/rawsys_static_libc __syscall_cancel > out/demo/static.callers
}
static_ghidra() {
  static_sites
  tail -1 out/demo/static.sites
  echo "most common calls:"
  awk '$3 != "?" && NF == 4 {print $4}' out/demo/static.sites | sort | uniq -c | sort -k1,1nr -k2 | head -6
}
static_callers() { static_callers_; cat out/demo/static.callers; }
# ---- 13.5 errno
errno_gdb() {
  gdb -batch -ex 'catch syscall open' -ex run -ex c -ex 'p $rax' -ex 'p/x $rax' ./out/rawsys 2>&1 \
    | grep -E '^(\$|Catchpoint 1 \(returned)' | sed -E 's/0x[0-9a-f]+ in //'
}
# ---- 13.6 descriptors as state
fdwalk_real() { ./out/fdwalk; }
fdwalk_trace() { strace -f -o out/demo/fdwalk.trace ./out/fdwalk >/dev/null; }
fdwalk_rebuilt() { fdwalk_trace && python3 fdtable.py out/demo/fdwalk.trace; }
fdwalk_steps() { fdwalk_trace && python3 fdtable.py out/demo/fdwalk.trace --steps | sed -n '/^dup(3)/,/^$/p'; }
# ---- 13.7 sockets
fetch_strace() {
  served 'strace -e trace=network -s 40 ./out/fetchsample $PORT /hello.txt 2>&1 >/dev/null' | grep -v '^execve'
}
curl_strace() {
  served "strace -e trace=socket,connect,sendto,recvfrom -s 24 $CURL -s http://127.0.0.1:\$PORT/hello.txt \
    2>&1 >/dev/null" | grep -v -e '^execve' -e EAGAIN | ./norm.py | short \
    | sed -E 's/htons\(4[0-9]{4}\)/htons(EPHEMERAL)/'
}
curl_nscd() {
  served "strace -k -e trace=connect -o out/demo/nscd.log $SYM -s http://127.0.0.1:\$PORT/hello.txt >/dev/null"
  sed -n '1,13p' out/demo/nscd.log | short \
    | sed -E 's#^ > .*/([^/(]+)\(([^)]*)\) \[0x[0-9a-f]+\]#   \1  \2#'
}
proxy_log() {
  served "python3 recproxy.py 18314 \$PORT out/demo/proxy.log >/dev/null & sleep 0.5; \
    $CURL -s http://127.0.0.1:18314/hello.txt >/dev/null; wait"
  cut -c1-110 out/demo/proxy.log
}
pcap_http() {
  proxy_log >/dev/null
  python3 mkpcap.py out/demo/proxy.log out/demo/curl.pcap "$PORT"
  tshark -r - -Y http -T fields -e frame.number -e http.request.method -e http.request.uri \
    -e http.response.code < out/demo/curl.pcap | tr '\t' ' '
}
# ---- 13.8 processes and signals
spawn() {
  strace -f -e trace=clone,clone3,execve,wait4,kill -o out/demo/spawn.trace ./out/spawner >/dev/null
  ./norm.py --tidy < out/demo/spawn.trace | grep -v 'execve("./out/spawner' | sed -E 's/\) {2,}= /) = /'
}
# ---- 13.9 memory
memory_strace() {
  # from the heap set-up (the last brk(NULL) before the big mapping) to the end
  strace -e trace=brk,mmap,munmap ./out/memuser 2>&1 >/dev/null \
    | awk '/^brk\(NULL\)/{buf=$0 "\n"; next} /^brk/{buf=buf $0 "\n"; next}
         /1052672/{if (!on) printf "%s", buf; on=1} on' | ./norm.py
}
memory_ltrace() { ltrace -e malloc+free+mmap+munmap ./out/memuser 2>&1 >/dev/null | ./norm.py; }
# ---- 13.10 /proc
procinfo() { ./procinfo.sh; }
# ---- 13.11 an interface census
census_unknown() {
  conf 18399
  TOOL_CONF=out/demo/tool.conf strace -f -o out/demo/u.trace ./out/unknown2
  python3 census.py out/demo/u.trace
}
census_curl() {
  served "env -i HOME=/nonexistent-home strace -f -o out/demo/curl.trace $CURL -s \
    http://127.0.0.1:\$PORT/hello.txt >/dev/null && python3 census.py out/demo/curl.trace" \
    | sed -E 's#/home/[^/ ]+#/home/USER#'
}
# ---- 13.12 from a trace back to the program
curl_exit() { served "$CURL -s http://127.0.0.1:1/; echo \"exit status \$?\""; }
curl_exit_strace() {
  served "strace -e trace=connect,getsockopt,exit_group $CURL -s http://127.0.0.1:1/ 2>&1 \
    | grep -E 'AF_INET|SO_ERROR|exit'" | short
}
# the return addresses of the request's sendto, in the stripped build
offsets() {
  served "strace -k -e trace=sendto -o out/demo/k.log $CURL -s http://127.0.0.1:\$PORT/hello.txt >/dev/null"
  grep 'curl() \[' out/demo/k.log | sed -E 's/.*curl\(\) \[(0x[0-9a-f]+)\]/\1/'
}
curl_k_stripped() { offsets | head -6 | sed 's/^/curl() [/; s/$/]/'; }
curl_names() { python3 mapoffset.py $SYM $(offsets | head -6); }
curl_gdb() {
  served "gdb -batch -ex 'break tool_write_cb' -ex 'run -s http://127.0.0.1:\$PORT/hello.txt' -ex bt $SYM 2>&1 \
    | grep -E '^#' | sed -E 's/^#([0-9]+) +(0x[0-9a-f]+ in )?([A-Za-z_0-9]+) .*/#\1 \3/' | head -8"
}

"$@"
```
