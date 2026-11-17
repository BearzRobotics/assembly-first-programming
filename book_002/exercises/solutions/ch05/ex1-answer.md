# Chapter 5, exercise 1 - what does the automatic analysis add?

`ledger-raw` (imported with `-noanalysis`) has **8** functions; `ledger` (analyzed) has **18**. Analysis only *adds* functions: every one of the 8 is also in the 18. The 10 that exist only after analysis:

| address | name in Ghidra | what it is |
|---|---|---|
| 0x401020 | `FUN_00401020` | the PLT header (the stub that calls the dynamic linker) |
| 0x401030 | `puts` | the PLT stub for `puts` |
| 0x401040 | `__printf_chk` | the PLT stub for `__printf_chk` |
| 0x4010a0 | `FUN_004010a0` | `deregister_tm_clones`, a C runtime start-up routine (`nm` of the unstripped build) |
| 0x4010d0 | `FUN_004010d0` | `register_tm_clones`, the same |
| 0x401160 | `FUN_00401160` | the program's own: `checksum` |
| 0x40119e | `FUN_0040119e` | the program's own: `find_account` |
| 0x4011cd | `FUN_004011cd` | the program's own: `apply_fee` |
| 0x401220 | `FUN_00401220` | the program's own: `main` |
| 0x405010 | `__gmon_start__` | an external (a weak symbol the runtime checks for) |

So four of the ten are the program's own code (the answer comes from `nm ledger-sym`, the unstripped twin). `check_ch05.py` repeats the comparison.
