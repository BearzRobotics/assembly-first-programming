# Chapter 24, exercise 6: a constant in the binary

`objdump -d -M intel out/zpkw | grep edb88320` finds **one** instruction with the immediate `0xedb88320` (an `and eax, 0xedb88320`
in a pair of nested loops: the inner one runs 8 times (`mov ecx, 8` ... `sub ecx, 1`, `jne`) doing `neg`/`and 0xedb88320`/`shr`/`xor` (one bit of a CRC at a time), the outer one stores the result
as a 32-bit value and counts to `0x100` (`cmp rsi, 0x100`): a **256-entry lookup table**, the way the table-driven CRC-32 is built: the reflected polynomial of CRC-32.


`strings -n 5` does not show `ZPK` because the magic is only three characters; `strings -n 3 out/zpkw | grep -x ZPK` finds it. Lesson:
searching a binary for a short magic needs a short minimum length (and then gives many false hits, so anchor the pattern).
(Evidence: `check_ch24.py`, exercise 6: one occurrence of the constant, and `ZPK` found.)
