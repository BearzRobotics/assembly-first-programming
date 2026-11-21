# Chapter 15, exercise 3: read a relocation (`out/elfdemo`)

- `tp` is at `0x4020` (`nm out/elfdemo`), `table` at `0x4010`. The record `0x4020 R_X86_64_RELATIVE +0x4018` has addend `0x4018 = 0x4010 + 2 * 4`: the address of `table[2]` (an `int` is four bytes). So `*tp` is 30, as the program prints.
- The first `JUMP_SLOT` record is `0x3fc8` (`greet`). The section table says `.got` covers `0x3fb0` to `0x4000` (size `0x50`), so the slot is in **`.got`** (not in a separate `.got.plt`: with `BIND_NOW` the linker puts everything in one `.got`). The slot is the 5th 8-byte entry after the start of `.got`: `(0x3fc8 - 0x3fb0) / 8 = 3`, i.e. index 3 (counting from 0).
