# Chapter 3, documentation exercise

1. `man 5 elf`: `EI_CLASS` is the **fifth byte** (index 4): `ELFCLASS32` (1) is 32-bit and `ELFCLASS64` (2) is 64-bit. `EI_DATA` is the
   sixth byte (index 5): `ELFDATA2LSB` (1) is two's complement little-endian, `ELFDATA2MSB` (2) big-endian. The `xxd` dump of
   `notes.txt` starts `7f45 4c46 0201 01`: class `02` = 64-bit, data `01` = little-endian, version `01`.
2. `/usr/include/elf.h`: `EM_RISCV` is 243 and `DF_1_PIE` is `0x08000000`. `readelf -h out/tiny_riscv` prints `Machine: RISC-V`; `readelf -d
   out/hello_pie` prints `Flags: NOW PIE` for the `FLAGS_1` tag (`0x6ffffffb`).
3. Microsoft's PE format document: the subsystem for an EFI application is **10** (`IMAGE_SUBSYSTEM_EFI_APPLICATION`), the DLL
   flag is **`0x2000`** (`IMAGE_FILE_DLL`) in the file header's Characteristics. `identify.py out/hello.exe` prints `subsystem: Windows console`, which is value 3
   (`IMAGE_SUBSYSTEM_WINDOWS_CUI`), and the DLL flag is clear, so the tool says `executable`.
