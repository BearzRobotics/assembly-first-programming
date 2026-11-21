# Investigation report: the SGL logger format (Chapter 34, reference answer)

**SPOILERS: the complete answer to Project 2.** Every fact carries a tag `[Cnn]`; `check_ch34.py` re-derives each one from the sample files with its own small struct reads, and checks the reference parser against the generator's records, byte for byte. The specification itself is [`spec.md`](spec.md); the parser is [`sglparse.py`](sglparse.py).

## 1. Summary

The files are logs from a data logger: timestamped readings from numbered channels, with markers (a button pressed by the operator) and gaps (the logger stalled). There are **four versions** of one format, all starting `SGL` and Control-Z [C01]: versions 1 and 2 are flat (a header and fixed 8-byte records; version 2 adds channel names, units, a float option and a CRC), versions 3 and 4 are made of tagged chunks with variable-length records, optional zlib compression and a CRC. All integers are little endian. The hardest parts were the *units* (a reading is stored in hundredths, but the marker number and the gap length are not scaled [C03, C04]), and the *time* (a gap pushes every later record forward [C04]). Not established: the meaning of the reserved bytes and of unit codes above 5; the format's limits.

## 2. Samples and method

Eight sample files and a note from the operator (`NOTES.txt`), three held-out files whose expected output only the grader knows, and one file from a newer logger (the challenge). Tools: `xxd`, `cmp -l`, Python's `struct` and `zlib`, and the grader. No program that writes or reads the format was available: the method is to compare files that differ in one known way (the same recording written two ways: `greenhouse_v2` and `greenhouse_v2f`; the same test with and without compression: `lab_v3` and `lab_v3z`; a good file and a damaged copy of it) and to use the operator's facts (first and last reading, the marker's number, the stall's length) as anchors.

## 3. How each fact was found

**Identification.** The first four bytes of every file are `53 47 4c 1a`; byte 4 takes the values 1, 2 and 3 in the eight samples, and 4 in the challenge: it is a version [C01]. The two files `corrupt_v2` and `truncated_v1` carry their versions too, so they are damaged files of known formats, not other formats.

**Version 1.** `kettle_v1` is 260 bytes. Bytes 6 and 7 read as a little-endian 16-bit number give 31; if the header is 12 bytes and the rest is records of 8 bytes, 260 = 12 + 8 × 31: the header holds a count, the records are 8 bytes, and `pump_v1` (340 = 12 + 8 × 41) agrees [C02]. Inside a record: the operator says the first reading was 21.50 and the last 98.35; the first record's last four bytes read as 2150 and the last sample's as 9835: a signed 32-bit little-endian integer in **hundredths** [C03]. The two bytes before are a channel and a kind; the first two are a small number that is 0 in the first record and 1000 for most others, a **delta in milliseconds** (the kettle was read every second). The base time at offset 8 is 1700000000, seconds since the Unix epoch [C05]. A record with kind 1 and value 7 is the "lid opened" button: the value is not scaled; a record with kind 2 and value 5000 in the pump file is the 5-second stall, with a delta of 0, and the records after it are 5 s later than they would be without it [C04]. `truncated_v1` is 212 bytes but says 31 records: the disk filled up [C06].

**Version 2.** Offset 6 is the number of channels (3 in the greenhouse files), offset 7 is always 0, the base is at 8, and the *count moved* from a 16-bit field at 6 to a 32-bit field at 12 [C07]. After the 16-byte header comes a table of (length, name, unit) triples, three entries (`temp` 1, `humidity` 2, `light` 5), and the records start at offset 39; the file ends with four extra bytes [C08]. Comparing `greenhouse_v2` with `greenhouse_v2f`: the flags byte is 1 instead of 0 and every value's four bytes changed, while the first three fields did not: the value is an IEEE float equal to the integer divided by 100 [C09]. The four trailing bytes are a CRC-32: `zlib.crc32` of everything before them reproduces them [C10]. `corrupt_v2` differs from `greenhouse_v2` in exactly one bit, at offset 100, and its CRC fails [C11].

**Version 3.** After six bytes the file is a sequence of (4-letter tag, 32-bit length, body): the chunk walk reaches the end of the file exactly. `lab_v3` has META, CHAN, NOTE, DATA, CRCS; `lab_v3z` has an XTRA chunk instead of a note: nothing depends on a chunk it does not know [C12]. META holds the base time in **milliseconds** (a 64-bit number), the record count (51) and a zero; CHAN lists names, units and a scale byte: 2 for the temperature and 3 for the pressure, whose raw values are 101320 for 101.32 kPa: the scale is the number of decimals [C13]. DATA is a stream of **LEB128 varints**: four per record (delta, channel, kind, value); the value is zigzag-coded because the temperature starts at -3.25, i.e. -325, i.e. 649 (bytes `89 05`); the 40-second delay is the three bytes `c0 b8 02` [C14]. The flag bit in the header says that DATA is compressed: the body starts `78 9c`, the zlib header, passes RFC 1950's divisibility check, ends with the Adler-32 of its content, and expands to exactly the DATA of the uncompressed file [C15]. CRCS is the last chunk; it covers everything before its own tag, and flipping one bit anywhere earlier is detected [C16].

**Parser and grader.** The parser reproduces the generator's records for every file (the generator was written by the author, so this is a check of the parser, not of the reader's inference), and gives status 3 with a message for both damaged files [C17]. The grader accepts it on all 11 files, plus the challenge [C18]. To show that the grader can fail: a parser that ignores the scale byte fails exactly the version-3 files that have a channel whose scale is not 2; one that ignores gaps fails exactly the files that contain one [C19]. The expected hashes are those of the generator's output [C21].

## 4. The specification

[`spec.md`](spec.md): conventions, identification, one table per version, records, checks a reader must make, differences, unknowns.

## 5. The challenge file

`future_v4.sgl` is version 3's structure with the version byte 4 and two changes: a TICK chunk before DATA whose 32-bit value is 250 (the delta unit is 250 microseconds, not 1000), and kind-0 readings that are the difference from the previous reading of the same channel. A parser that ignores either one fails the grader's challenge check [C20].

## 6. Limits

The three held-out files contain a channel of scale 0, two NOTE chunks, floats for markers: a parser that matched only the eight samples can still fail them. Not tested: files larger than 64 KiB, more than 255 channels, a CRC chunk that is not last, an unknown version. The meaning of unit codes 0 to 5 comes from the operator's note and the channel names, not from the format.
