# SGL logger format, as observed (reference specification for Chapter 34)

SPOILERS. Status: derived from the eight sample files, checked against the hold-out and challenge files; not an official specification (there is none: the format was invented for this book). Every fact below is re-checked by `check_ch34.py`.

## 1. Conventions

All integers are **little endian**. `u8 u16 u32 u64` are unsigned, `i32` is signed two's complement, `f32` is IEEE 754 single precision. A *time unit* is 1 ms for versions 1 to 3. Text is ASCII/UTF-8 without a terminator. **LEB128 varint** (versions 3 and 4): seven data bits per byte, least significant group first, the high bit says "more bytes follow". **Zigzag**: a signed integer n is written as the unsigned `(n << 1) ^ (n >> 63)` (0, -1, 1, -2 become 0, 1, 2, 3). **CRC-32** is the zlib/IEEE one (`zlib.crc32`).

## 2. Identification

Bytes 0 to 3 are `53 47 4c 1a` ("SGL" and Control-Z). Byte 4 is the version (1, 2, 3, 4), byte 5 the flags (meaning depends on the version).

## 3. Version 1 (the oldest logger)

| Offset | Size | Type | Name | Meaning |
|---:|---:|---|---|---|
| 0 | 4 | bytes | magic | `SGL\x1a` |
| 4 | 1 | u8 | version | 1 |
| 5 | 1 | u8 | flags | 0 |
| 6 | 2 | u16 | count | number of records |
| 8 | 4 | u32 | base | time of the first record, seconds since 1970-01-01 UTC |
| 12 | 8 × count | record | records | see below |

Record (8 bytes): `u16 dt` (milliseconds since the previous record; 0 for the first), `u8 channel`, `u8 kind`, `i32 value`. No names: the channels are called ch0, ch1, ... There is no trailer and no checksum; the file size is exactly 12 + 8 × count.

## 4. Version 2

| Offset | Size | Type | Name | Meaning |
|---:|---:|---|---|---|
| 0 | 4 | bytes | magic | `SGL\x1a` |
| 4 | 1 | u8 | version | 2 |
| 5 | 1 | u8 | flags | bit 0: values are `f32` instead of `i32` |
| 6 | 1 | u8 | nchan | number of channels |
| 7 | 1 | u8 | reserved | 0 |
| 8 | 4 | u32 | base | seconds since 1970-01-01 UTC |
| 12 | 4 | u32 | count | number of records (widened from 16 bits) |
| 16 | | table | channels | nchan entries: `u8 name_length`, the name, `u8 unit` |
| | 8 × count | record | records | as in version 1; with flag bit 0 the value is an `f32` |
| end − 4 | 4 | u32 | crc | CRC-32 of every byte before it |

Unit codes: 0 none, 1 degrees Celsius, 2 percent, 3 kPa, 4 mA, 5 lux (those seen).

## 5. Versions 3 and 4 (chunked)

Header: magic, version, flags (6 bytes). Bit 0 of the flags: the payload of the DATA chunk is a zlib stream (RFC 1950). Then **chunks** until the end of the file: `tag` (4 ASCII bytes), `u32 length`, `length` bytes of payload. A reader skips the chunks it does not know. The order seen: META, CHAN, (TICK), any number of NOTE and unknown chunks, DATA, CRCS (always last).

| Tag | Payload |
|---|---|
| META | `u64 base_ms` (milliseconds since 1970), `u32 count` (records), `u32` reserved 0 |
| CHAN | `u8 n`, then n × (`u8 name_length`, name, `u8 unit`, `u8 scale`) |
| NOTE | free text, ignored |
| TICK (version 4) | `u32`: microseconds per time unit (default 1000) |
| DATA | count records (after decompression): varint dt, varint channel, varint kind, varint zigzag(value) |
| CRCS | `u32` CRC-32 of every byte of the file before this chunk's tag |

A **scale** s means that a stored integer n stands for n / 10^s (the channel's reading). Version 4 differs from version 3 only in two things: the TICK chunk, and the stored readings of kind 0 being **deltas**: each is the difference from the previous reading of the same channel (the first from 0), in the scaled integers.

## 6. Records: kinds, time, values

`kind` 0 is a **sample**: the reading, which in versions 1 and 2 is in hundredths of the channel's unit (int) or in the unit itself (float). Kind 1 is a **marker**: the value is the marker's number, unscaled. Kind 2 is a **gap**: the logger stalled; the value is the length of the stall in time units, unscaled, and the record's own dt is 0. Time: `t = base + (sum of all dt so far) + (sum of the lengths of the gaps before this record)`; a gap record carries the time at which it began, and the next record's time includes the gap.

## 7. Checks a reader must make

Magic; version known; count records present and nothing after them (version 1) or after the CRC (versions 2 to 4); channel numbers and kinds valid; CRC (versions 2 to 4). A failure is reported and no partial output is produced.

## 8. Differences between versions

| | v1 | v2 | v3 | v4 |
|---|---|---|---|---|
| count | u16 | u32 | in META | in META |
| channel names, units | no | yes | yes, plus scale | yes, plus scale |
| value | i32 hundredths | i32 hundredths or f32 | varint, scaled | varint, scaled, delta |
| records | 8 bytes | 8 bytes | variable | variable |
| time unit | 1 ms | 1 ms | 1 ms | TICK (µs) |
| checksum | none | CRC-32 trailer | CRCS chunk | CRCS chunk |
| compression | no | no | optional (zlib) | optional |

## 9. Unknowns

The reserved byte (v2 offset 7) and the reserved word of META were always 0. The flags bits other than those described were always 0. Unit codes above 5 were never seen. The maximum number of channels is unknown (a `u8` in the table; records store the channel in a `u8` in v1 and v2 and in a varint in v3 and v4).
