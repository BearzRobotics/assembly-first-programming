# Chapter 6, exercise 6 - the decompiler on `get_y` and `apply`

```text
undefined4 get_y(long param_1,int param_2)
{
  return *(undefined4 *)(param_1 + 4 + (long)param_2 * 8);
}

void apply(int param_1,undefined4 param_2,undefined4 param_3)
{
  /* WARNING: Could not recover jumptable at 0x004013af. Too many branches */
  /* WARNING: Treating indirect jump as call */
  (*(code *)(&ops_0)[param_1])(param_2,param_3);
  return;
}
```

`get_y` shows the array-of-structures signature as arithmetic: `param_1 + 4 + param_2 * 8` (field at +4, element size 8): to recover it, define `struct point { int x; int y; }` and retype `param_1` as `struct point *`, as in Chapter 5.

`apply` shows an indirect call through a table the decompiler calls `ops_0` (the symbol is `ops.0` in the symbol table). To recover the three functions: select `ops_0`, press `T` (Define Data) and make it an array of three pointers (`pointer` x 3, Ghidra's `[` creates the array); the table's entries then become references to `add`, `sub` and `mul`, and the Function Call Graph and *References to* of those functions include `apply`.
This is from the Ghidra cheat sheet and the Data Type documentation; it was not run in a GUI. What *was* checked (by `check_ch06.py`): the three 8-byte values in the table in `.rodata` are exactly the addresses of `add`, `sub` and `mul`.
