# Chapter 24, exercise 1 - `.globl greeting_len` on an `.equ` constant

`greeting_len` is made with `.equ greeting_len, . - greeting`: it is a **constant** (the number 25), not an address
in a section. Adding `.globl greeting_len` to `greet.asm` exports it anyway:

```console
$ nm main.o | grep greeting_len        # main.asm uses it? no: nothing, so main.o has no such name
$ nm greet.o | grep greeting
0000000000000000 d greeting            # d = local, in .data
0000000000000019 D greeting_count      # D = global, in .data
0000000000000019 A greeting_len        # A = ABSOLUTE: a value, not tied to any section
0000000000000000 T print_greeting      # T = global, in .text
```

`A` means *absolute*: the linker will not move it when it places the sections, and the value (`0x19` = 25) is the
number itself. Another file that names `greeting_len` receives 25, not an address. (`greeting_count` happens to print
the same `0x19` because it sits 25 bytes into `.data`: a different thing with the same number.)
`check_ch24.py` repeats the experiment and checks the `A`.
