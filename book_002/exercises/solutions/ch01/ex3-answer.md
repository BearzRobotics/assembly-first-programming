# Chapter 1, exercise 3: look at `eax`

```console
$ gdb -q -batch -ex 'set debuginfod enabled off' -ex 'break *0x401174' -ex 'run GUESS' -ex 'p/d $eax' hello-secret
```

`0x401174` is the `test eax,eax` just after the `call strcmp`. `p/d $eax` printed: **0** for `open-sesame`, **11** for `zzz`, **-14** for `aaa` (the same numbers `ltrace` showed: the return value of `strcmp` is in `eax`).

The instruction that decides is the next one, `jne 401189` (at `0x401176`): `test eax,eax` sets the zero flag when `eax` is 0, and `jne` jumps to the "stays shut" message when the flag is *not* set. Only `eax == 0` falls through to "The door opens."
