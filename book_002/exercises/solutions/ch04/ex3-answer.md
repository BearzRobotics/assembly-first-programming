# Chapter 4, exercise 3: a jump table

`jumptable.py out/funcs_o1 0x402088 7` gives case 3 -> `0x4011b2`. At that address the code is `mov eax,0x402010; ret`, and the string at
`0x402010` in `.rodata` is `Thu`. So `day_name(3)` returns `"Thu"` (the program prints `day_name(2) = Wed` for case 2, which fits:
Mon, Tue, Wed, Thu ...). `check_ch04.py` follows all seven cases this way: the cases 0 to 6 give Mon, Tue, Wed, Thu, Fri, Sat, Sun.
