# Chapter 8, documentation exercise: `catch syscall group:network`

The GDB manual (section "Set Catchpoints") says that `catch syscall` accepts, besides names and numbers, **groups** written `group:NAME` or `g:NAME`, naming a set of system calls (`network`, `file`, `process`, `signal`, `memory`, `descriptor`, `ipc` and others). `catch syscall group:network` expands to 21 system calls, from `sendfile` (40) to `sendmmsg` (307).

**Result for curl:** the first stop is the system call **`socket`, number 41** (`$orig_rax` is the number of the call that stopped the program). Its first argument is `1`, `AF_UNIX`: it is the **C library's** call (the frame is `__GI_socket`), opening the Unix-domain socket to `nscd` (§8.6), not curl's own network socket. A group catch finds the first network call, which is not necessarily the one you meant.
