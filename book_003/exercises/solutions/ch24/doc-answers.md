# Documentation exercise — the process the kernel hands you

**Source:** the System V x86-64 psABI, `reference/manuals/vendor/x86-64-psabi-1.0.pdf`, section 3.4.1 "Initial Stack and Register State" (figure 3.9, "Initial Process Stack", and the list of registers that have a specified value at process entry).

**What it says.** At the entry point: `%rsp` holds the address of the argument count (an eightbyte), followed by `argc` argument pointers, a zero eightbyte, the environment pointers, another zero, the auxiliary vector (two eightbytes per entry, ended by a null entry), and above that the information block with the strings. `%rsp` is "guaranteed to be 16-byte aligned at process entry"; `%rbp` is unspecified (user code should set it to zero to mark the outermost frame); `%rdx` is "a function pointer that the application should register with `atexit`".

**Experiment** (`zig-out/bin/hello_rt a b` under gdb, stopped at `_start`):

```console
$ gdb -batch -ex 'break _start' -ex run -ex 'p/x (long)$rsp & 15' -ex 'p *(long *)$rsp' -ex 'p/x $rdx' -ex 'x/s *(char **)($rsp + 8)' --args zig-out/bin/hello_rt a b
$1 = 0x0
$2 = 3
$3 = 0x0
0x7fffffffdc02:	"/.../zig-out/bin/hello_rt"
```

`rsp & 15 = 0` (aligned), `*rsp = 3` (argc, counting the program name), `rdx = 0`, and the word above is a pointer to the first argument string, `argv[0]`. `rdx = 0` is what the Linux kernel provides for a program that is started directly (a static program has no dynamic loader to supply an exit function); that is why our entry stub ignores `rdx`. It is also why the runtime in `rt.zig` does its *own* `atexit`: nothing was registered for it.
