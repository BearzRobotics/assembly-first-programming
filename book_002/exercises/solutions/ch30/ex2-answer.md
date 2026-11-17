# Chapter 30, exercise 2: classify the differences between the original and version 1

Reduced with `ddmin.py` where that makes sense (`printf ... | python3 ddmin.py [--argv=-r]`).

| difference | smallest input | kind | rule of version 2 | note |
|---|---|---|---|---|
| a carriage return | `\r` (one byte) | specification gap | R8 | the original removes one trailing `\r`; version 1 keeps it and prints it |
| a NUL byte | `\x00` (one byte) | specification gap, and a quirk | R9 | the original ends the line at the NUL; replicate (deviations D2) |
| a 4096-byte line | a line of exactly 4096 bytes | specification error | R7 | version 1's "longer than 4096" should be "4096 or more"; the limit is checked before the CR is removed (D4) |
| `é` in a table | (the minimiser slides to the byte `\xa9`: a different failure) | specification error, and an implementation bug | R12 | the original counts bytes, version 1 counts characters (D3); version 1 also dies on invalid UTF-8 |
| an empty cell with `-r` | `1`, an empty cell, `22` (3 lines) | specification error | R16 | "all cells are whole numbers" is false: empty and missing cells are ignored |
| a directory as FILE | `dir` | specification gap | R5 | the original reads it as empty input; version 1 reports "Is a directory" (status 1) |
| `-rH` | the argument `-rH` | specification gap | R1 | the original follows `getopt`: bundled options; version 1 reads each word separately |
| a second file argument | two file names | specification gap | R2 | the original says "too many arguments" (status 2); version 1 uses the last one |

The kinds: *gap* (the specification is silent, so the implementer chose something reasonable), *error* (the specification says something false and the
implementation followed it), *bug* (the implementation misbehaves on input the specification covers or must cover: crashes), *quirk* (an oddity
of the original: replicate or deviate, and log it).
