# Chapter 6, exercise 3 - what is `FUN_00401160`?

Its decompilation:

```text
int FUN_00401160(byte *param_1)
{
  ...
  iVar1 = 0x1505;                       /* 5381 */
  do {
    param_1 = param_1 + 1;
    iVar1 = iVar1 * 0x21 + (uint)bVar2; /* h = h * 33 + c */
    ...
  } while (bVar2 != 0);
  return iVar1;
}
```

A start value of **5381** and a step `h * 33 + c` over the bytes of a zero-terminated string: this is Daniel J. Bernstein's **djb2** string hash. Name it `checksum` (the name of the original) or `djb2`. Proof: a program of your own (`check_ch06.py` has one in Python: `h = 5381; for c in s: h = (h*33 + c) & 0xFFFFFFFF`) gives `0f174dc3` for `alice`, `0f359e76` for `carol` and `7c9591a5` for `dave`: the three values the ledger prints. Notice that `0x21` is 33: **a decompiler shows constants in hexadecimal; convert them**, because the famous numbers (33, 5381) are what identifies an algorithm.
