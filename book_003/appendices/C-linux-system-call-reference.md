# Appendix C — Linux System Call Reference (x86-64)

How a program asks the kernel for something, the calls this book uses with their x86-64 numbers, error numbers, and the Zig and `strace` spellings. Official sources: the Linux man pages (`man 2 syscalls`, `man 2 syscall`, `man 7 errno`), the kernel's system-call table (cached as [syscall_64.tbl](../../reference/manuals/vendor/syscall_64.tbl)), and the System V AMD64 psABI ([x86-64-psabi-1.0.pdf](../../reference/manuals/vendor/x86-64-psabi-1.0.pdf), Appendix A) for the register convention. Numbers differ on every architecture: these are x86-64 only (the AArch64 and RISC-V tables are different files in the kernel tree). The teaching chapters are [Chapter 2](../chapters/02-understanding-the-operating-system-interface/README.md) (the interface) and [Chapter 1](../chapters/01-what-is-systems-programming/README.md) (counting calls with `strace`). Output below is produced by `make test` on this machine's headers, the cached table, and a Zig 0.17.1 program.

<!-- diagrams: 1 -->

## C.1 The convention

```text
   user mode                                         kernel
   mov  eax, NUMBER            ┌────────────────────────────────────────────┐
   mov  rdi, arg1              │ rax  = NUMBER on entry, result on return    │
   mov  rsi, arg2   syscall ──▶│ args = rdi, rsi, rdx, r10, r8, r9  (r10, NOT rcx: syscall overwrites rcx)
   mov  rdx, arg3              │ rcx, r11 are destroyed (return rip, rflags)  │
   mov  r10, arg4              │ every other register is preserved           │
   ...                         │ return value in -4095..-1  ==  -errno       │
   cmp  rax, -4096 ; ja error  └────────────────────────────────────────────┘
```

The C library hides the last rule: it stores `-rax` in `errno` and returns −1. Zig's `std.os.linux` does *not* hide it: a call returns `usize`, and `std.os.linux.errno(rc)` gives the `E` code (the enum has no `E` prefix: `.NOENT`, not `.ENOENT`). A wrapper in [Chapter 2](../chapters/02-understanding-the-operating-system-interface/README.md) (`sys.zig`) turns it into Zig errors. Where `std.os.linux` has no wrapper use `linux.syscallN(.name, args)`.

## C.2 Numbers

Rows come from the cached kernel table (the `x32` duplicates are left out; "common" means the number is the same for the 64-bit ABI and x32):

<!-- run: samples/syscalltab.sh read write openat close mmap mprotect munmap brk clone fork execve wait4 exit_group kill rt_sigaction pipe2 dup3 socket connect accept4 sendto recvfrom epoll_create1 epoll_wait futex nanosleep clock_gettime getrandom ioctl fcntl statx pidfd_open io_uring_setup memfd_create -->
```text
   0  read             common
   1  write            common
 257  openat           common
   3  close            common
   9  mmap             common
  10  mprotect         common
  11  munmap           common
  12  brk              common
  56  clone            common
  57  fork             common
  59  execve           64
  61  wait4            common
 231  exit_group       common
  62  kill             common
  13  rt_sigaction     64
 293  pipe2            common
 292  dup3             common
  41  socket           common
  42  connect          common
 288  accept4          common
  44  sendto           common
  45  recvfrom         64
 291  epoll_create1    common
 232  epoll_wait       common
 202  futex            common
  35  nanosleep        common
 228  clock_gettime    common
 318  getrandom        common
  16  ioctl            64
  72  fcntl            common
 332  statx            common
 434  pidfd_open       common
 425  io_uring_setup   common
 319  memfd_create     common
```

Cross-check: the same numbers from three independent places (the kernel header, the cached table, Zig's `std.os.linux.SYS`) agree.

<!-- run: sh -c 'samples/out/sysnums > samples/out/z.txt; samples/sysnums.sh > samples/out/h.txt; cmp samples/out/z.txt samples/out/h.txt && echo "header and Zig agree for 16 calls"' -->
```text
header and Zig agree for 16 calls
```

Two traps seen in the chapters: `linux.open` in Zig 0.17.1 is system call 2 (`open`), not `openat` (257); and in a `strace` of a C-library program `open` appears as `openat`.

## C.3 Seen from outside: `strace`

A small C program (`samples/layout.c`) whose `printf` ends in one system call, traced for `write` only. (Do not assume the name of the call a language runtime uses for output: count with `strace -c` first, as Chapter 1 does.) The call name, the arguments as the kernel received them, and the result:

<!-- run: strace -qq -e trace=write samples/out/layout-c 2>&1 >/dev/null -->
```text
write(1, "C   sizeof=24 align=8 tag=0 len="..., 48) = 48
```

| `strace` option | Use |
|---|---|
| `-e trace=write,read` / `-e trace=%file` / `-e trace=%network` | filter by name or class |
| `-f` / `-c` | follow forks and threads / count and time per call |
| `-qq` | suppress the exit and attach notices (used to pin output) |
| `-o FILE` | write the trace to a file |

## C.4 Error numbers

The values below are read from `<errno.h>` by `samples/hdrconst.py` (the C compiler evaluates them, so the numbers are the ones this machine's headers define for x86-64):

<!-- run: python3 -I samples/hdrconst.py errno.h EPERM ENOENT EINTR EIO EBADF EAGAIN ENOMEM EACCES EFAULT EEXIST EINVAL EMFILE ENOSPC EPIPE ECONNREFUSED EINPROGRESS -->
```text
EPERM 1
ENOENT 2
EINTR 4
EIO 5
EBADF 9
EAGAIN 11
ENOMEM 12
EACCES 13
EFAULT 14
EEXIST 17
EINVAL 22
EMFILE 24
ENOSPC 28
EPIPE 32
ECONNREFUSED 111
EINPROGRESS 115
```

| Error | Typical meaning in this book |
|---|---|
| `EINTR` | a signal arrived during a blocking call: retry (unless `SA_RESTART`) |
| `EAGAIN` | non-blocking call would block (same value as `EWOULDBLOCK`) |
| `EACCES` / `EPERM` | file permission / operation not permitted for an unprivileged user (the tests here run without root) |
| `EFAULT` | a pointer argument outside the process's address space ([Chapter 6](../chapters/06-virtual-memory/README.md)) |
| `EINPROGRESS` | non-blocking `connect` started ([Chapter 13](../chapters/13-networking/README.md)) |

## C.5 Flag arguments

Open flags (octal) and the mmap and clone flags are in [D](D-process-and-thread-reference.md), [E](E-virtual-memory-reference.md) and the examples of Chapters [5](../chapters/05-processes-and-threads/README.md) and [10](../chapters/10-files-and-filesystems/README.md). In Zig the flag arguments are packed structs of bools (`linux.O{ .ACCMODE = .RDONLY, .CREAT = true }`), not integers.

<!-- run: python3 -I samples/hdrconst.py -o fcntl.h O_CREAT O_EXCL O_TRUNC O_APPEND O_NONBLOCK O_CLOEXEC -->
```text
O_CREAT 0100
O_EXCL 0200
O_TRUNC 01000
O_APPEND 02000
O_NONBLOCK 04000
O_CLOEXEC 02000000
```
