# Chapter 15, exercise 6: two toolchains

| | `pedemo.exe` (MinGW, DWARF) | `pedemo_cv.exe` (Clang + lld, CodeView) |
|---|---|---|
| debug directory (directory 6) | **none** | one entry, type `CODEVIEW` (2), pointing at `pedemo_cv.pdb`, age 1 |
| DWARF sections | yes (`.debug_info` and 8 more) | also yes: the C runtime's objects from MinGW still carry DWARF, only the program's own code is CodeView |
| sections | 19 | 17 |
| `.buildid` | absent | present: lld puts the **debug directory itself** and the `RSDS` record there (signature `RSDS`, a 16-byte GUID, the age, and the PDB path, which is the absolute path of the build directory) |

The GUID: `llvm-readobj --coff-debug-directory out/pedemo_cv.exe` prints `PDBGUID`, and `llvm-pdbutil dump -summary out/pedemo_cv.pdb` prints `GUID`: the same value. (The last eight bytes of lld's GUID read `LLD PDB.` in ASCII; `pedump.py`'s raw bytes, formatted as a Windows GUID with the first three groups byte-swapped, give the same text as `llvm-readobj`.) A debugger needs both the GUID and the age to match before it will use a PDB.
