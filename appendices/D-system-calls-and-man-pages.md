# Appendix D — Linux System Calls, Errors, and Manual Pages

A cheat sheet for talking to the kernel, and for finding anything this book does not list. [Chapters 2, 6, 11, 16, and 18]

> **Look it up.** `man 2 syscall` ([syscall(2)](https://man7.org/linux/man-pages/man2/syscall.2.html)), `man 2 syscalls` (a list of every system call), `man 3 errno` ([errno(3)](https://man7.org/linux/man-pages/man3/errno.3.html)), `man 7 man-pages`. Numbers: `/usr/include/x86_64-linux-gnu/asm/unistd_64.h` or the kernel's [x86-64 system call table](https://github.com/torvalds/linux/blob/master/arch/x86/entry/syscalls/syscall_64.tbl).

## D.1 Making a system call

Put the **call number in `rax`**, up to six **arguments in `rdi`, `rsi`, `rdx`, `r10`, `r8`, `r9`** (in that order: note `r10`, not `rcx`), and execute `syscall`. The **result comes back in `rax`**. The instruction destroys `rcx` and `r11` and nothing else. (See Appendix C §C.6.) **Older 32-bit programs use a different interface** (`int 0x80`, different numbers, arguments in `ebx`, `ecx`, `edx`, `esi`, `edi`, `ebp`): see Appendix C §C.8. Every number in this appendix is for the 64-bit `syscall` interface.

```gas
    mov   eax, 1            # number: write
    mov   edi, 1            # arg 1: file descriptor 1 (standard output)
    mov   rsi, offset message # arg 2: address of the bytes
    mov   edx, offset length # arg 3: how many bytes
    syscall                 # rax = bytes written, or a negative error
```

## D.2 The calls this book uses, and a few more

I took the numbers from the system header `unistd_64.h` and checked the argument orders and meanings against the manual pages. Then I wrote one program that calls `open`, `write`, `close`, `lseek`, `read`, `unlink`, `mmap`, and `munmap` with exactly these arguments, and read the results back in GDB (`write` returned 6; `lseek` returned 2; `read` returned 4 and the buffer held `llo`; `mmap` returned a usable address; the others returned 0).

| Number | Call | Arguments (`rdi`, `rsi`, `rdx`, `r10`, `r8`, `r9`) | Returns | Used in |
|---|---|---|---|---|
| 0 | `read` | `fd`, `buf`, `count` | bytes read; **0 = end of input** | Ch. 6, 10 |
| 1 | `write` | `fd`, `buf`, `count` | bytes written | Ch. 2 on |
| 2 | `open` | `pathname`, `flags`, `mode` | a file descriptor | Ch. 16 |
| 3 | `close` | `fd` | 0 | Ch. 16 |
| 5 | `fstat` | `fd`, `statbuf` | 0 | |
| 8 | `lseek` | `fd`, `offset`, `whence` | the new offset (`SEEK_SET` 0, `SEEK_CUR` 1, `SEEK_END` 2) | Ch. 16 |
| 9 | `mmap` | `addr`, `length`, `prot`, `flags`, `fd`, `offset` | the address of the new mapping | Ch. 14 |
| 11 | `munmap` | `addr`, `length` | 0 | Ch. 14 |
| 12 | `brk` | `addr` | the new end of the heap | Ch. 14 |
| 35 | `nanosleep` | `req`, `rem` | 0 | |
| 39 | `getpid` | (none) | the process ID | |
| 60 | `exit` | `status` | (does not return) | Ch. 2 on |
| 62 | `kill` | `pid`, `sig` | 0 | |
| 74 | `fsync` | `fd` | 0 | Ch. 16 |
| 82 | `rename` | `oldpath`, `newpath` | 0 | Ch. 16 |
| 87 | `unlink` | `pathname` | 0 | Ch. 16 |
| 231 | `exit_group` | `status` | (does not return) | |
| 257 | `openat` | `dirfd`, `pathname`, `flags`, `mode` | a file descriptor | |
| 318 | `getrandom` | `buf`, `buflen`, `flags` | bytes stored | Ch. 11 |

Notes: `brk` was exercised in Chapter 14 (`brk(0)` returned the break; moving it up 8192 bytes made two pages usable; moving it back returned the original; an absurd request returned the unchanged break, as the manual says the raw call does). `nanosleep`, `getpid`, `kill`, `exit_group`, and `openat` are numbers verified in the header but not exercised by the test program; read their manual pages before relying on them. (`exit` ends the calling thread; `exit_group` ends the whole process. In a single-threaded program they behave the same.)

## D.3 Constants you will need

| Name | Value | Meaning |
|---|---|---|
| standard input / output / error | `0` / `1` / `2` | the file descriptors a program starts with |
| `O_RDONLY`, `O_WRONLY`, `O_RDWR` | `0`, `1`, `2` | how to open a file |
| `O_CREAT` | `0o100` (64) | create the file if it does not exist (needs the `mode` argument) |
| `O_EXCL` | `0o200` (128) | with `O_CREAT`: fail if the file already exists |
| `O_TRUNC` | `0o1000` (512) | empty the file when opening |
| `O_APPEND` | `0o2000` (1024) | always write at the end |
| `SEEK_SET`, `SEEK_CUR`, `SEEK_END` | `0`, `1`, `2` | `lseek` reference point |
| `PROT_NONE`, `PROT_READ`, `PROT_WRITE`, `PROT_EXEC` | `0`, `1`, `2`, `4` | `mmap` protection |
| `MAP_SHARED`, `MAP_PRIVATE`, `MAP_ANONYMOUS` | `0x01`, `0x02`, `0x20` | `mmap` flags |

The `O_*` values are *octal* in the headers; `llvm-mc` writes octal with a leading zero: `0100`. Combine flags with `|`, for example `mov esi, 1 | 0100 | 01000` for `O_WRONLY|O_CREAT|O_TRUNC`. A typical file mode is `0644` (owner may read and write; others read). The values come from the headers `asm-generic/fcntl.h`, `linux/fs.h`, and `asm-generic/mman-common.h`.

## D.4 Errors

The raw system call reports an error by returning a **negative number in `rax`: the negated error number**. `read` on a closed file descriptor, `open` on a missing file, and a call number that does not exist, all tested:

```text
  read(99, ...)               rax = -9     = -EBADF
  open("/no/such/file", ...)  rax = -2     = -ENOENT
  syscall number 9999         rax = -38    = -ENOSYS
```

Always check `rax` after a system call. In C, the library wrapper turns this into "return −1 and set `errno`"; assembly sees the raw form.

| Name | Value | Message |
|---|---|---|
| `EPERM` | 1 | Operation not permitted |
| `ENOENT` | 2 | No such file or directory |
| `EINTR` | 4 | Interrupted system call |
| `EIO` | 5 | Input/output error |
| `EBADF` | 9 | Bad file descriptor |
| `EAGAIN` | 11 | Resource temporarily unavailable |
| `ENOMEM` | 12 | Cannot allocate memory |
| `EACCES` | 13 | Permission denied |
| `EFAULT` | 14 | Bad address |
| `EEXIST` | 17 | File exists |
| `ENOTDIR` | 20 | Not a directory |
| `EISDIR` | 21 | Is a directory |
| `EINVAL` | 22 | Invalid argument |
| `EFBIG` | 27 | File too large |
| `ENOSPC` | 28 | No space left on device |
| `EROFS` | 30 | Read-only file system |
| `EPIPE` | 32 | Broken pipe |
| `ENAMETOOLONG` | 36 | File name too long |
| `ENOSYS` | 38 | Function not implemented |

The values come from `asm-generic/errno-base.h` and `asm-generic/errno.h`; the messages from the C library's error strings. `man 3 errno` lists all of them, each with an explanation. **Which errors can a particular call return?** That is the *ERRORS* section of its own manual page.

## D.5 Finding a system call you need

1. **Which call?** `man 2 syscalls` lists every call with the kernel version that added it. Or search by topic: `man -k 'file offset'`.
2. **Its number:** `grep -w __NR_openat /usr/include/x86_64-linux-gnu/asm/unistd_64.h`.
3. **Its arguments:** `man 2 openat`. The *SYNOPSIS* gives the C declaration: each parameter, in order, goes into `rdi`, `rsi`, `rdx`, `r10`, `r8`, `r9`. A pointer is an address; an `int` or `size_t` is a number.

(Chapter 18 turns these three lookups into a tool: `python3 -I chapters/18-documentation/syscallinfo.py write` prints the number, the C declaration from the manual page, and which register receives which parameter.)
4. **What it returns and why it fails:** *RETURN VALUE* and *ERRORS*.
5. **Test it** in GDB with a tiny program before building on it (Chapter 17).

## D.6 Navigating the manual

`man 2 write` means: "section 2, page `write`". The same name can exist in several sections (for example `printf` is a shell command in section 1 and a library function in section 3), so the section number matters.

| Section | Contents | Examples |
|---|---|---|
| 1 | commands you run | `man 1 objdump`, `man 1 gdb` |
| 2 | **system calls** | `man 2 write`, `man 2 read`, `man 2 getrandom` |
| 3 | library functions (C) | `man 3 errno`, `man 3 termios` |
| 4 | special files (`/dev`) | `man 4 random` |
| 5 | file formats | `man 5 elf` |
| 7 | overviews and conventions | `man 7 ascii`, `man 7 utf-8`, `man 7 random` |
| 8 | system administration | |

| To do this | Type |
|---|---|
| open a page in a given section | `man 2 write` |
| search page names and summaries by keyword | `man -k keyword` (same as `apropos keyword`) |
| one-line summary of a name | `man -f getrandom` (same as `whatis`) |
| find where a page file is | `man -w 2 write` |
| search inside a page | press `/` then the text, `n` for the next match |
| leave | `q` |

A manual page is organized the same way every time: **NAME**, **SYNOPSIS** (the declaration), **DESCRIPTION**, **RETURN VALUE**, **ERRORS**, then NOTES and EXAMPLES. For system calls, remember that the page describes the **C wrapper**: it shows C types and says "returns −1 and sets `errno`". The raw call you make from assembly takes the same arguments but returns `-errno` in `rax` (§D.4).
