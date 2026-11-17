# Chapter 26, exercise 1: `main` and the comparison in a stripped static program

```
e=$(readelf -h out/keycheck | awk '/Entry point/ {print $4}')
objdump -d -M intel --no-show-raw-insn --start-address=$e --stop-address=$((e + 40)) out/keycheck | tail -n 5
```
- `_start` loads `rdi` with `0x4018a5` before it calls `__libc_start_main`: **`main` = `0x4018a5`**. (`nm out/keycheck_sym | grep -w main` agrees; `findmain.py` of Chapter 4 fails here because the call is written `addr32 call`.)
- In `main`, `lea rsi,[rip+0x8476a]  # 0x486024` is the second argument of the comparison call; the bytes at `0x486024` are `ember-37`. The first argument is `[rsi+8]` of `main`'s own `rsi`, that is `argv[1]`.
- The comparison is a call to `0x401120`: a stub (`jmp [0x4b0080]`) through a GOT slot that the relocation `R_X86_64_IRELATIVE 4130d0` fills at start-up with the result of calling the function at `0x4130d0`. In the unstripped twin that address is both `strcmp` (type `i`, an indirect function) and `strcmp_ifunc` (the resolver): **`strcmp`, selected at start-up for this processor**. The result is tested with `test eax,eax; je` (equal -> "access granted").
