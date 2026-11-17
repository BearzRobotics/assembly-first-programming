# <Format name> file format, as observed

Status of this document: observed from N sample files on <date>; not an official specification.

## 1. Conventions
Byte order, integer sizes, text encoding, variable-length integers, how a checksum is computed.

## 2. Identification
Magic bytes (offset, value), how the version is stored, the versions seen.

## 3. Layout of version X   (one section per version)
| Offset | Size | Type | Name | Meaning | Evidence |
|--------|------|------|------|---------|----------|
| 0      | 4    | bytes | magic | ...    | E01      |

## 4. Records / chunks
One record or chunk; the meaning of each kind; how time, units and scale are derived.

## 5. Checksums and validity rules
What is covered, where it is stored, what a reader does on failure; other reasons to reject.

## 6. Differences between versions
A table: field, version 1, version 2, ...

## 7. Unknowns
Bytes whose meaning you did not determine, values you never saw, behaviour you did not test.

## 8. Test vectors
Three small byte strings with their decoded meaning, so that others can check a parser.
