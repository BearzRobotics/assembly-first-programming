#!/usr/bin/env python3
"""ex3-export-walk.py FILE - walk the export directory by hand, with raw reads only (Chapter 16, exercise 3).
Prints the directory fields, then looks widget_name up by name and ordinal 7 up by ordinal, and finds the forwarder."""
import os
import struct
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "chapters", "16-pe-coff-internals"))
import pedump  # noqa: E402

p = pedump.PE(sys.argv[1])
dir_rva, dir_size = p.dirs[0]
(_, _, _, _, name, base, nfunc, nnames, aof, aon, aoo) = struct.unpack_from("<IIHHIIIIIII", p.d, p.off(dir_rva))
print(f"export directory at RVA {dir_rva:#x} (file offset {p.off(dir_rva):#x}), size {dir_size:#x}")
print(f"DLL name '{p.str(name)}', ordinal base {base}, {nfunc} functions, {nnames} names")
print(f"AddressOfFunctions {aof:#x}, AddressOfNames {aon:#x}, AddressOfNameOrdinals {aoo:#x}")
names = [p.str(p.u32(aon + 4 * i)) for i in range(nnames)]
print("names (sorted):", ", ".join(names))
i = names.index("widget_name")
ordinal_index = p.u16(aoo + 2 * i)
print(f"by name: widget_name is name #{i}, ordinal-array value {ordinal_index}, so ordinal {ordinal_index + base}, address RVA {p.u32(aof + 4 * ordinal_index):#x}")
idx = 7 - base
print(f"by ordinal: 7 - base {base} = index {idx}, address RVA {p.u32(aof + 4 * idx):#x}; its name: {'none' if idx not in [p.u16(aoo + 2 * k) for k in range(nnames)] else 'has one'}")
for k in range(nfunc):
    f = p.u32(aof + 4 * k)
    state = "empty" if f == 0 else (f"forwarder '{p.str(f)}'" if dir_rva <= f < dir_rva + dir_size else f"RVA {f:#x}")
    print(f"  address table [{k}] (ordinal {k + base}): {state}")
