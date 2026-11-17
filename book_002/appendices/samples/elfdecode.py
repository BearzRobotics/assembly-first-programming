#!/usr/bin/env python3
"""elfdecode.py FILE: decode the ELF64 structures of Appendix F by hand with struct, to prove the field offsets and sizes."""
import struct, sys
d = open(sys.argv[1], "rb").read()
EH = "<16sHHIQQQIHHHHHH"
(ident, e_type, e_machine, e_version, e_entry, e_phoff, e_shoff, e_flags, e_ehsize, e_phentsize, e_phnum, e_shentsize,
 e_shnum, e_shstrndx) = struct.unpack_from(EH, d, 0)
print("Elf64_Ehdr size", struct.calcsize(EH), "(e_ehsize =", e_ehsize, ")")
print("e_ident", ident[:4], "class", ident[4], "data", ident[5], "version", ident[6], "osabi", ident[7])
for name, off, val in [("e_type", 16, e_type), ("e_machine", 18, e_machine), ("e_entry", 24, e_entry), ("e_phoff", 32, e_phoff),
                       ("e_shoff", 40, e_shoff), ("e_phentsize", 54, e_phentsize), ("e_phnum", 56, e_phnum),
                       ("e_shentsize", 58, e_shentsize), ("e_shnum", 60, e_shnum), ("e_shstrndx", 62, e_shstrndx)]:
    print(f"{name:12} at offset {off:2}  = {val:#x}" if name in ("e_entry", "e_phoff", "e_shoff") else f"{name:12} at offset {off:2}  = {val}")
PH = "<IIQQQQQQ"
print("Elf64_Phdr size", struct.calcsize(PH), "(e_phentsize =", e_phentsize, ")")
SH = "<IIQQQQIIQQ"
print("Elf64_Shdr size", struct.calcsize(SH), "(e_shentsize =", e_shentsize, ")")
print("Elf64_Sym size", struct.calcsize("<IBBHQQ"), " Elf64_Rela size", struct.calcsize("<QQq"))
# find .rela.plt and decode its first entry
secs = [struct.unpack_from(SH, d, e_shoff + i * e_shentsize) for i in range(e_shnum)]
shstr = secs[e_shstrndx]
names = {}
for i, s in enumerate(secs):
    end = d.index(b"\0", shstr[4] + s[0])
    names[d[shstr[4] + s[0]:end].decode()] = s
rp = names[".rela.plt"]
off, info, addend = struct.unpack_from("<QQq", d, rp[4])
print("first .rela.plt entry: r_offset", hex(off), "r_info", hex(info), "= symbol", info >> 32, "type", info & 0xffffffff, "addend", addend)
