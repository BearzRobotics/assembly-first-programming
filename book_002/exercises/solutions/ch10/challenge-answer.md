# Chapter 10, independent challenge - `mystery_pipe`

**The secret sentence is `the key is under the third stone`.**

How it was found:

1. **Source.** `nm -D` of the stripped program shows `fgets`, `strcspn` (the length of the line, up to the newline), `__printf_chk` and `putc`: one line in, hexadecimal out. `main` has `sub rsp,0x100`: a 256-byte buffer, and the `fgets` size argument is `0x100`.
2. **The table.** The function that `main` calls per byte has `xor dil,BYTE PTR [rsi+0x402010]` with `rsi = i & 7`: a table of **eight** bytes at `0x402010` in `.rodata`: `5a 11 c3 7e 08 f2 39 a4` (`objdump -s -j .rodata`).
3. **The position dependence.** Before the xor, `rsi` is split two ways: `and esi,0x7` (the table index) and the multiply by `0xaaaaaaaaaaaaaaab` followed by `shr` and `add`/`sub` (a division by 3 turned into a multiplication: Chapter 7, §7.5), whose remainder plus one (`add eax,0x1`) is the **rotate count**, 1, 2 or 3. So the position `i` matters twice: `i % 8` picks the key byte and `i % 3 + 1` picks the rotation.
4. **The rotate.** The last helper is a single instruction, `rol al,cl`: the compiler recognized `(v << n) | (v >> (8 - n))` on a byte as a rotate (Chapter 7).
5. **The inverse.** Rotate right by the same count, then xor with the same key byte: `challenge-decode.py`. `check_ch10.py` decodes `samples/cipher.hex`, then **encodes the answer with the real program** and compares: the output equals `cipher.hex` byte for byte.
