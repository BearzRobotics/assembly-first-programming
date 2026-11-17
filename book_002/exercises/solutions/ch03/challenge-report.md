# Chapter 3, independent challenge: `out/invoice.pdf`

**What is it really?** An ELF 64-bit x86-64 executable (magic `7f 45 4c 46`), statically linked, with no section header table.
It is not a PDF: no PDF magic (`%PDF`) at the start, and the name is a lie.
**Processor:** x86-64 (`e_machine` 62), little-endian.
**Packed?** Yes, with UPX: the marker `UPX!` and the packer's notice (`$Info: This file is packed with the UPX executable packer`)
are in the file, and the entropy is 7.9. `binwalk` finds the UPX copyright string.
**Original size:** `upx -d` restores a file of **816,920 bytes**; the packed file is 341,364 bytes. (The unpacked file is byte for byte the
`challenge_plain` that the Makefile built before packing it.)
**How was it built?** `.comment` of the unpacked file: `GCC: (Ubuntu 15.2.0-16ubuntu1) 15.2.0`; statically linked against glibc.
**What does it do?** `strings` on the unpacked file shows three strings that no library owns: `ledger-2026-q3`, `usage: tool KEY`
and `access granted: the quarterly totals are in /tmp/totals.csv`. My reading: a command-line tool that takes one argument, compares it with
the embedded key `ledger-2026-q3`, and prints "access granted" if it matches, otherwise the usage message. (Chapter 4 teaches how to confirm a reading like
this from the code. The source in `samples/challenge.c` is the answer key.)
**Not done:** I did not run it; the report was made from its bytes.
