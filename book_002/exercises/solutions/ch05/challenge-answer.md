# Chapter 5, independent challenge - the vault (investigation report)

**TARGET** `vault`, stripped x86-64 ELF built from `samples/vault.c` (answer key). **QUESTION** What makes a key valid? **ENVIRONMENT** Ghidra 12.2 headless, `gh.sh`, gdb.

**FINDINGS**

| address | finding | evidence |
|---|---|---|
| 0x4011a5 | `main`: takes `argc` and `argv`; with `argc == 2` it passes `argv[1]` to the checker and prints `Access granted` (exit 0) or `Access denied` (exit 1); otherwise it prints `usage: vault KEY` (exit 2) | the three `puts` strings and the three constants returned; found from the strings with cross-references (§5.8) |
| 0x401140 | `check_key(key)`: returns 1 only when all four rules below hold, else 0 | the decompilation of this function (below) |
| rule 1 | `strlen(key) == 8` | `sVar2 == 8` after a call to `strlen` |
| rule 2 | `key[0] == 'K'` | `*param_1 == 0x4b` (0x4b is `K`: **convert the hexadecimal constants**) |
| rule 3 | the sum of the 8 bytes is `3` modulo `7` | the `do ... while (pbVar4 != param_1 + 8)` loop adds the bytes; then `uVar1 % 7` is compared with 3 |
| rule 4 | `key[1] ^ key[6] == 0x1f` | `(param_1[1] ^ param_1[6]) == 0x1f` |

```text
  uint FUN_00401140(byte *param_1)
  {
    sVar2 = strlen((char *)param_1);
    uVar1 = 0;
    if ((sVar2 == 8) && (*param_1 == 0x4b)) {
      pbVar4 = param_1;
      do { uVar1 = uVar1 + *pbVar4; pbVar4 = pbVar4 + 1; } while (pbVar4 != param_1 + 8);
      uVar3 = uVar1 % 7;
      uVar1 = 0;
      if (uVar3 == 3) { uVar1 = (uint)((param_1[1] ^ param_1[6]) == 0x1f); }
    }
    return uVar1;
  }
```

**A valid key.** Start with `K`; pick `key[1] = 'I'` (0x49), so `key[6] = 0x49 ^ 0x1f = 0x56 = 'V'`; choose the other four characters and adjust one of them until the byte sum is 3 modulo 7: **`KIgKpaVn`**. `./vault KIgKpaVn` prints `Access granted`; changing the last byte (`KIgKpaVx`) prints `Access denied`. (Other valid keys: `KkWZeitN`, `Ku9mI4jO`.)

**OPEN** The checker only looks at eight bytes; nothing in the binary says where the key rules come from. **REPRODUCE** `make -C book_002/chapters/05-working-in-ghidra && ./gh.sh run vault ReDecompile 0x401140`.

`check_ch05.py` runs the vault with the key (granted), with one byte changed (denied), and checks that the decompilation of the biggest function contains `0x4b`.
