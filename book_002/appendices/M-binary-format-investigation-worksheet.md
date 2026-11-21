# Appendix M — Binary Format Investigation Worksheet

A worksheet for working out an undocumented file format from samples: an inventory, a first look, a field-by-field structure map with the evidence for each row, the relationships between fields (counts, offsets, lengths, checksums), your experiments, and the state of the parser you write. [Chapter 24](../chapters/24-reverse-engineering-binary-file-formats/README.md) works through a complete example (a format with two versions, mixed byte order and a checksum), and its method is: *observe, hypothesize, change one thing, look again, write the parser, and test it on files you did not use to derive it.* The status marks **O**, **I** and **A** keep what you saw apart from what you guessed, which is the habit that lets you write a specification later ([Appendix P](P-behavioral-specification-template.md)).

The template below is also kept as a plain file, [templates/binary-format-investigation-worksheet.md](../templates/binary-format-investigation-worksheet.md), to copy into your own project; the two are identical (the test compares them). Fill the blanks (`____`) and delete rows you do not need; do not delete a section, write "none" instead, so that a reader can tell a section that was considered from one that was forgotten.

<!-- listing: ../../../templates/binary-format-investigation-worksheet.md -->
```text
# Binary format investigation worksheet

Case: ____________   Analyst: ____________   Started: ____-__-__   Last updated: ____-__-__
Goal (one sentence: what will the specification let someone do?):
______________________________________

Mark every claim with its status: **O** observed in a sample, **I** inferred from several
samples, **A** assumed (not yet tested).

## 1. Samples

| Id | File | Size (bytes) | SHA-256 | Where it came from | Known version or producer |
|-|-|-|-|-|-|
| S1 |  |  |  |  |  |
| S2 |  |  |  |  |  |

Never edit a sample. Work on copies; keep the hashes of the originals.

## 2. First look

- Output of `file`: ____________
- First 16 bytes (hex): ____________   Magic number or ASCII signature: ____________
- Last 16 bytes (hex): ____________   Trailer or footer? ____________
- Strings of length 6 or more (list the interesting ones): ____________
- Entropy by region (low = text or structure, high = compressed or encrypted): ____________
- Byte order guess (little or big endian) and the evidence: ____________
- Does a length field equal the file size minus something? ____________

## 3. Structure map

One row per field or region, in file order. Offsets are in bytes from the start of the file (or
of the enclosing structure: say which).

| Offset | Size | Type (u8, u16le, bytes) | Name | Meaning | Status (O/I/A) | Evidence (sample, test) |
|-|-|-|-|-|-|-|
| | | | | | | |

## 4. Relationships

- Fields that count things (number of records, number of entries): ____________
- Fields that point (offsets into the file; are they from the start, or relative?): ____________
- Fields that measure (lengths; do they include the header?): ____________
- Checksum or hash: which bytes it covers, which algorithm, where it is stored, how it was
  found: ____________
- Alignment and padding rules (records padded to 4 or 8 bytes? what value is the padding?):
  ____________

## 5. Experiments

For each change you made (to a sample, or in the program that produces or reads the format),
record what changed in the output.

| Id | What I changed | What changed in the file or in the reader's behavior | Conclusion |
|-|-|-|-|
| | | | |

## 6. Versions and variants

| Difference between versions | Where in the file | How a reader can tell them apart |
|-|-|-|
| | | |

## 7. Compression, encoding and encryption

- Is any region compressed (which algorithm, how was it identified, what do the first bytes look
  like)? ____________
- Is anything encoded (base64, hex, run-length)? ____________
- Is anything encrypted or obfuscated (what is known about the key)? ____________

## 8. Parser and round trip

- A parser written from this worksheet reads: S1 [ ] S2 [ ] others: ____________
- A writer written from this worksheet produces a file that the original program accepts: [ ]
  yes [ ] no [ ] not tested
- Byte-for-byte identical to the original after read-then-write: [ ] yes [ ] no (differences:
  ____________)
- Malformed inputs tried (truncated, wrong length, wrong checksum, unknown version) and what the
  original program does with each: ____________

## 9. Open questions

1. ____________
2. ____________

## 10. Evidence index

List every saved command output, hex dump, script and capture with its file name, so that each
row of section 3 can be traced to a file.
```
