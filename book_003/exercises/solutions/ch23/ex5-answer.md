# Exercise 5 — read the convention

```console
$ zig build-obj -O ReleaseSmall -target x86_64-linux-gnu ex5-callconv.zig -femit-bin=ex5.o
$ ./dis.sh ex5.o make_mixed
push   rbp
mov    rbp,rsp
lea    rax,[rdi+0x1]
addsd  xmm0,xmm0
pop    rbp
ret
```

The integer half (`n = a + 1`) is returned in **`rax`**; the floating-point half (`x * 2.0`, computed as `x + x`) is returned in **`xmm0`**. `rdx` and `xmm1` are not used.

The rule is the one in the System V psABI, section 3.2.3 ("Parameter Passing", the classification algorithm; the same classification decides how a structure is *returned*): a structure of at most 16 bytes is split into *eightbytes*, each is classified INTEGER or SSE, and the eightbytes are returned in the next free register of their class. Here the first eightbyte (`u64`) is INTEGER, so it goes in `rax`; the second (`f64`) is SSE, so it goes in `xmm0`. Compare the chapter's `Pair` (two INTEGER eightbytes: `rax` and `rdx`) and `Big` (more than 16 bytes: class MEMORY, through a hidden pointer in `rdi`).
