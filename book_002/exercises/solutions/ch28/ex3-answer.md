# Chapter 28, exercise 3: whose number is it?

**`0xEDB88320`.** It is the CRC-32 polynomial in reflected bit order, public since long before this program: RFC 1952 (gzip) section 9 gives the
algorithm and the table construction with this constant, zlib's `crc32.c` uses it, and the PNG specification has the same code. Evidence outside the
analysed program, computed here:

```
python3 -c 'import zlib; print(hex(zlib.crc32(b"123456789")))'      -> 0xcbf43926   (the published check value of CRC-32)
python3: a bit-at-a-time loop with 0xEDB88320 gives table[1] = 0x77073096, the first non-zero entry of the usual table
```

Where it goes in the log: a `public-doc` record, role analyst or implementer, for the RFC 1952 copy that was read (the hash of the file you read).

**`1700000000`.** The default time stamp of a version-2 entry when `ZPK_MTIME` is not set. Evidence outside the analysed program's *code*: an
observation. `./out/zpkw -2 a.zpk tiny.txt` writes the four bytes `00 f1 53 65` after the method byte (little endian: `0x6553f100` = 1700000000,
14 November 2023, 22:13:20 UTC). Where it goes in the log: a `transcript` record (analyst, observed), and a line in the specification that states the
default and cites the observation. After that, the implementer's use of the number is explained by the specification, which is the point.
