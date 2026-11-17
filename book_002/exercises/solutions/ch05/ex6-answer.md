# Chapter 5, exercise 6 - what `float_bits` really does

The decompiler shows `undefined4 FUN_00401126(undefined4 param_1) { return param_1; }`, an identity function. In gdb:

```text
(gdb) break *0x401126
(gdb) run
(gdb) p $xmm0.v4_float[0]     ->  1.5        (the argument arrived in xmm0, as a float)
(gdb) stepi                                  (movd eax,xmm0)
(gdb) p/x $eax                ->  0x3fc00000 (the 32 bits of 1.5, now in an integer register)
```

The function moves the bits of a `float` from `xmm0` to `eax` (`movd eax,xmm0`, then `ret`): `memcpy(&u, &f, 4)` in the source. The decompiler did not see a floating-point value, only a 4-byte value that goes in and comes out. **Lesson:** a decompilation that is too simple is a reason to read the instructions. `check_ch05.py` runs the gdb session and checks both values.
