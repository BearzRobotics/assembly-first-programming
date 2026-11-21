# Chapter 26, exercise 5: the key check

```
llvm-objdump -d --triple=thumbv7m out/cm_fw.elf | sed -n '/<key_ok>/,/<reset_handler>/p'
```

The function loads `0x1505` (`movw r1, #0x1505`), then four times does `r1 = r3 + ror(r1, 27)` where `r3` is the next byte (`add.w r1, r3, r1, ror #27`: a rotate **left by 5**), and then `movw r0, #0x6a1a; movt r0, #0xaf8e; add r0, r1; clz r0, r0; lsrs r0, r0, #5`: the compiler turned "hash == C" into "hash + (-C) == 0" and the zero test into `clz` and a shift (`clz` of zero is 32, and 32 >> 5 is 1; any other value gives 0). So `-0xaf8e6a1a` = `0x507195e6` is the constant. In C: `h = 0x1505; for each byte: h = rotl(h, 5) + byte; return h == 0x507195e6`.
Of the 26^4 four-capital-letter keys, exactly one passes: **ACME** (found by `check_ch26.py` with a brute-force over all 456,976). Other keys of other characters pass too (a 32-bit hash has many preimages), which is why the exercise fixes the alphabet.
