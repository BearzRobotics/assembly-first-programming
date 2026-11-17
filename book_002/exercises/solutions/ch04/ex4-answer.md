# Chapter 4, exercise 4: the calls in `main`, with no names

`python3 findmain.py out/funcs_o1_stripped` gives `main` at `0x401220`. `ex4-calls-in-main.py` lists its calls: **twelve**, alternating between
a call to one of the program's own functions (an address in `.text`, outside the PLT) and a call to `0x401030`, the PLT stub of
**`__printf_chk`** (the optimizing build of Ubuntu replaces `printf` with the checked version `__printf_chk`: the library call
is named in the dynamic symbols even though the program is stripped). Matching with the output: the first own call (`0x401140`)
returns 55, which the first `printf` prints, and so on in order: `sum_to`, `max3`, `classify`, `scale`, `day_name`, `count_char`.
`objdump` shows the own functions as `<__printf_chk@plt+0x110>`: with no symbols it names an address by the nearest symbol before it. Do not
believe those names; they say nothing about the function.
