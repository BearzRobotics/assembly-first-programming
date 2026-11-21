# Chapter 5, exercise 6: a pointer's element type

In the decompiled `total`, `*(int *)(param_1 + (long)local_10 * 4)`: the **`* 4`** is the element size, and the `int *` cast on the load says the same. With a `long` array the multiplier is `8` (and the cast `long *`): `check_ch05.py` builds that variant, decompiles it and finds `* 8`. The multiplier is the most reliable evidence of an element size, because the compiler cannot avoid writing it.
