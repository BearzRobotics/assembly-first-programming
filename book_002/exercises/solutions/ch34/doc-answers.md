# Documentation exercise: RFC 1950 (spoilers)

RFC 1950 section 2.2: a zlib stream is a two-byte header (CMF, FLG), an optional dictionary id, the compressed data (RFC 1951) and a four-byte **Adler-32** checksum of the *uncompressed* data, stored most significant byte first (big endian, unlike everything else in the SGL format). The header must satisfy `(CMF * 256 + FLG) mod 31 == 0` (FCHECK); CMF's low four bits are the method (8 = deflate) and the high four the window size; FLG bit 5 says that a dictionary id follows.

On the DATA chunk of `lab_v3z.sgl`: the first two bytes are `78 9c`; 0x789c = 30876 = 31 × 996, divisible by 31; method 8, window 32 KiB, no dictionary. The last four bytes, read big endian, equal `zlib.adler32` of the decompressed payload, and the decompressed payload is exactly the DATA chunk of `lab_v3.sgl` [C15].
