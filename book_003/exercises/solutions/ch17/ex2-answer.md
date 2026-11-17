# Exercise 2 — break the ELF file

Writing a zero over the first byte of the kernel file (image offset 33280) gives
`loader: the kernel file is not an ELF file` and QEMU's guest exit code 126 (`0x7E`, the loader's failure code).

Writing `28 00` over `e_machine` (the u16 at file offset 18 of the ELF header, image offset 33280 + 18 = 33298) gives
`loader: the kernel is not for x86-64`, again with code `0x7E`. `check_ch17.py` runs both.
