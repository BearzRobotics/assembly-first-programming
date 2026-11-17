#!/usr/bin/env python3
"""pedecode.py FILE: decode the PE32+ structures of Appendix G by hand with struct (no timestamp or checksum is printed)."""
import struct, sys
d = open(sys.argv[1], "rb").read()
print("DOS header: e_magic", d[:2], " e_lfanew (offset 0x3c) =", hex(struct.unpack_from("<I", d, 0x3c)[0]))
pe = struct.unpack_from("<I", d, 0x3c)[0]
print("signature at", hex(pe), d[pe:pe + 4])
COFF = "<HHIIIHH"
machine, nsec, stamp, symptr, nsym, optsize, chars = struct.unpack_from(COFF, d, pe + 4)
print("COFF header size", struct.calcsize(COFF), "at", hex(pe + 4), ": Machine", hex(machine), "NumberOfSections", nsec)
print("  SizeOfOptionalHeader", optsize, "Characteristics", hex(chars))
o = pe + 24
magic = struct.unpack_from("<H", d, o)[0]
f = lambda fmt, off: struct.unpack_from(fmt, d, o + off)[0]
print("optional header at", hex(o), "magic", hex(magic), "(PE32+)" if magic == 0x20b else "")
for name, fmt, off in [("AddressOfEntryPoint", "<I", 16), ("ImageBase", "<Q", 24), ("SectionAlignment", "<I", 32),
                       ("FileAlignment", "<I", 36), ("SizeOfImage", "<I", 56), ("SizeOfHeaders", "<I", 60),
                       ("Subsystem", "<H", 68), ("DllCharacteristics", "<H", 70), ("SizeOfStackReserve", "<Q", 72),
                       ("NumberOfRvaAndSizes", "<I", 108)]:
    v = f(fmt, off)
    print(f"  {name:20} at +{off:3} = {v:#x}")
names = ["Export", "Import", "Resource", "Exception", "Security", "BaseReloc", "Debug", "Architecture", "GlobalPtr", "TLS",
         "LoadConfig", "BoundImport", "IAT", "DelayImport", "CLR", "Reserved"]
print("data directories (RVA, size) start at +112; present ones:")
for i in range(16):
    rva, size = struct.unpack_from("<II", d, o + 112 + 8 * i)
    if rva or size:
        print(f"  [{i:2}] {names[i]:11} rva {rva:#8x} size {size:#7x}")
s = o + optsize
print("section table at", hex(s), "(40 bytes per section); VA = VirtualAddress, Raw = PointerToRawData/SizeOfRawData:")
for i in range(nsec):
    name, vsize, va, rawsize, rawptr, _, _, _, _, ch = struct.unpack_from("<8sIIIIIIHHI", d, s + 40 * i)
    print(f"  {name.rstrip(chr(0).encode()).decode():8} VA {va:#8x} VirtualSize {vsize:#8x} Raw {rawptr:#8x}/{rawsize:#7x} {ch:#010x}")
