# Exercise 2: the ABI surface

`nm -D --defined-only lib/zig-out/lib/libztimer.so` lists exactly the nine functions of the header, each with the version
`ZTIMER_1.0`, and the soname is `libztimer.so.1`. That is **everything a program can depend on**: the version script
(`ztimer.map`) lets only `ztimer_*` out, so Zig's own runtime helpers and the library's internals are not part of the interface and
can change freely. The control library `abi_break` is the same code with one extra exported function (`ztimer_internal_leaked`): a
10th symbol that nobody decided to export and that somebody will start to use. `accept.py` compares the list with the committed
`ztimer.symbols` and rejects it.

```values
exported_count = 9
symbol_version = ZTIMER_1.0
soname = libztimer.so.1
leaked_symbol_in_abi_break = ztimer_internal_leaked
```
