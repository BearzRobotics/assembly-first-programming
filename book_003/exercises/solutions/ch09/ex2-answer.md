# Chapter 9, exercise 2: predict, then read

- `greet_version`: **`R_X86_64_JUMP_SLOT`**: a function called from the program's code, so the call goes through the PLT and its GOT slot may be resolved lazily.
- `greet_calls`: **`R_X86_64_GLOB_DAT`**: a data object. The program reads it through a pointer in the GOT, and a pointer to data cannot be resolved lazily (there is no "first call" to wait for), so the loader fills it at load.
- `getpid`: **`R_X86_64_JUMP_SLOT`**, with the symbol version `@GLIBC_2.2.5`.

`readelf -rW zig-out/bin/host | grep -E 'greet|getpid' | awk '{print $3, $5}'` prints exactly those three lines.

A *pointer to a function stored in the program's own data* (a function pointer table, say) needs neither: if the function is defined in the same executable and the program is position-independent, it needs an **`R_X86_64_RELATIVE`** (add the load address); if the function lives in a *library*, it needs a `GLOB_DAT` or an `R_X86_64_64` (the address of the symbol, in the data word itself), because the pointer's value must be the real address at load time. I verified the three types above; the last sentence is from the System V psABI description of the relocation kinds and was not tested here.
