# Chapter 8, exercise 1: reading a plan

`eload --plan zig-out/bin/hello_raw` and `readelf -lW` agree:

| segment | file bytes | address | memory | pages | permission |
|---|---|---|---|---|---|
| 0 | offset `0x0`, `0x1fc` (508) bytes | `0x400000` | `0x1fc` | `0x400000-0x401000` (one page) | `R` |
| 1 | offset `0x1fc`, `0x43` (67) bytes | `0x4011fc` | `0x43` | `0x401000-0x402000` (one page) | `R X` |

- The page holding file bytes `0x0..0x1fc` is the one at `0x400000`, permission **read-only**.
- Segment 1 starts at file offset `0x1fc` and at an address whose low twelve bits are also `0x1fc`: a page-aligned mapping of the file starts at the *page* containing the offset, i.e. file offset 0, and at the page containing the address, `0x401000`. So the kernel, which maps the file, would show file bytes `0x0..0x1fb` (the ELF header, the program headers, `.rodata`: segment 0's bytes) at `0x401000..0x4011fb` too, now executable. The loader of this chapter *copies* `p_filesz` bytes to `p_vaddr` only, so there those 508 bytes are zero (by construction: the page is fresh anonymous memory and only the 67 code bytes are written; I did not read it out of a running `eload` process). The program cannot tell the difference, because nothing refers to them; a debugger comparing memory with the file would.
- The 67 code bytes are the only bytes of the file in an executable page that the program uses.

Evidence (checked by `check_ch08.py`): the plan lines `0  R--  address 0x00400000 ... pages 0x400000-0x401000` and `1  R-X  address 0x004011fc ... pages 0x401000-0x402000`.
