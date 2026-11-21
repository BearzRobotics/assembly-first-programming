# ZPK writer: behaviour (excerpt)
- `zpkw [-2] OUT FILE...` writes one archive OUT holding the named files.
- The archive starts with `ZPK`, a version byte (1, or 2 with `-2`), flags (u16 little endian), the entry count (u16 LE),
  the total length (u32 LE) and the CRC-32 of everything after the first 16 bytes (u32 LE).
- With fewer than two names after the options: the line `usage: zpkw [-2] OUT FILE...` on standard error, exit status 2.
