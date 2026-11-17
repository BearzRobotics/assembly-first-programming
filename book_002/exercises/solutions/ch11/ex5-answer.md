# Chapter 11, exercise 5 - the vtable of `Bird`

`gdb -batch -ex 'x/6a 0x402020' -ex 'x/6a 0x402050' out/animals` on the stripped binary (Bird at `0x402020`, Dog at `0x402050`, found from the constructors' constants `0x402030` and `0x402060`, which are 16 bytes further on):

| word | Bird (`0x402020`) | Dog (`0x402050`) | meaning |
|---|---|---|---|
| 0 | `0x0` | `0x0` | offset to top (single inheritance: 0) |
| 1 | `0x4020b0` | `0x4020d0` | the class's type information (name `4Bird` / `3Dog`, base `Animal` at `0x4020f0`) |
| 2 (+0, the vptr points here) | `0x4014ee` | `0x401542` | destructor (complete object) |
| 3 (+8) | `0x401516` | `0x40156a` | destructor (deleting) |
| 4 (+0x10) | `0x4014ce` | `0x401482` | `name()` |
| 5 (+0x18) | `0x4014de` | `0x401442` | `legs()` |

Relative to the base class: both classes **override** the two destructors and `name()`. `Bird` also **overrides** `legs()` (its own function, `0x4014de`), while `Dog` **inherits** it: its `legs` slot holds `0x401442`, the address of `Animal::legs` itself (the symbol build says so, `nm -C`). A virtual slot that holds the *same address in several classes* is an inherited function. `check_ch11.py` compares each word with the symbol build's `nm -C`.
