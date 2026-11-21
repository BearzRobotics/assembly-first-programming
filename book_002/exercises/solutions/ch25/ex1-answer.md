# Chapter 25, exercise 1: the first frame by hand

`./demos.sh capture_hex` (the first line of the capture, client to server):

```text
01 01 00 07 4b 56 50 01 6b 76 63 3f
```

- byte 0 `01`: the type (the first request of every session; the answer's type is `81`: requests have the high bit clear, responses set);
- byte 1 `01`: the sequence number (the answer echoes it);
- bytes 2-3 `00 07`: the payload length, **big endian**: 7 bytes follow before the last byte;
- payload `4b 56 50 01 6b 76 63` = `K V P`, a byte `01`, `k v c`: a magic, a version, a name;
- last byte `3f`: the checksum (the sum modulo 256 of the 11 bytes before it: `0x01+0x01+0x00+0x07 = 9`, `0x4b+0x56+0x50 = 0xf1`, `0x01`, `0x6b+0x76+0x63 = 0x144`: total `0x23f`, low byte `3f`).
