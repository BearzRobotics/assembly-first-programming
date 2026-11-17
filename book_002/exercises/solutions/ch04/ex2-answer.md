# Chapter 4, exercise 2: `scale` at `-O1`

```
lea eax,[rdi+rdi*4]        ; eax = x + 4x   = 5x
lea eax,[rax+rax*1+0x7]    ; eax = 5x + 5x + 7 = 10x + 7
```

The function computes **`x * 10 + 7`**. The compiler uses `lea` because the scale 4 of an address expression gives `x * 5` in one
instruction and the scale 1 doubles it while adding the constant: `lea` can add up to two registers and a constant, with the one
multiplication by 1, 2, 4 or 8 built in, in one instruction that does not touch the flags. I did not time `imul` against it; the
claim is only that a multiplier that small can be built from address arithmetic, and that is what the compiler did.
(`check_ch04.py` runs `scale(6)` in `out/funcs_o1` and gets 67.)
