# Chapter 2, exercise 2: headless, stripped

Comparing `ghidra.sh hello-secret functions` with `ghidra.sh hello-secret-stripped functions` (addresses are identical in both):

| Address | Unstripped name | Stripped name |
|---|---|---|
| 00401050 | `_start` | `entry` |
| 00401136 | `main` | `FUN_00401136` |
| 00401090 | `deregister_tm_clones` | `FUN_00401090` |
| 004010c0 | `register_tm_clones` | `FUN_004010c0` |
| 00401030, 00401040 | `puts`, `strcmp` | `puts`, `strcmp` (kept) |
| 00405000 | `__libc_start_main` | `__libc_start_main` (kept) |

`strip` removes the **symbol table** (`.symtab`) and its string table, which is where `main` and the helper functions got their names. It does **not** remove the **dynamic symbol table** (`.dynsym`): the dynamic loader needs those names *at run time* to find `puts`, `strcmp` and `__libc_start_main` in the C library, so they cannot be removed from a dynamically linked executable. Ghidra names what has no name `FUN_<address>`, and takes `entry` from the ELF header's entry point. Every function with real code is still found, at the same address and with the same size, **with one exception**: the unstripped list has a 5-byte function `_dl_relocate_static_pie` at `00401080` that the stripped list lacks. It is a one-instruction stub that exists only as a symbol (it is for static position-independent executables, and nothing in this binary calls it that I read); with the symbol gone, Ghidra's function discovery has nothing pointing at it. I did not trace it further. `check_ch02.py` verifies that the two address-and-size lists are identical except for that one entry.
