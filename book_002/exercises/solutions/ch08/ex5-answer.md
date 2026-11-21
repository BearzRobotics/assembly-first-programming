# Chapter 8, exercise 5: the biggest functions

`./gh.sh run curl-stripped ReListFunctions | sort -k2 -n -r | head -3`:

| Ghidra address | Size (Ghidra) | Answer key |
|---|---|---|
| `0x119410` | 18,785 | `getparameter`: handles one command-line option (met in §8.8) |
| `0x10e1c0` | 11,240 | `config2setopts`: installs every libcurl option for a transfer, including the callbacks of Chapter 9 |
| `0x176470` | 6,795 | `http_rw_hd.isra.0`: reads and parses the HTTP response headers (the `.isra.0` suffix is gcc's: a copy of the function specialised for its arguments) |

The first is the one met in the chapter. The second matters for Chapter 9: its job is to pass `tool_write_cb` and the other callbacks to the library.
