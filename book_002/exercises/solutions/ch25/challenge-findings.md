# Chapter 25, independent challenge: `device2.img`

Run: `python3 challenge_solution.py ../../../chapters/25-firmware-and-embedded-reverse-engineering/out/device2.img`

| Claim | Evidence | Status |
|---|---|---|
| The magic is `NOVA` | `xxd -l 8`: `4e4f 5641`, ASCII | confirmed |
| Numbers are **big-endian** | the two 16-bit words after the magic are `0402` and `0003`; as little-endian they would be 0x0204 = 516 and 0x0300 = 768 entries, in a 476-byte file | confirmed (the count only makes sense one way) |
| Version 4.2, three sections | `0x0402` = 4.2 (high byte major); the count is 3 | inferred (the 4.2 is also in the release notes inside) |
| Table: 10 bytes per entry `{kind u8, flags u8, offset u32, length u32}` starting at byte 8 | the first entry is `01 00 00 00 00 26 00 00 01 18`: kind 1, offset 0x26 = 38 = 8 + 3 x 10, length 0x118 = 280 | confirmed (offsets and lengths tile the file exactly) |
| Section 1 is AVR code, the same as Chapter 25's `avr_fw.bin` | its first bytes are the `0c 94 xx 00` vector table; `cmp` with `out/avr_fw.bin` | confirmed |
| Section 2 is gzip (flags 1: compressed) | `1f 8b` header; `gzip -dc` gives release notes saying the data section is "masked with a single byte: thirty times the number of table entries" | confirmed |
| Section 3 is XORed with 90 | 30 x 3 = 90 = 0x5a; XOR all bytes with `0x5a` gives readable text | confirmed |
| Maintenance password `ember-37` | the decoded section reads `maintenance-password=ember-37` and `build=4.2.0` | confirmed |

How to find the key without the notes: single-byte XOR has only 256 keys; try each and keep the one that gives printable text (`0x5a` here). The notes confirm it. A masked text keeps the *shape* of text (the same byte differences between letters, a low entropy around 4 to 5 bits), which is what separates it from compression or encryption.
