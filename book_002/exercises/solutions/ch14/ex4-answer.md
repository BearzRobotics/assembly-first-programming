# Chapter 14, exercise 4: the network calls of a static program

```console
$ ./syscalls.sh out/rawsys_static_libc > out/demo/static.sites       # about a minute
$ ./callers.sh out/rawsys_static_libc __syscall_cancel > out/demo/static.callers
```

- **`syscalls.sh`** (a constant in `eax` next to the `syscall`) finds **`socket`** (number 41), in the function `socket`. It finds
  no other network call: 137 sites, 133 resolved, and none of the resolved ones is `connect`, `sendto` or `recvfrom`.
- **`callers.sh`** (the number is the last argument of the call to `__syscall_cancel`, pushed on the stack) finds the others:
  `connect` = **42**, `send` calls `sendto` = **44**, `recv` calls `recvfrom` = **45**. (It also finds `read` 0, `write` 1,
  `close` 3, and that `open` calls `openat` = 257.)

The cancellable calls go through one wrapper that makes the `syscall` itself, so the constant is never next to the instruction; it
is next to the *call*. This is glibc 2.43; another version may arrange the wrappers differently, and the technique (find the function
that executes `syscall`, then its callers, then the constants) is what carries over. `check_ch14.py` checks both sets.
