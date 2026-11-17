# Chapter 6, exercise 2 - the closed form

`clang -O2` computes `n + (n-1)(n-2)/2 - 1`. The check compares the *machine code* of gcc's `-O0` loop with the machine code of clang's `-O2`
closed form for every `n` from 1 to 100,000 and at four larger values (a million, five million, twenty million, fifty million: the loop's running time grows with `n`, so we cannot test them all)
(`check_ch06.py` links both object files into one program, with `sum_to` renamed in each):
they agree everywhere, **including the values of `n` for which the sum no longer fits in 32 bits** (it first does not fit at n = 65537).

The reason is in the instructions: clang's sequence multiplies in 64 bits (`imul rcx,rax`), shifts, and only the final 32-bit result is truncated, so it
gives the true sum modulo 2^32, which is exactly what the wrapping loop computes. A C version of the formula written with 32-bit `int` arithmetic would
not: `(n-1)*(n-2)` already overflows an `int` at n = 46343 (and signed overflow is undefined behavior in C), which is why a compiler may use the closed form but a programmer who
writes it in `int` arithmetic gets a different program.
