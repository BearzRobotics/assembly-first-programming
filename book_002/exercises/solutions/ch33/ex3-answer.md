# Exercise 3: what the CRC covers (spoilers)

The last four bytes of `greenhouse_v2.sgl`, read as a little-endian 32-bit number, equal `zlib.crc32` of **every byte before them**, from offset 0 (the magic included) to the end of the last record [C10]. Method: compute `zlib.crc32(data[a:b])` for the plausible starts (0, 4, 16, the start of the records) and the plausible ends (the end of the records, the end minus 4); only `a = 0` with `b = len - 4` matches.

`corrupt_v2.sgl` is the same file with one bit flipped: comparing the two byte by byte (`cmp -l`) gives a single differing position, offset 100 (decimal; 0x64), whose bytes differ by `0x01`: bit 0. Its stored CRC is unchanged and no longer matches the content, which is what a reader must report [C11]. In version 3 the CRCS chunk follows the same rule: it covers everything before its own tag [C16].
