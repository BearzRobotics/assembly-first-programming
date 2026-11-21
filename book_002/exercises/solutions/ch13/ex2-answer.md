# Chapter 13, exercise 2 - the commands

The table at `0x402160` (`gdb -batch -ex 'x/4a 0x402160'`) holds `0x401280`, `0x401284`, `0x401288`, `0x40128d`. The symbol build names them `op_add`, `op_mul`, `op_neg`, `op_sq`; their code:

| command | function | code | does |
|---|---|---|---|
| 0 | `0x401280` | `lea eax,[rdi+0xa]; ret` | x + 10 |
| 1 | `0x401284` | `lea eax,[rdi+rdi*2]; ret` | x * 3 |
| 2 | `0x401288` | `mov eax,edi; neg eax; ret` | -x |
| 3 | `0x40128d` | `mov eax,edi; imul eax,edi; ret` | x * x |

`run_op(0..3, 5)` gives 15, 15, -5, 25. The bounds check is `cmp edi, 3; ja default`: **`ja` is an unsigned comparison**, so a command of 4 or more goes to the default, which returns -999 (`0xfffffc19`); and so does -1, because as an unsigned number it is `0xffffffff`, which is above 3. (Called from gdb: `run_op(4294967295u, 5)` is -999.) A signed comparison (`jg`) would have let -1 through to read `table[-1]`: a bug of a different kind.
