# Chapter 4, exercise 1: `classify`

From the `-O0` listing: `cmp [x],0; jns A` skips the first result when `x` is not negative; the next `cmp [x],0; jne B` skips the second
result when `x` is not zero; the three results are `mov eax,0xffffffff` (-1), `mov eax,0` and `mov eax,1`.

```c
int classify(int x) {
    if (x < 0)
        return -1;
    else if (x == 0)
        return 0;
    return 1;
}
```

**Jumps:** two conditional (`jns`, `jne`: each is the *inverse* of the source condition) and two unconditional `jmp`s, one after
`mov eax,-1` and one after `mov eax,0`; both go to the `pop rbp` before the `ret`. The third result, `return 1`, falls through into the
`pop rbp` and needs no jump. (The real source is in `samples/funcs.c`; the test checks the listing, not your wording.)
