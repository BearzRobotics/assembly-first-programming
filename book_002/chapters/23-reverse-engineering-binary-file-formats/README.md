# Chapter 23 — Reverse Engineering Binary File Formats

<!-- diagrams: 6 -->

**Prerequisites:** Book 2, Chapters 3 (identifying an executable: magic numbers, `file`, `xxd`), 4 (reading disassembly), 7 (static analysis) and 13 (system and library interfaces); from Book 1, [data layout and records](../../../book_001/chapters/12-records/README.md) (Chapter 12) and [files](../../../book_001/chapters/21-files/README.md) (Chapter 21).

**By the end of this chapter you can:**
- Recognize a file's type from its first bytes, and say what you know and what you only suspect.
- Find, by experiment, the fields of an unknown header: lengths, counts, versions, flags, offsets.
- Tell little endian from big endian in a hex dump, and spot a format that uses both.
- Identify a checksum (CRC-32, Adler-32), and *search* for the bytes it covers instead of guessing.
- Recognize run-length coding and deflate by their bytes, and recover the rule that chooses between them.
- Write a **format specification** as a table, and prove it with a parser (and a builder) that agrees with the original program on random inputs.

Chapters 7 to 13 took a *program* apart. A great deal of the work of reverse engineering is not about code at all: someone hands you a file, a save game, a firmware blob, a cache, a database page, and wants to know what is in it. The program that reads it may be unavailable, or may be what you are *replacing*. This chapter is the discipline for that: read the bytes, make a hypothesis, change one thing, look again, and **write the result down as a specification that a program can check**.

All the files here are formats **we invented** for the book (so there is no one to infringe, and the answer is known). The method is the one used on real formats; where a real format differs I say so, and where I did not run something I say that too.

## 23.1 The method, in five moves

```text
        +-----------+      +-------------+      +--------------+
        | 1 OBSERVE | ---> | 2 HYPOTHESIZE| ---> | 3 VARY ONE   |
        | magic,    |      | "bytes 8-11  |      | THING, write |
        | size,     |      |  are the     |      | the file     |
        | repeats   |      |  length"     |      | again        |
        +-----------+      +-------------+      +--------------+
              ^                                         |
              |                                         v
        +-----------+      +-------------+      +--------------+
        | 5 SPECIFY | <--- | 4 VERIFY    | <--- | what moved?  |
        | a table,  |      | a parser    |      | what stayed? |
        | not a     |      | that agrees |      | wrong guess: |
        | memory    |      | with ALL    |      | back to 2    |
        +-----------+      +-------------+      +--------------+
```

Three things make this possible. If you can run the program that *writes* the format (or any producer), you can vary the input and watch the output change; that is far stronger than staring at one file. If you only have files, you compare several. And you do not stop when the hypothesis fits the file you looked at: you stop when a parser built from the hypothesis **rejects everything the format forbids and reproduces everything it allows**.

## 23.2 The lab

`make` builds one program and a handful of files:

- `out/zpkw` is a **stripped** command-line tool that packs files into an archive. Its source, `samples/zpkw.c`, is the answer key: do not read it until §23.9.
- `out/inputs/` are small input files: `tiny.txt` (three bytes), `notes.txt` (text), `runs.dat` (long runs of repeated bytes), `empty.txt` and `mixed.bin`.
- `out/demo/` holds archives made from them; `out/wild.zpk` is an archive *from outside*, made by something else (§23.8).
- `out/mystery1.qsb` and `out/mystery2.qsb` are for the challenge (§23.12): a different format, with only the files and no producer.

The archive format is called **ZPK**. With no help from the source, what can the program itself tell us?

<!-- run: ./out/zpkw -->
```text
$ ./out/zpkw
usage: zpkw [-2] OUT FILE...
```

