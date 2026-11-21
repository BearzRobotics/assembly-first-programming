# Chapter 9, exercise 2: who is `0x4011a5`?

`python3 -I whichfunc.py out/balance 0x4011a5` prints `0x4011a5: month_end`. The instruction before it, at `0x40119f`, is

```text
40119c:  sub eax,0x5
40119f:  mov DWORD PTR [rip+0x2e73],eax    # 404018: the balance
```

so `month_end` loads the balance, subtracts 5 and stores it: `balance -= 5`. The branch before it, `cmp eax,0x7cf` / `jg`, skips the subtraction when the balance is **greater than 1999**: the fee applies only when the balance is below 2000. That is why `month_end` ran three times and changed the balance once (when it was 1300).
