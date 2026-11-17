# Chapter 35, documentation exercise — what is CRC-32?

RFC 1952 (GZIP file format specification 4.3), the section on the CRC: "the CRC-32 algorithm ... the polynomial `EDB88320` (reflected), 32-bit register initialised to all ones, the result complemented", with a sample C implementation (`make_crc_table`, `update_crc`) that is the table form of the loop in the client. The RFC is cached in `reference/manuals/rfc/`; `check_ch35.py`
checks that it contains `EDB88320` (claim R21). Experiment: `zlib.crc32(b"c0de0000:tin-whistle-7")` equals the recorded digest (`edc04de1`) and a three-line bit-by-bit Python loop with the same constant gives the same value (the loop and `zlib` are the same function).
Consequence for the report: the digest is a checksum, not a keyed MAC (R16c, inferred).
