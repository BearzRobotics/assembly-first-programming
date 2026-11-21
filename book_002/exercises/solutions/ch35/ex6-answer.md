# Chapter 35, exercise 6 — the command the usage does not list (milestone M6)

Evidence in order: (1) the string `audit` and the format `audit: %08x` in the strings list, while the usage text names five commands; (2) in the decompilation of `main` the chain `strcmp(cmd,"audit")` is guarded by `DAT_140019640 != 0`,
the variable set by `GetPrivateProfileIntA("store","audit",0,...)`; (3) the loop with the constants `0x811c9dc5` and `0x1000193` is FNV-1a (32-bit; offset basis and prime from the FNV description); (4) the text hashed is the output of a
`"%s:%d;"` format over sku and quantity (not price). Test: with `audit=1` the command prints `audit: dbf6be5c` on the lab data, equal to the Python re-computation in `check_ch35.py`; without it: `unknown command: audit`, exit 2.
Changing only a price does not change the value; changing a quantity does. Claim C13. What it is for is an inference (an integrity check of stock levels): nothing in the program says.
