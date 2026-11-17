# Chapter 17, independent challenge: three locks

All three were solved from the files alone; the sources (`samples/Vault.java`, `gate.py`, `lock.wat`) are the answer key.

**`Vault.class`** (Java). `javap -c -p` of `<clinit>` builds the array `DATA` = {0x49, 0x4d, 0x45, 0x45, 0x4c, 0x4e} and the constant `KEY` = 0x2f; `check` requires length 6 and
`(s.charAt(i) ^ KEY ^ (i * 3)) == DATA[i]`. Inverting: `s[i] = DATA[i] ^ 0x2f ^ (3 * i)`, which is the word **`falcon`**. `java -cp out Vault falcon` prints `open`.

**`gate.pyc`** (Python). `pycdump.py out/gate.pyc --consts` shows the tuple `(7, 12, 3, 9, 14, 1)` and the numbers 17, 31, 251 and 16 in the disassembly of `_ok`: the check keeps an
accumulator that starts at 17, becomes `(acc * 31 + ord(c)) % 251` for each character, and requires `acc % 16` to equal the tuple's entry. A search letter by letter (`solve_gate.py`)
finds exactly two lowercase codes of length 6: **`nnpplc`** and **`nnppls`**. `python3 out/gate.pyc nnpplc` prints `granted`.

**`lock.wasm`** (WebAssembly). `wasm-objdump -d out/lock.wasm` shows `(code + 12345) * 2654435761 ^ 0x5bd1e995 == 0x1badf00d` in 32-bit arithmetic. Multiplication by an odd number is
invertible modulo 2^32: `code = ((0x1badf00d ^ 0x5bd1e995) * inverse(2654435761) - 12345) mod 2^32`, which is **1702809823** (0x657ed0df) (`solve_lock.py`).
`node run_wasm.js out/lock.wasm check 1702809823` prints 1.

Confidence: high for all three (each answer was run through the real program). Not investigated: whether `gate.pyc` accepts other characters (digits, capitals): the search covered lowercase letters only.
