# Chapter 8, exercise 3: from the string `Protocols:` to a function

`./gh.sh run curl-stripped ReFuncForString Protocols:` prints `0011e5b0 656 FUN_0011e5b0` (twice: the function refers to the string from two places).

- **Address in the file:** `0x1e5b0` (Ghidra's address `0x11e5b0` minus the 0x100000 at which Ghidra loads a position-independent program). `python3 -I keymap.py 0x11e5b0` does the subtraction.
- **Answer key:** `tool_version_info`, 678 bytes in the symbol build (`nm -S`), the function that builds the `--version` text; Ghidra's body for it has 656 addresses, because it counts the instruction bytes of the function body it found and `nm` the size the linker recorded, which includes alignment padding.
