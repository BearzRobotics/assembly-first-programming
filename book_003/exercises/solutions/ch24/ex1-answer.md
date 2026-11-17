# Exercise 1 — what does each program depend on?

```console
$ ./rtdeps.sh out/cmp/hello_c out/cmp/hello_c_static out/cmp/hello_zig out/cmp/hello_zig_libc out/cmp/hello_rt
```

| program | interpreter | needed libraries | imported symbols |
|---|---|---|---|
| `hello_c` (gcc, glibc, dynamic) | `ld-linux-x86-64.so.2` | `libc.so.6` | 6 |
| `hello_c_static` | none | none | 0 |
| `hello_zig` (std start-up, no libc) | none | none | 0 |
| `hello_zig_libc` (the same program with `link_libc`) | `ld-linux-x86-64.so.2` | `libc.so.6` | 98 |
| `hello_rt` (our runtime) | none | none | 0 |

(The numbers are from this machine's toolchain, gcc 15.2 and glibc 2.43; the checker asserts the pattern: who has an interpreter, who needs `libc.so.6`, and that the other three import nothing.)

System calls (`trace.sh names`): only `hello_c`, the dynamically linked C program, calls `openat`: it is the dynamic loader opening `libc.so.6`. The static C program has none of that, and `hello_rt` makes exactly three calls: `execve` (the one that started it, counted by strace), `write`, `exit_group`. **A runtime's cost is what it does before `main` and after it.** The kernel's own work (`execve`) is the same for all of them.

The interesting row is `hello_zig` against `hello_zig_libc`: the *same source file*, and the difference between "no dependency at all" and "an interpreter, a library and 98 imported functions" is one build option.
