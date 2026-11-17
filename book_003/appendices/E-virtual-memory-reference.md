# Appendix E — Virtual Memory Reference

Address translation on x86-64, the `mmap` family and its flags, the `/proc` views of an address space, and what a page fault is. Official sources: *Intel SDM*, Volume 3, chapter 4 "Paging" ([intel-sdm.pdf](../../reference/manuals/vendor/intel-sdm.pdf)); `man 2 mmap`, `man 2 mprotect`, `man 5 proc` (`/proc/PID/maps`, `pagemap`). The numbers in the constants blocks come from this machine's headers (`samples/hdrconst.py`); the address arithmetic is done by `samples/vaddr.py` and is the arithmetic of the SDM's figures. The teaching chapter is [Chapter 6](../chapters/06-virtual-memory/README.md); allocators built on top are [Chapter 7](../chapters/07-memory-allocators/README.md), and the loader's mappings are [Chapter 8](../chapters/08-executable-loading/README.md).

<!-- diagrams: 1 -->

## E.1 Four-level translation (4 KiB pages)

```text
 63        48 47      39 38      30 29      21 20      12 11         0
 +-----------+----------+----------+----------+----------+------------+
 | sign ext. |  PML4 i  |  PDPT i  |   PD i   |   PT i   | page offset|   a canonical 48-bit address
 +-----------+----------+----------+----------+----------+------------+   bits 63..48 copy bit 47
                 │          │          │          │
   CR3 ─▶ PML4 ──┘   ──▶ PDPT ──┘ ──▶ PD ──┘  ──▶ PT ──┘ ──▶ 4 KiB frame
   each table = 512 entries x 8 bytes = 4096 bytes; 9 index bits per level
   a PD entry with PS=1 maps 2 MiB directly; a PDPT entry with PS=1 maps 1 GiB
```

<!-- run: sh -c 'python3 -I samples/vaddr.py 0x00007fff12345678; python3 -I samples/vaddr.py 0xffffffff80001234 | tail -3' -->
```text
address 0x00007fff12345678
  PML4 index 255 (bits 47..39)
  PDPT index 508 (bits 38..30)
  PD   index 145 (bits 29..21)
  PT   index 325 (bits 20..12)
  page offset 0x678 (bits 11..0)
  canonical: yes
  PT   index   1 (bits 20..12)
  page offset 0x234 (bits 11..0)
  canonical: yes
```

The canonical halves: user addresses `0 .. 0x00007fffffffffff`, kernel addresses `0xffff800000000000 ..`; anything between faults with a general-protection error, not a page fault. With 5-level paging (LA57) the sequence gains one more 9-bit index (bits 56..48).

## E.2 The mapping calls

| Call | Does |
|---|---|
| `mmap(addr, len, prot, flags, fd, off)` | create a mapping; `MAP_ANONYMOUS` has no file; the kernel allocates frames lazily, on first touch |
| `munmap`, `mprotect`, `madvise` | remove, change permissions, advise |
| `mremap` | grow/move; `brk` moves the old-style heap end |
| `memfd_create` + `mmap(MAP_SHARED)` | shared memory between processes ([Chapter 14](../chapters/14-interprocess-communication/README.md)) |

<!-- run: python3 -I samples/hdrconst.py -x sys/mman.h PROT_READ PROT_WRITE PROT_EXEC MAP_SHARED MAP_PRIVATE MAP_FIXED MAP_ANONYMOUS MAP_NORESERVE MAP_FIXED_NOREPLACE -->
```text
PROT_READ 0x1
PROT_WRITE 0x2
PROT_EXEC 0x4
MAP_SHARED 0x1
MAP_PRIVATE 0x2
MAP_FIXED 0x10
MAP_ANONYMOUS 0x20
MAP_NORESERVE 0x4000
MAP_FIXED_NOREPLACE 0x100000
```

`MAP_FIXED` silently replaces what was there; `MAP_FIXED_NOREPLACE` fails with `EEXIST` instead (the loader of Chapter 8 uses it). Page size: `getconf PAGESIZE` prints `4096` here, and `std.heap.pageSize()` is the Zig way; never hard-code it in portable code.

<!-- run: getconf PAGESIZE -->
```text
4096
```

## E.3 Reading the map

`/proc/PID/maps` has one line per mapping: `start-end perms offset dev inode pathname`. The parser below checks the claim on the process itself (every line matches that shape; every start and end is page-aligned):

<!-- run: python3 -I samples/mapsfmt.py -->
```text
every line matches: start-end perms offset dev inode [pathname]: True
page-aligned start and end on every line: True
```

The `perms` field is `r`/`-`, `w`/`-`, `x`/`-` and then `p` (private, copy-on-write) or `s` (shared). `/proc/PID/pagemap` gives one 64-bit word per page (bit 63 present, bit 62 swapped, bits 0–54 the frame number); per `man 5 proc` an unprivileged reader sees the frame number as zero (not re-run here). Both are demonstrated in [Chapter 6](../chapters/06-virtual-memory/README.md).

## E.4 Faults

A page fault is raised when the translation fails or the access is not permitted: error code bits (SDM Vol. 3, section 6.15) P (0 = not present), W/R (write), U/S (user), RSVD, I/D (instruction fetch). The CPU stores the faulting address in `CR2`; the kernel either fixes it (demand paging, copy-on-write) or delivers `SIGSEGV`/`SIGBUS` to the process. In a kernel of your own it is vector 14 ([Chapter 18](../chapters/18-interrupts-and-exceptions/README.md)). The page-fault error-code bit layout is *from the manual, not re-run here*; the chapter's QEMU kernel decodes it for real.