<!-- run: strings -n 5 out/zpkw | grep -i 'zpk\|usage' -->
```text
$ strings -n 5 out/zpkw | grep -i 'zpk\|usage'
usage: zpkw [-2] OUT FILE...
ZPK_MTIME
zpkw: name too long: %s
```

The tool packs the named files into `OUT`; `-2` presumably selects version 2 (the archives will say); and it reads an environment variable called `ZPK_MTIME`, which suggests that archives hold a time stamp. Note the order of evidence: I am not claiming any of this yet.

## 23.3 Magic numbers and the first look

A **magic number** is a few bytes at the start of a file that say what kind of file it is. Four you have met, with the bytes the tools here show:

<!-- run: head -c 4 /bin/ls | xxd -->
```text
$ head -c 4 /bin/ls | xxd
00000000: 7f45 4c46                                .ELF
```

An ELF file begins with `7f 45 4c 46` (`DEL`, `E`, `L`, `F`); a gzip file with `1f 8b`; and a file's magic is *chosen by its designer*, usually to be unlikely in text. Look at the four files in `out/demo/unknown/` (the names tell you nothing):

<!-- run: for f in out/demo/unknown/*.bin; do printf '%s  ' $f; head -c 6 $f | xxd -p; done -->
```text
$ for f in out/demo/unknown/*.bin; do printf '%s  ' $f; head -c 6 $f | xxd -p; done
out/demo/unknown/a.bin  5a504b020100
out/demo/unknown/b.bin  d75153420d0a
out/demo/unknown/c.bin  1f8b08000000
out/demo/unknown/d.bin  7f454c460201
```

`c.bin` starts `1f 8b 08`: gzip (method 8 is deflate); `d.bin` is the ELF of Chapter 14; `file` knows both. `file` does *not* know the other two:

<!-- run: file -b out/demo/unknown/a.bin out/demo/unknown/b.bin -->
```text
$ file -b out/demo/unknown/a.bin out/demo/unknown/b.bin
data
data
```

`file` says **`data`**: "I do not recognize this", which is information. (It reads a database of magic numbers, `/usr/share/misc/magic.mgc`; `man 5 magic` describes the format of its source. A format that is not in the database is not therefore unstructured.) Our two unknowns begin `5a 50 4b 02` (`ZPK` and a byte, `02`) and `d7 51 53 42 0d 0a` (a high-bit byte, `QSB`, then a carriage return and a line feed). Why those last two? A designer who puts `0d 0a` in the magic gets a cheap detector for a file that was copied in *text mode* by a system that rewrites line endings: the corrupted magic no longer matches. Real formats do exactly this (PNG's signature is built on the same idea); here it is a hypothesis, and what we can say is only that the bytes are what a careful designer would pick.

The first byte after `ZPK` is `01` in some archives and `02` in others: a **version**. We will confirm that.

## 23.4 Reading a header

Make the smallest archive possible and look at all of it:

<!-- run: xxd out/demo/tiny.zpk -->
```text
$ xxd out/demo/tiny.zpk
00000000: 5a50 4b01 0000 0100 2900 0000 e633 0ee1  ZPK.....)....3..
00000010: 0874 696e 792e 7478 7400 0000 0003 0000  .tiny.txt.......
00000020: 0003 7a7a 6fed 6869 0a                   ..zzo.hi.
```

The input was `tiny.txt`, three bytes, `hi` and a newline: they are the last three bytes of the file (`68 69 0a`, shown as `hi.`), so everything before them is *structure*. The name `tiny.txt` is also visible in ASCII (`74 69 6e 79 2e 74 78 74`), preceded by a byte `08`: its length. That is already one field, found by looking at the text: **a length byte followed by that many bytes**. Pascal strings, as such a prefix is called, are common; the alternative is a terminating zero byte (a C string), and the way to tell is that here there is no zero after the name.

### Length fields

The file is 41 bytes long. Bytes 8 to 11 are `29 00 00 00`:

<!-- run: stat -c %s out/demo/tiny.zpk -->
```text
$ stat -c %s out/demo/tiny.zpk
41
```
<!-- run: python3 peek.py out/demo/tiny.zpk 8 4 -->
```text
$ python3 peek.py out/demo/tiny.zpk 8 4
offset 8: bytes 29 00 00 00  little endian 41  big endian 687865856
```

`peek.py` shows the four bytes both ways, and one reading is believable: `0x29` is 41, **the size of the file**, stored as a 32-bit little-endian number. A field that equals the file size is a **total length**. Its purpose is to let a reader detect a truncated or extended file. Check it again on another archive before believing it: `one.zpk` has `d7 00 00 00` there (215), and its size is <!-- expect: stat -c %s out/demo/one.zpk => 215 -->215 bytes. (Two samples are an observation; the fuzz test in §23.8 checks it on hundreds.)

### Endianness

The same four bytes read the other way give 687,865,856, not a size. The rule of thumb is the small-number test: a small value stored little endian has its **zero bytes at the end** of the field (`29 00 00 00`), stored big endian at the **front** (`00 00 00 29`). Now look at the entry that follows the name in `tiny.zpk`: after `tiny.txt` come `00` and then `00 00 00 03 00 00 00 03`. Two four-byte numbers, both 3, with their zeros *in front*: **big endian**. The header, then, is little endian, and these two fields are not.

```text
     little endian  (header)                    big endian  (entry sizes)
     value 41 = 0x29                            value 3
     +----+----+----+----+                      +----+----+----+----+
     | 29 | 00 | 00 | 00 |   low byte first     | 00 | 00 | 00 | 03 |   high byte first
     +----+----+----+----+                      +----+----+----+----+
     offset 8   9   10  11                       offset +0   +1   +2   +3
```

A format that mixes the two is not rare (many network-derived formats are big endian inside a host-order container). It is a nuisance rather than a puzzle: decide field by field, and write the order next to each field in the specification. There is no way to tell from the bytes alone which order is "right" for a value like `00 03 00 00`; you decide by which reading gives a believable number *in every sample*.

### Counts, versions, flags

Bytes 6 and 7 are `01 00` in `tiny.zpk` and `03 00` in `one.zpk`, which has three files. A **count** of entries. Bytes 4 and 5 are `00 00` in version 1 and `01 00` in version 2 (compare):

<!-- run: xxd out/demo/tiny2.zpk -->
```text
$ xxd out/demo/tiny2.zpk
00000000: 5a50 4b02 0100 0100 2d00 0000 75bb 73bc  ZPK.....-...u.s.
00000010: 0874 696e 792e 7478 7400 00f1 5365 0000  .tiny.txt...Se..
00000020: 0003 0000 0003 7a7a 6fed 6869 0a         ......zzo.hi.
```

The version byte is now `02`, the flags field `01 00`, and the entry has gained four bytes (`00 f1 53 65` after the method byte `00`) before the sizes: a little-endian number, `0x6553f100`, which is 1,700,000,000: a Unix time, the one the program takes from `ZPK_MTIME` (its default; set the variable to another value and those four bytes change: exercise 5). So **version 2 adds a modification time to each entry**, and sets the flags bit that says so. Note what I do *not* know from this: whether the flag bit is a real feature switch (a reader that honors it) or a redundant copy of the version; that depends on what a reader does, not on what the writer writes. The specification must say which I assumed.

```text
  header (16 bytes, little endian)               entry, version 1                     version 2 adds
  +------+---------+---------+------+------+     +-----+-----------+--------+        +------------+
  |ZPK   | version | flags   |count | total| CRC |namel| name      | method |        | mtime u32  |
  |3 B   | u8      | u16     | u16  | u32  | u32 |u8   | namel B   | u8     |        | little end.|
  +------+---------+---------+------+------+-----+-----+-----------+--------+--------+------------+
  0      3         4         6      8      12    16                                  after method
                                              then, big endian:  raw len u32 | stored len u32
                                              then, little endian: CRC-32 of the raw data u32 | stored bytes
```

## 23.5 Checksums

The last header field, bytes 12 to 15 (`e6 33 0e e1` in `tiny.zpk`), is not a length or a count: it looks random. A four-byte field that looks random and sits in a header is, until proven otherwise, a **checksum**. The question is which algorithm and over *which bytes*, and a program can search for both, because a 41-byte file has only a few hundred slices:

<!-- run: python3 crcfind.py out/demo/tiny.zpk 12 -->
```text
$ python3 crcfind.py out/demo/tiny.zpk 12
CRC-32 of bytes 16..40 (25 bytes) = the field read little endian
```

`crcfind.py` tries CRC-32 and Adler-32 over every slice of the file that does not contain the field, reading the field both ways. It finds exactly one: the **CRC-32 of bytes 16 to the end** (everything after the header), the field read little endian. In `one.zpk` the same:

<!-- run: python3 crcfind.py out/demo/one.zpk 12 -->
```text
$ python3 crcfind.py out/demo/one.zpk 12
CRC-32 of bytes 16..214 (199 bytes) = the field read little endian
```

This works for a reason you should keep in mind, and fails for others. A checksum is a function of its bytes: if the field depends on exactly those bytes, only one slice can match (a 32-bit value matching by accident on a slice of a few hundred bytes has a chance of about 2⁻³² per try; a handful of matches would mean the file has a repeated structure, not luck). It *fails* if the checksum covers a range with a hole (the checksum field itself zeroed during the computation, as many formats do: then you must try that too), if the algorithm is not one on the list (CRC-16 variants are legion; so are CRC-32 variants with another polynomial or a different initial value, and the search has to know about them), or if the field is a *keyed* hash or a signature, which no search will find without the key.

The program is also a witness. If a checksum is a CRC-32 with the usual polynomial, the program contains the constant that drives it (`0xedb88320`, the reflected form), whether it computes a table or uses the instruction `crc32`:

<!-- run: objdump -d -M intel out/zpkw | grep -c edb88320 -->
```text
$ objdump -d -M intel out/zpkw | grep -c edb88320
1
```

One immediate. The disassembly around it is a loop that runs eight times (`mov ecx, 8`) doing `and eax, 0xedb88320` inside a loop that counts to `0x100`: eight bit-steps for each of 256 table entries, which is how a table-driven CRC-32 builds its table. Recognizing a standard algorithm by its constant (`0xedb88320` CRC-32; `0x67452301` MD5 and SHA-1; `65521` Adler-32) is the fastest way to turn a mystery function into a library call. The entries also each carry a CRC-32, of the *uncompressed* data (the four bytes after the two sizes: `7a 7a 6f ed` is `0xed6f7a7a`, the CRC-32 of `hi` and a newline, which exercise 2 checks).

```text
   what the file checksum covers                    what an entry checksum covers
   +--------+--------------------------------+      +-------------------------+
   | header | everything after the header    |      | raw (uncompressed) data |
   | 16 B   | (all entries, byte for byte)   |      | of that one entry       |
   +--------+--------------------------------+      +-------------------------+
            ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^
            CRC-32 here, stored at offset 12
```

## 23.6 Compression

Pack `runs.dat` (40 `A`, three `B`, 300 `C`, then `x`, `y`, `z`, 346 bytes) and look at the entry:

<!-- run: xxd out/demo/runs.zpk -->
```text
$ xxd out/demo/runs.zpk
00000000: 5a50 4b01 0000 0100 3400 0000 b124 22b4  ZPK.....4....$".
00000010: 0872 756e 732e 6461 7401 0000 015a 0000  .runs.dat....Z..
00000020: 000e 33b8 ddbd 2841 0342 ff43 2d43 0178  ..3...(A.B.C-C.x
00000030: 0179 017a                                .y.z
```

The entry says the raw length is `0x15a` = 346 and the stored length is `0x0e` = 14, **fourteen bytes for 346**. The method byte (the byte before the sizes) is `01`. Look at the fourteen bytes: `28 41 03 42 ff 43 2d 43 01 78 01 79 01 7a`. In pairs: `28 41` is 40 and `A`; `03 42` is 3 and `B`; `ff 43` is 255 and `C`; `2d 43` is 45 and `C` (255 + 45 = 300); and then `01 78`, `01 79`, `01 7a` are one each of `x`, `y`, `z`. This is **run-length encoding**: pairs of (count, byte). Its recognizable signature is a stored block of *even* length whose even-offset bytes are small numbers and whose odd-offset bytes look like data; and a count that stops at `ff` (255) because it is one byte, with the rest of the run in the next pair.

When does the writer choose it? The method byte is `00` for the three-byte `tiny.txt`, so it is a *choice*. Try small inputs and read the method byte (the script writes each string to a file, packs it with `zpkw`, and prints byte 18, where the method byte of a one-entry archive with a one-letter name is):

<!-- run: ./rulecheck.sh aabb aaab aaaa abab a aaaaaaaa -->
```text
$ ./rulecheck.sh aabb aaab aaaa abab a aaaaaaaa
aabb       raw  4  method 00  stored  4
aaab       raw  4  method 00  stored  4
aaaa       raw  4  method 01  stored  2
abab       raw  4  method 00  stored  4
a          raw  1  method 00  stored  1
aaaaaaaa   raw  8  method 01  stored  2
```

`aaaa` (four bytes, stored in two) uses method 1; `aabb` and `aaab` and `abab`, whose coding would be four, four and eight bytes, use method 0. So the rule is consistent with "**use the coding only if it is strictly smaller than the raw data**": equal size (`aabb`, `aaab`) stays stored. I tried six inputs, and that is the evidence for the rule, no more. The fuzz test in §23.8 compares the rule with the real writer on 300 random archives; the text says what was tested and the result says it holds there.

A third kind of data appears in the archive from outside. Look at the stored bytes of its first entry:

<!-- run: python3 zpk.py out/wild.zpk -->
```text
$ python3 zpk.py out/wild.zpk
ZPK version 2, 2 entries
  readme.txt   deflate  raw  318  stored   63  mtime 1700000123
  plain.txt    stored   raw   13  stored   13  mtime 1700000456
```

Its method is 2 and the stored data is 63 bytes for 318. The first two bytes of the stored data are the clue (exercise 7 and the documentation exercise): `78 da` is the header of a **zlib** stream (RFC 1950), which wraps **deflate** (RFC 1951), the compression of gzip and PNG. Chapter 25 will meet deflate again, in firmware. Our own writer never produces method 2: I found it only because I had a file that used it, which is the normal situation, and is why a specification has to say "methods seen: 0, 1, 2; behavior of the writer that produced method 2 unknown".

An unknown compression looks different in a dump. Text that has not been compressed has a skewed byte distribution; RLE output has the pairs; deflate and encryption look like noise (a distribution close to uniform). Telling the last two apart takes more than looking: that is Chapter 25.

## 23.7 Versions, and what a reader should do

We have versions 1 and 2. A reader of this format meets three situations, and a specification should decide each: a file of a version it knows (parse it); a version *higher* than it knows (refuse, because the layout may have moved; `zpk.py` does this); a version *lower* than it knows (parse by the older rules). Format designers who skip the version byte have to infer the layout from the length, which fails on the first extension. The version byte is the cheapest field a format can have, and it is why this one could add a field without breaking old readers (they refuse the new files instead of misreading them).

## 23.8 The specification, and a parser that proves it

Everything above fits in a table. This is the **specification** (and it is the deliverable of the chapter: the rest of the chapter checks it):

| offset | size | field | encoding | notes |
|---|---|---|---|---|
| 0 | 3 | magic | `5a 50 4b` | `ZPK` |
| 3 | 1 | version | u8 | 1 or 2; others are refused |
| 4 | 2 | flags | u16 LE | 0 in version 1, 1 in version 2 (entries carry a time stamp) |
| 6 | 2 | count | u16 LE | number of entries |
| 8 | 4 | total length | u32 LE | equals the size of the file |
| 12 | 4 | checksum | u32 LE | CRC-32 of bytes 16 to the end |
| 16 | | entries | | `count` entries, one after the other, no padding, nothing after them |

Entry: name length (u8), name (bytes; 8-bit, no terminator), method (u8: 0 stored, 1 run-length, 2 deflate/zlib), **version 2 only:** time stamp (u32 LE, Unix seconds), raw length (u32 **BE**), stored length (u32 **BE**), CRC-32 of the raw data (u32 LE), the stored bytes.

`zpk.py` is this table as code: a **strict parser** (it refuses anything the table does not allow: a wrong magic, an unknown version, flags that do not match the version, a total length different from the file's, a bad checksum, a length that runs past the end, bytes left over after the last entry) and a **builder** that writes the archives the specification describes.

<!-- listing: zpk.py:44-94 -->
```python
def parse(blob):
    """-> (version, [dict(name, method, mtime, raw_len, stored_len, data)])"""
    if len(blob) < 16:
        raise ZpkError("shorter than the 16-byte header")
    if blob[:3] != b"ZPK":
        raise ZpkError("bad magic")
    version = blob[3]
    flags, count, total, crc = struct.unpack_from("<HHII", blob, 4)
    if version not in (1, 2):
        raise ZpkError(f"unknown version {version}")
    if flags != (1 if version == 2 else 0):
        raise ZpkError(f"flags {flags:#x} do not fit version {version}")
    if total != len(blob):
        raise ZpkError(f"total length says {total}, file has {len(blob)}")
    if zlib.crc32(blob[16:]) != crc:
        raise ZpkError("file checksum mismatch")
    pos, entries = 16, []
    for _ in range(count):
        if pos >= total:
            raise ZpkError("entry table runs past the end")
        nl = blob[pos]
        name = blob[pos + 1:pos + 1 + nl]
        pos += 1 + nl
        method = blob[pos]
        pos += 1
        mtime = None
        if version == 2:
            (mtime,) = struct.unpack_from("<I", blob, pos)
            pos += 4
        raw_len, stored_len = struct.unpack_from(">II", blob, pos)
        (ecrc,) = struct.unpack_from("<I", blob, pos + 8)
        pos += 12
        stored = blob[pos:pos + stored_len]
        if len(stored) != stored_len:
            raise ZpkError("stored data runs past the end")
        pos += stored_len
        if method == 0:
            data = stored
        elif method == 1:
            data = rle_unpack(stored)
        elif method == 2:
            data = zlib.decompress(stored)
        else:
            raise ZpkError(f"unknown method {method}")
        if len(data) != raw_len or zlib.crc32(data) != ecrc:
            raise ZpkError(f"entry {name!r}: length or checksum mismatch")
        entries.append(dict(name=name.decode("latin-1"), method=method, mtime=mtime, raw_len=raw_len,
                            stored_len=stored_len, data=data))
    if pos != total:
        raise ZpkError("bytes left over after the last entry")
    return version, entries
```

A table that nobody has run is a hypothesis. Here is the test, `fuzz_zpk.py`: 300 random sets of files (empty files, text, runs, noise, a run longer than 255 bytes), each packed by the real, stripped `zpkw` in version 1 or 2, then by `zpk.build`; the bytes must be *identical*; `zpk.parse` must give the files back; then every single-bit change to one real archive must be **rejected**.

<!-- run: python3 fuzz_zpk.py -->
```text
$ python3 fuzz_zpk.py
pass  300 random archives: zpk.build gives the same bytes as the real writer
pass  300 random archives: zpk.parse gives the files back
pass  every single-bit change to a 227-byte archive is rejected (454 changes)
pass  the archive from the wild parses (method 2 = zlib)
```

Identical on all 300 is a strong result: it says the table is not just consistent with the sample files but *predicts the writer's output byte for byte*, including the RLE rule and the two endiannesses. The bit-flip result shows the format has no unchecked byte; it says nothing about the format's *design* (a checksum is not a signature: someone who edits the archive recomputes it). What the test cannot see are rules that no input exercised: an archive with more than 65,535 entries or a stored length above 4 GB (the fields are too small: what the real writer does there I did not test).

## 23.9 The answer key

Now read `samples/zpkw.c`. The header comment is the specification the writer was built from; yours should agree with it, and it does, except in two places I want you to notice. First, **where does the time stamp come from?** The program reads `ZPK_MTIME`, which no sample file shows: our table says only "a u32". Second, the flag bit. In the source, flags is *written* as 1 for version 2 and never *read*, because the program does not read archives; so the specification's "flags must match the version" is a choice of my parser (it is stricter than the writer), and I should say so in the document. This is the usual outcome: the specification you recover is *the writer's behavior*, plus rules you chose for the reader.

There is one more thing the code settles and the files cannot: the order of operations. The header's checksum is computed *last*, from bytes 16 to the end, because the field is not part of its own input (the source does the same: it fills in the total length, then the checksum). `crcfind.py` found the same range from the file alone, which is the agreement you want between two independent kinds of evidence.

## 23.10 Real formats and what is different

Real formats are specified in documents; where there is one, read it first, and use experiments to find where the producer departs from it. The ELF specification, the PE/COFF specification and the PNG specification are the working examples: each has a magic, a versioned header, tables of offsets and lengths, and checksums or not. The things that make real work harder than this chapter: **alignment and padding** (fields start at multiples of 4 or 8, with unspecified bytes between), **offsets instead of sequences** (a header holds the position of a table elsewhere in the file: follow them, and check that they stay inside the file), **variable-length integers** (§23.12), **bit fields** (several flags in one byte: look at which bits ever change), **compound formats** (a container with an inner format, as here with zlib), and **encryption or obfuscation** (§25). The habit does not change: observe, vary, hypothesize, verify with a parser.

Where I could not run something: the real formats named here I did not re-parse in this chapter (ELF is Chapter 14, and PE Chapter 15); their field names and widths are from their specifications, not from experiments here.

## 23.11 Guided exercises

Each has a solution in `book_002/exercises/solutions/ch23/` (an answer file with the evidence commands) and is re-derived by `check_ch23.py`.

1. **Four unknown files.** In `out/demo/unknown/`: which are ZPK, which gzip, which ELF, which are neither? For each give the bytes that told you. If one is a ZPK, what is its version?
2. **By hand.** Using only `xxd out/demo/one.zpk`, decode the *second* entry (`tiny.txt`): its name length, method, raw and stored length, and its checksum bytes. Then verify the checksum with `python3 -c 'import zlib; print(hex(zlib.crc32(b"hi\n")))'`. Mind the endianness of each field.
3. **What the checksums cover.** Change one byte of the *stored data* of `tiny.zpk` in a copy. What does `zpk.py` say? Now recompute only the entry's CRC-32 in the copy (leave the header's): what does it say now? What does that tell you about the order in which a reader should check?
4. **The RLE rule.** Find what the writer does with a run of 256 identical bytes, and with 255. Where does the second pair begin? Write the rule in one sentence.
5. **Where does the time stamp come from?** Using `out/zpkw` only (no source), find out how to make the four time bytes change, and show the change in `xxd`.
6. **A constant in the binary.** Find the CRC-32 polynomial in the *stripped* `zpkw` (`objdump -d`): at what address, and in what kind of function (describe the loop around it)? Then find the magic: `strings -n 5` does not show `ZPK` (why not?); find it with a shorter minimum length, and say what that tells you about searching a binary for a magic number.
7. **Deflate.** Extract the first entry of `out/wild.zpk` with `zpk.py -x` and read the original text. How much smaller is it stored, and what do the first two stored bytes say about the compression level (look up the `FLEVEL` bits of RFC 1950 in the documentation exercise below)?

## 23.12 Independent challenge: a format with no producer

`out/mystery1.qsb` and `out/mystery2.qsb` are files of a format called QSB. You have **no program** that writes or reads it; `samples/mkmystery.py` is the answer key (do not read it). Using only the files:

1. Identify the magic, the version and the end of the file (does the last few bytes look like a **trailer**: a tag, a length, a checksum?).
2. Recover the structure of the body. (Hints, which are observations, not answers: the first file has the string `sensor-7` in the clear and `de ad be ef`; the second is smaller and has a number that appears in several consecutive items: ask how a *number* is stored when it can be 0, 127, 128 or 16384.)
3. Find the checksum with `crcfind.py` (it tries Adler-32 too): which bytes does it cover, and what order?
4. Write the specification as a table, and a **parser** (any language) that prints the structure of both files as an indented tree, refuses any file that is not QSB version 3, and rejects every single-bit change.
5. List what you could *not* determine from two files (for example: whether tag 6 exists; how strings are validated; whether a list may be nested more than 255 levels).

Compare your parser's output with `exercises/solutions/ch23/challenge-expected-1.txt`.

## 23.13 Documentation exercise

1. RFC 1950 (ZLIB Compressed Data Format) defines the two bytes that open a zlib stream, `CMF` and `FLG`, and a four-byte trailer. Find what the compression-level bits of `FLG` say, and how the second byte of the stored data of `wild.zpk` tells you the level. Then confirm by compressing the same text at levels 1, 6 and 9 with `python3 -c 'import zlib; ...'` and printing the first two bytes. (I did not fetch the RFC while writing this chapter; the answers file says what the experiment shows, and the RFC is where you check the names.)
2. RFC 1952 (the gzip format) says what a gzip file starts with. Check that against `out/demo/unknown/c.bin` (`1f 8b 08 00 ...`), and find what `gzip -n` does to the header that the plain command would change (the name and the time stamp) and why that matters for a test that compares bytes.
3. In `man 1 file` find the option that prints a MIME type (`--mime-type`) and the one that drops the file name from the output (`-b`). Run each on `a.bin`, and on `c.bin` for comparison.

## 23.14 Investigation report (template)

A short report beats a memory. For each format: **name, the files and tools you had, magic and version, the field table (offset, size, encoding, meaning, how you know, confidence), checksums (algorithm, range, byte order), compression, what you could not determine, and how the parser was tested.** The spec in §23.8 and its tests are the model; yours for QSB should have the same parts.

## 23.15 Summary

- A file's **magic** and its length-prefixed names are the first fields to find; `file` saying `data` is information.
- **Endianness** is decided by the small-number test, field by field; mixed formats exist.
- A **total length** equals the file size; a **count** matches the entries; a **version** is the cheapest extensibility.
- A random-looking 4-byte field is a **checksum**: search for the algorithm and the range (`crcfind.py`), and look for its constant in the producer (`0xedb88320`).
- **RLE** shows as (count, byte) pairs; **deflate** as `78 da`-style headers and near-uniform bytes.
- A specification is not done until a **strict parser** and a **builder** agree with the real producer on random inputs (here, 300 of 300 byte for byte), and until it says what was **not** tested.

**Carry forward.** Chapter 24 does the same for a protocol: bytes on a connection instead of a file, with the order of messages as one more thing to recover. Chapter 25 meets formats with no spec and no producer at all (firmware), and Chapters 27 to 30 turn a specification like this into a clean-room implementation.
