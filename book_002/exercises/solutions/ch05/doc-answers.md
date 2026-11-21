# Chapter 5, documentation exercise

1. The *System V AMD64 ABI* table of basic types: `long` 8 bytes aligned to 8; any pointer 8 bytes aligned to 8; `long double` 16 bytes aligned to 16 (the x87 80-bit extended format, padded). The table gives no size for `bool`-like Ghidra types such as `undefined4`, which are Ghidra's, not C's.
2. The first integer argument is in `rdi`, the first floating-point argument in `xmm0`; a `double` result is returned in `xmm0` (an integer or pointer one in `rax`).
3. The Itanium C++ ABI vtable begins with **offset-to-top** and a pointer to the **RTTI** (`typeinfo`) object, then the pointers to the virtual functions in declaration order, the destructor entries first when the class has a virtual destructor. Both header words are present even when RTTI is off (the second is then null), so the first function slot is at `+0x10`, and the vptr stored in an object points there, not at the start of the table.
