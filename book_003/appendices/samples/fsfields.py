#!/usr/bin/env python3
"""Decode the on-disk fields the appendix names, with struct, from the images made by the Makefile (nothing is typed in:
every value is read back from the bytes)."""
import struct, sys, zlib
def rd(path, off, n):
    with open(path, "rb") as f:
        f.seek(off); return f.read(n)
what = sys.argv[1]
if what == "mbr":
    sec = rd("out/disk.img", 0, 512)
    print("signature at 510:", sec[510:512].hex(), " partition table at 446, 4 entries x 16 bytes")
    for i in range(4):
        e = sec[446 + 16 * i: 462 + 16 * i]
        boot, typ, lba, n = e[0], e[4], struct.unpack("<I", e[8:12])[0], struct.unpack("<I", e[12:16])[0]
        if typ: print(f"entry {i}: boot={boot:#04x} type={typ:#04x} first LBA={lba} sectors={n}")
elif what == "gpt":
    h = rd("out/gpt.img", 512, 92)
    sig, rev, hs, crc, _, mylba, alt, first, last = struct.unpack("<8sIIIIQQQQ", h[:56])
    guid, ent_lba, nent, esz, ecrc = struct.unpack("<16sQIII", h[56:92])
    print("signature:", sig.decode(), f"revision {rev:#010x} header size {hs}")
    print(f"my LBA {mylba}, backup header LBA {alt}, usable LBAs {first}..{last}")
    print(f"entries at LBA {ent_lba}: {nent} entries of {esz} bytes")
    hdr = bytearray(h); hdr[16:20] = bytes(4)
    print("header CRC-32 matches (zlib.crc32 of the 92 bytes with the field zeroed):", zlib.crc32(bytes(hdr)) == crc)
    ents = rd("out/gpt.img", ent_lba * 512, nent * esz)
    print("entries array CRC-32 matches:", zlib.crc32(ents) == ecrc)
    e0 = ents[:128]
    print("entry 0 first/last LBA:", struct.unpack("<QQ", e0[32:48]))
elif what == "ext4":
    sb = rd("out/ext.img", 1024, 1024)
    magic = struct.unpack("<H", sb[56:58])[0]
    log_bs = struct.unpack("<I", sb[24:28])[0]
    print(f"superblock at byte 1024; magic at offset 56 = {magic:#06x}; block size = {1024 << log_bs}; blocks = {struct.unpack('<I', sb[4:8])[0]}")
elif what == "fat":
    b = rd("out/fat.img", 0, 512)
    bps, spc, rsv, nfat, rootent = struct.unpack("<HBHBH", b[11:19])
    label = b[43:54].decode().strip()
    print(f"bytes/sector {bps}, sectors/cluster {spc}, reserved {rsv}, FATs {nfat}, root entries {rootent}")
    print("label", label, "| fs type string at 54:", b[54:62].decode().strip(), "| signature at 510:", b[510:512].hex())
