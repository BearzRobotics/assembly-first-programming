# Chapter 8, exercise 3: the refusals

| file | what `mkbad.py` changed | refused by | message |
|---|---|---|---|
| `empty` | nothing: zero bytes | `head.len < @sizeOf(Ehdr)` | the file is shorter than an ELF header |
| `not-elf` | a text file | `eql(ident[0..4], "\x7fELF")` | not an ELF file |
| `32-bit` | `EI_CLASS` = 1 | `eh.ident[4] != 2` | not a 64-bit ELF file |
| `big-endian` | `EI_DATA` = 2 | `eh.ident[5] != 1` | not little-endian |
| `arm` | `e_machine` = 183 | `eh.machine != EM_X86_64` | not x86-64 |
| `object-file` | `e_type` = ET_REL | `eh.type != ET_EXEC and != ET_DYN` | neither ET_EXEC nor ET_DYN |
| `truncated` | cut at 400 bytes | `p.offset + p.filesz > file_size` | a segment reads past the end of the file |
| `low-address` | first PT_LOAD `p_vaddr` = 0x1000 | `p.vaddr < min_vaddr` | a segment would be mapped below 0x10000 |
| `unaligned` | `p_vaddr` = 0x400008 | `p.vaddr % page != p.offset % page` | file offset and address differ modulo the page size |
| `shared-page` | second segment moved to 0x4001fc | the pairwise page-overlap loop | two segments share a page |
| `entry-in-data` | `e_entry` = 0x400010 | the `in_code` scan | the entry point is not inside an executable segment |
| `no-interpreter` | the PT_INTERP string made nonexistent | `main.zig`, `open_ro(ipath)` | cannot open the interpreter (exit status 3, not 2: the file is valid) |

The thirteenth file, `ex3-mkmem.py`, writes a copy whose first segment has `p_memsz` (0x100) smaller than `p_filesz` (0x1fc). `eload` says: `refused: a segment's memory size is smaller than its file size` (`MemSmallerThanFile`, the line `if (p.memsz < p.filesz) return error.MemSmallerThanFile;`).
