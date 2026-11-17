# Chapter 6, exercise 3 - which functions get a stack protector

Built with `gcc -O2 -fno-pie -fcf-protection=none -fno-asynchronous-unwind-tables -c`:

| option | functions with a canary (a read of `fs:0x28`) |
|---|---|
| `-fstack-protector-strong` | **1** of the 24 functions: `readline` (the only one with an array on its stack, `buf[16]`) |
| `-fstack-protector-all` | **all 24** |

`-strong` protects functions that have a local array or whose address-taken locals could be overrun; `-all` protects every function, including `add` and `dead`. (The default gcc of Ubuntu uses `-strong`.)
