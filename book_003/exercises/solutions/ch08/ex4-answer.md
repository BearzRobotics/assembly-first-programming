# Chapter 8, exercise 4: a missing auxiliary entry

`dropscan.py` shows `out/hello_static` dies without `AT_PHNUM` (5) and without `AT_RANDOM` (25).

Method (commands in `check_ch08.py`): `gdb -batch -ex run -ex 'printf "%lx\n", $pc' --args zig-out/bin/eload --drop 5 out/hello_static` prints the program counter at the fault; `nm -n out/hello_static` gives the function that contains it.

- `--drop 5`: the fault is inside **`_dl_allocate_tls_init`** (glibc's thread-local-storage initialization). Verified: the function. Assumed: that it reads the program headers through the count that is now zero, which is what the name and the symptom suggest; I did not read glibc's source.
- `--drop 25`: the fault is inside **`__libc_start_main_impl`**, on an instruction `mov (%rax),%rax` that loads through a register. Verified: the function and the instruction. Assumed: that the pointer is `_dl_random` (the 16 bytes behind `AT_RANDOM`, which glibc uses for the stack-protector canary and the pointer guard); I did not trace which variable it is.

What the exercise teaches is the method: a crash in start-up code with a stripped-down environment is a missing contract, found by removing one thing at a time.
