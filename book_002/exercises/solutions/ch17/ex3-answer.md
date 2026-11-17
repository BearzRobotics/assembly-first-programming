# Chapter 17, exercise 3: `calc.wasm`

`wasm-objdump -x out/calc.wasm`: one import, `env.report` taking an `i32`; three exported functions `gcd (i32, i32) -> i32`, `steps (i32) -> i32` and `calls () -> i32`; one page of
memory exported as `memory`; one mutable `i32` global; a data segment of 8 bytes at offset 16 (`wasm-objdump -s` shows them: `calc v1` and a zero byte).

`gcd 48 18` prints 6 (Euclid's algorithm: the loop does `a % b` and swaps). `steps 6` prints 8 and, through the import, reports the values 6, 3, 10, 5, 16, 8, 4, 2 before the
result (the Collatz sequence of 6 without its final 1): the host (`run_wasm.js`) provides `report` and prints each call. `calls` returns the global, which `gcd` increments:
it is 0 in a fresh instance (each `node run_wasm.js` makes a new one) and counts the calls of `gcd`.
