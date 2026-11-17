#!/usr/bin/env python3
"""mkdisk.py - assemble the boot disk image from its parts (the layout is the contract between stage1.s and the tools).

    LBA 0        stage1.bin     the boot sector (512 bytes, ends with 55 AA)
    LBA 1..64    entry.bin + loader.bin    (64 sectors, padded with zeros; the loader starts at byte 0x1000 of this area)
    LBA 65..256  kernel ELF file           (192 sectors = 96 KiB at most)
    LBA 257      the command line          (one sector, NUL terminated)

usage: mkdisk.py OUT.img STAGE1.bin ENTRY.bin LOADER.bin KERNEL.elf ['command line']"""
import sys

SECTOR = 512
LOADER_SECTORS, KERNEL_SECTORS = 64, 192
LOADER_OFFSET = 0x1000          # 0x8E00 - 0x7E00: the loader is linked at 0x8E00, the area is loaded at 0x7E00


def build(stage1, entry, loader, kernel, cmdline=b""):
    if len(stage1) != SECTOR or stage1[510:] != b"\x55\xaa":
        raise SystemExit("stage1 must be exactly 512 bytes ending in 55 AA")
    if len(entry) > LOADER_OFFSET:
        raise SystemExit("entry.bin does not fit before the loader")
    area = entry.ljust(LOADER_OFFSET, b"\0") + loader
    if len(area) > LOADER_SECTORS * SECTOR:
        raise SystemExit(f"loader area too big: {len(area)} bytes")
    if len(kernel) > KERNEL_SECTORS * SECTOR:
        raise SystemExit(f"kernel too big: {len(kernel)} bytes (at most {KERNEL_SECTORS * SECTOR})")
    if len(cmdline) >= SECTOR:
        raise SystemExit("command line too long")
    return (stage1 + area.ljust(LOADER_SECTORS * SECTOR, b"\0") + kernel.ljust(KERNEL_SECTORS * SECTOR, b"\0")
            + cmdline.ljust(SECTOR, b"\0"))


def main(argv):
    if len(argv) not in (6, 7):
        raise SystemExit(__doc__)
    out, s1, en, ld, kn = argv[1:6]
    cmd = argv[6].encode() if len(argv) == 7 else b""
    rd = lambda p: open(p, "rb").read()
    open(out, "wb").write(build(rd(s1), rd(en), rd(ld), rd(kn), cmd))


if __name__ == "__main__":
    main(sys.argv)
