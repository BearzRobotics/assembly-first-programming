#!/usr/bin/env python3
"""doc2-dynsym-count.py FILE - the number of entries of .dynsym, the way a loader gets it: from DT_GNU_HASH.

The dynamic section has no tag for the length of the dynamic symbol table. The GNU hash table (DT_GNU_HASH) is:
  header  nbuckets, symoffset, bloom_size, bloom_shift   (four 32-bit words)
  bloom   bloom_size 64-bit words
  buckets nbuckets 32-bit words: the index of the first symbol of each chain (0 = empty)
  chains  one 32-bit word per symbol from symoffset on: a hash with bit 0 set at the LAST symbol of a chain.
The symbols before symoffset are not hashed (the undefined ones). So: the last bucket's chain, walked to its end, gives the last symbol."""
import os
import struct
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "chapters", "15-elf-internals"))
import elfparse  # noqa: E402


def count(path):
    e = elfparse.Elf(path)
    base = e.va_to_off(e.dyn_value(0x6ffffef5)[0])
    nbuckets, symoffset, bloom_size, _shift = struct.unpack_from("<IIII", e.d, base)
    buckets = base + 16 + bloom_size * 8
    chains = buckets + nbuckets * 4
    last = max(struct.unpack_from(f"<{nbuckets}I", e.d, buckets))
    if last < symoffset:
        return symoffset           # nothing is hashed: only undefined symbols
    i = last
    while not struct.unpack_from("<I", e.d, chains + (i - symoffset) * 4)[0] & 1:
        i += 1
    return i + 1


if __name__ == "__main__":
    for f in sys.argv[1:]:
        print(f"{os.path.basename(f)}: {count(f)} dynamic symbols (the section table says {len(elfparse.Elf(f).dynsyms())})")
