# Exercise 3: what the loader does, in the order it does it

    strace -f -qq -e trace=fork,prlimit64,mmap,mprotect,getrandom,prctl,seccomp,write,exit_group rload zig-out/bin/hello

The parent reads and judges the file (no system call here is traced, but the file is mapped and the parent writes nothing), then
`fork`s. In the child, in this order: the resource limits (`prlimit64`, four times: CPU time, address space, open files, core size),
the mapping of the segments (`mmap` at `0x400000` with `MAP_FIXED_NOREPLACE`, then `mprotect` to the segments' real protections),
the stack (`mmap`, `mprotect` of a guard page to `PROT_NONE`, `getrandom` for the 16 bytes of `AT_RANDOM`), and only then
`prctl(PR_SET_NO_NEW_PRIVS)` and `seccomp(SECCOMP_SET_MODE_FILTER)`. After that the first system call is the guest's own `write(1, ...)`.

The order is a design rule, not an accident: **the filter goes in last** because the loader itself needs system calls (`mmap`,
`mprotect`, `getrandom`) that the filter forbids; and the **limits go in first** so that nothing the loader maps escapes them.

```values
order = fork prlimit64 mmap mprotect mmap mprotect getrandom prctl seccomp write
prlimit_calls = 4
filter_before_guest_write = yes
```
