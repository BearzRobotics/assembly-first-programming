# Chapter 2, exercise 3: decompile without the name

`ghidra.sh hello-secret-stripped decompile 0x401136` prints the same function as `decompile main` on the unstripped file, with the **name** the only difference: `FUN_00401136` instead of `main`. The body is identical (`strcmp(*(char **)(param_2 + 8),"open-sesame")`, the three `puts` calls and the three return values). The decompiler worked from the code; the name was only a label. `check_ch02.py` checks that the two outputs are equal once the name is replaced.

Where the passphrase is: the string argument of `strcmp`, `"open-sesame"`, found at address `0x402027` by `ghidra.sh ... strings`.
