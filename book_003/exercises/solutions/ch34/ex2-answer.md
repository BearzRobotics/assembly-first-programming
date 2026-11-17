# Exercise 2: matching each refusal to the field that causes it

For each file the loader refuses, `readelf` shows the field the refusal is about:

| file | refusal | what `readelf` shows |
|---|---|---|
| `writable-and-executable` | `E_WX` | a `LOAD` segment with the flags `RWE` (`readelf -lW`) |
| `interp` | `E_INTERP` | a program header of type `INTERP` |
| `tls` | `E_TLS` | a program header of type `TLS` (any program with a `threadlocal` variable has one) |
| `misaligned` | `E_SEGALIGN` | a `LOAD` segment whose virtual address (`0x40...10`) and file offset (`0x...`) differ modulo 0x1000 |
| `relocatable` | `E_TYPE` | `Type: REL (Relocatable file)` in the file header (`readelf -h`) |

The `E_SEGALIGN` rule is not fussiness: the loader maps and the kernel's `mmap` works in whole pages, so a file offset and a
virtual address that disagree inside a page cannot both be honoured.

```values
wx_flags = RWE
interp_present = yes
tls_present = yes
misaligned_mismatch = yes
relocatable_type = REL
```
