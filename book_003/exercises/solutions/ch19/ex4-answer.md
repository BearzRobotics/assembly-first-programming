# Exercise 4: decoding BARs by hand

**BAR a**: raw `0xC001`, after all ones `0xFFFFFF01`. Bit 0 is 1: an **I/O** BAR. Mask off the two low bits: `0xFFFFFF00`; invert and add one in 16 bits: `~0xFF00 + 1 = 0x0100`: size **256 bytes**, base `0xC000`.

**BAR b**: raw `0xFEA0000C` and `0`, after all ones `0xFFF0000C` and `0xFFFFFFFF`. Bit 0 is 0 (memory); bits 2:1 = `10` (64-bit); bit 3 set (prefetchable). Combine: `0xFFFFFFFF_FFF00000`; invert and add one: `0x100000` = **1 MiB**, base `0xFEA00000`.

**BAR c**: raw `0xFEB00000`, after all ones `0xFFFFC000`: memory, 32-bit, not prefetchable. `~0xFFFFC000 + 1 = 0x4000` = **16 KiB**.

`ex4_bar_test.zig` checks all three against the chapter's `decodeBar` (`zig build test` in this directory).
