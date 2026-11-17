# Chapter 26, exercise 3: is `keycheck_bent` packed?

Four observations (all in `check_ch26.py`):
1. `readelf -SW`: "There are no sections in this file."
2. `readelf -lW`: two `LOAD` segments; the first has `FileSiz 0x1000` and `MemSiz 0xb7268`: room for 750 KiB the file does not contain.
3. Entropy of the whole file 8.00 bits per byte, and `strings | grep ember` finds nothing.
4. `upx -d -q -o out/x out/keycheck_bent` says `NotPackedException: not packed by UPX`, although the file runs (`./safe-run.sh out/keycheck_bent ember-37` prints `access granted`): a stub that works without the markers the tool looks for.
(The entry point is in the last segment, not at the start of any code.)

Unpacking: `gdb -q -batch -x unpack.gdb --args out/keycheck_bent ember-37` stops at the first `write` of the original program and dumps `0x401000-0x486000` and `0x486000-0x4b0000`; `compare_dump.py` shows both are identical to the `.text` and `.rodata` of the program before packing, and `strings out/dump_rodata.bin | grep ember` gives the key **`ember-37`**.
