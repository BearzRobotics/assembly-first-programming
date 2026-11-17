# Exercise 6: reading `.bss` in the debugger

`./ex6_debug.sh` stops `fw-rv64-nobss` at `main` and reads the first two words of `fw_rv.table`:

    0x80000d50: 0xa5a5a5a5 0xa5a5a5a5

With the chapter's `fw-rv64` the same two words are `0x00000000`. The debugger shows what the output only hinted at: the *contents* of the variable, before any of our code touched it. (LLDB cannot evaluate Zig expressions such as `fw_rv.table[0]`, so the address comes from `llvm-nm` and the read is a plain memory read.)
