# Chapter 14, exercise 2: a census of `spawner`

```console
$ strace -f -o out/demo/ex2.trace ./out/spawner > /dev/null
$ python3 census.py out/demo/ex2.trace
```

- **Programs run:** one, **`/bin/echo`**, with the argument `child says hi` (the `execve` of the child; the first `execve` in the trace
  is the program itself, which `census.py` leaves out).
- **Signals received:** **`SIGCHLD`** (the kernel tells the parent that its child exited) and then **`SIGUSR1`** (the program sends it to
  itself with `kill(getpid(), SIGUSR1)`).
- **Exit status:** **0**.

`check_ch14.py` re-derives all three from the trace.
