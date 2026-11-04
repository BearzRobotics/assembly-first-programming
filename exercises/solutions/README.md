# Exercise solutions (SPOILERS)

Try the exercises first. Every file here was assembled with `nasm -f elf64`, linked with `ld`, and run; the verified results are below. Build one with, for example:

```console
$ nasm -f elf64 -g -F dwarf ex2-exit-42.asm -o ex.o && ld -o ex ex.o && ./ex; echo $?
```

| Exercise | Result |
|---|---|
| ch02 ex1 | Longer message prints fully; nothing else changes because `length` is computed by `equ $ - message`. |
| ch02 ex2 | exit status 42 |
| ch02 ex3 | segfault, exit 139; see Chapter 2 §2.5 hint |
| ch02 challenge | prints `Hello` then `World` |
| ch03 ex1 | 77 = `1001101`; `0b10110110` = 182; `0xFA` = 250 |
| ch03 ex2 | `0xF0` is 240 unsigned, −16 signed |
| ch03 ex3 / challenge | `0xAABBCCDD` → `dd cc bb aa`; `dw 0x0102` + `dd 1` → `02 01 01 00 00 00` |
| ch03 doc | `p/c 0x48` prints `72 'H'` |
| ch04 ex1 | scores 12,13,14,15,12,12 → average 13, remainder 0 |
| ch04 ex2 | changing the first `add` to `sub` gives total 47, exit status 7 |
| ch04 ex3 | exit status 20 |
| ch04 ex4 | `mov eax, 5` → `rax = 0x5`; `mov ax, 5` → `rbx = 0xffffffffffff0005` |
| ch04 challenge | exit status 5, equal to the remainder `div` leaves in `edx` |
