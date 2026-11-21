# Chapter 25, exercise 2: a checksum by hand

For a GET of the key `ab` with sequence number 9: type `03`, seq `09`, length `00 02`, payload `61 62`.
Sum: 3 + 9 + 0 + 2 + 0x61 + 0x62 = 3 + 9 + 2 + 97 + 98 = 209 = **0xd1**. The frame is `03 09 00 02 61 62 d1`.
`trailer.py` showed the sum hypothesis matching every frame (and the xor matching only a few, by chance: a one-byte check matches a wrong hypothesis about 1 time in 256 per frame,
and a few more where the two functions agree, e.g. frames whose bytes happen to cancel). The checker builds the frame with `kvp.encode` and compares: `03 09 00 02 61 62 d1`.
