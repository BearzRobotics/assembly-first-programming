# Chapter 28, exercise 6 - reading the PE headers of `hello.efi`

Commands: `objdump -p hello.efi`, `objdump -h hello.efi`, `xxd hello.efi | head`. Values for the `hello.efi` built by this chapter's Makefile.

| Question | Answer |
|---|---|
| Where is the `PE\0\0` signature? | at file offset **0x80**: the four bytes at offset 0x3C of the file (`e_lfanew`) hold that number. The file starts with `MZ` (the old DOS header, kept for history). |
| The machine? | **0x8664** (x86-64), the two bytes after the signature. |
| Is it PE32 or PE32+? | **PE32+** (`Magic 020b`): 64-bit. PE32 would be `010b`. |
| The entry point? | `AddressOfEntryPoint` is **0x1000**, a *relative* virtual address: it is added to the base where the firmware loads the image. It lies at the start of `.text`, which is at RVA 0x1000 and file offset 0x400: `efi_main` is the first (and only) function. |
| `ImageBase`? | **0x140000000**, the address the linker assumed. Our code never uses an absolute address (only `[rip + label]`), so it runs wherever the firmware loads it and the file needs no relocation table. |
| The subsystem? | **10**, "EFI application". 11 is "EFI boot service driver" and 12 is "EFI runtime driver"; the same file linked with `--subsystem 11` shows 11 and is otherwise identical. |
| The sections? | `.text` (code), `.rdata` (the read-only string), `.idata` (an empty import table that `ld` always writes). A program with variables adds `.data`; one with `.bss` adds a section that has a size in memory (`SizeOfUninitializedData`) but **no bytes in the file** (its file offset is 0): the loader supplies the zeros. `info.efi` has `.bss` of 16,680 bytes in memory and none in the file. |
| `SectionAlignment` and `FileAlignment`? | 0x1000 (4096, one page) in memory, 0x200 (512, one sector) in the file; that is why the sections start at RVAs 0x1000, 0x2000, 0x3000 but at file offsets 0x400, 0x600, 0x800. |

`check_ch28.py` reads the same numbers out of the file with Python and compares them with this table.
