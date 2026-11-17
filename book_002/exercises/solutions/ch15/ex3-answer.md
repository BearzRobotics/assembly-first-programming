# Chapter 15, exercise 3: the export table by hand (`out/widget.dll`)

`python3 ex3-export-walk.py ../../../chapters/15-pe-coff-internals/out/widget.dll` does the walk with raw reads:

    export directory at RVA 0x8000 (file offset 0x2800), size 0xa2
    DLL name 'widget.dll', ordinal base 1, 7 functions, 3 names
    AddressOfFunctions 0x8028, AddressOfNames 0x8044, AddressOfNameOrdinals 0x8050
    names (sorted): widget_add, widget_name, widget_sleep
    by name: widget_name is name #1, ordinal-array value 1, so ordinal 2, address RVA 0x1314
    by ordinal: 7 - base 1 = index 6, address RVA 0x133d; its name: none
      address table [0] (ordinal 1): RVA 0x1310
      address table [1] (ordinal 2): RVA 0x1314
      address table [2] (ordinal 3): forwarder 'KERNEL32.Sleep'
      address table [3] (ordinal 4): empty
      address table [4] (ordinal 5): empty
      address table [5] (ordinal 6): empty
      address table [6] (ordinal 7): RVA 0x133d

- By name: binary-search the sorted name array, take the same position in the ordinal array, add nothing (the value is an *index*; the ordinal is index + base), use it to index the address table.
- Ordinal 7 has no entry in the name array: it can only be reached by ordinal (`@7 NONAME` in `widget.def`).
- `widget_sleep` is ordinal 3, because the linker gave it the first free ordinal after the two I numbered (the `.def` file did not give it one). Ordinals 4, 5 and 6 are **empty** (RVA 0): the table is indexed by ordinal, so the numbers I skipped are holes (the directory says 7 functions and 3 names: 7 is the *size* of the address table, not the number of real exports, which is 4).
- The forwarder is recognised because its RVA (`0x8078`) lies **inside the export directory** (`0x8000` to `0x80a2`): the "function" is a string `KERNEL32.Sleep`.
