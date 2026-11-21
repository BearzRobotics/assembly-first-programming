# Appendix G — PE/COFF Reference

The Portable Executable format of 64-bit Windows programs (`.exe`, `.dll`, `.sys`): the headers with offsets, the sections, the data directories, and the commands that print them. Official source: Microsoft Learn, *PE Format*, cached as [pe-format.md](../../reference/manuals/microsoft/pe-format.md) (CC BY 4.0). Constants come from `winnt.h` as shipped with mingw-w64 (it follows the Windows SDK) via `samples/peconst.sh`. The output blocks were produced from `samples/out/appdemo.exe`, built by **mingw-w64 gcc** (not by Microsoft's linker), by `samples/pedecode.py` (a decoder written for this appendix with `struct`), `llvm-readobj` and `x86_64-w64-mingw32-objdump`, and are re-checked by `make test`. Anything about what the *Windows loader* does, and anything about Microsoft-linked files, is from the documentation or from [Chapter 16](../chapters/16-pe-coff-internals/README.md)'s runs on a real Windows 11 machine; it is marked so. The Linux counterpart is [Appendix F](F-elf-reference.md).

<!-- diagrams: 1 -->

## G.1 The layout of the file

```text
 offset 0      +------------------------+
               | DOS header ("MZ")      |  64 bytes; e_lfanew (at 0x3c) = offset of "PE\0\0"
               | DOS stub               |  a 16-bit program: "cannot be run in DOS mode"
 e_lfanew      +------------------------+
               | "PE\0\0"               |  4 bytes
               | COFF file header       |  20 bytes: machine, section count, characteristics
               | Optional header (PE32+)|  240 bytes: entry point, image base, subsystem, 16 directories
               | Section table          |  40 bytes per section
 SizeOfHeaders +------------------------+  (rounded up to FileAlignment, 0x200 here)
               | .text   (code)         |  each section starts at a multiple of FileAlignment
               | .rdata  (constants)    |  in the file and of SectionAlignment (0x1000)
               | .data .bss .pdata ...  |  in memory
               | .idata  (imports)      |
               | .reloc  (base relocs)  |
               +------------------------+
```

Addresses inside the file are **RVAs** (relative virtual addresses: offsets from the image base once loaded), not file offsets. To read something at an RVA from the file, find the section that contains it and compute `file offset = RVA - VirtualAddress + PointerToRawData` (the one exception: the certificate table of the Security directory is a *file offset*).

## G.2 The headers, decoded by hand

<!-- run: python3 -I samples/pedecode.py samples/out/appdemo.exe | head -22 -->
```text
DOS header: e_magic b'MZ'  e_lfanew (offset 0x3c) = 0x80
signature at 0x80 b'PE\x00\x00'
COFF header size 20 at 0x84 : Machine 0x8664 NumberOfSections 18
  SizeOfOptionalHeader 240 Characteristics 0x26
optional header at 0x98 magic 0x20b (PE32+)
  AddressOfEntryPoint  at + 16 = 0x1420
  ImageBase            at + 24 = 0x140000000
  SectionAlignment     at + 32 = 0x1000
  FileAlignment        at + 36 = 0x200
  SizeOfImage          at + 56 = 0x42000
  SizeOfHeaders        at + 60 = 0x600
  Subsystem            at + 68 = 0x3
  DllCharacteristics   at + 70 = 0x160
  SizeOfStackReserve   at + 72 = 0x200000
  NumberOfRvaAndSizes  at +108 = 0x10
data directories (RVA, size) start at +112; present ones:
  [ 1] Import      rva   0xe000 size   0x6d0
  [ 3] Exception   rva   0xb000 size   0x4d4
  [ 5] BaseReloc   rva  0x10000 size    0x7c
  [ 9] TLS         rva   0xa140 size    0x28
  [12] IAT         rva   0xe1c8 size   0x188
section table at 0x188 (40 bytes per section); VA = VirtualAddress, Raw = PointerToRawData/SizeOfRawData:
```

| Structure | Where | Size | Fields (offset within the structure) |
|---|---|---|---|
| DOS header | 0 | 64 | `e_magic` `MZ` (0); `e_lfanew` (0x3c) |
| COFF header | `e_lfanew` + 4 | 20 | `Machine` (0, 2 bytes); `NumberOfSections` (2); `TimeDateStamp` (4); `PointerToSymbolTable` (8); `NumberOfSymbols` (12); `SizeOfOptionalHeader` (16); `Characteristics` (18) |
| Optional header (PE32+, magic `0x20b`) | + 24 | 240 | `Magic` (0); `AddressOfEntryPoint` (16, an RVA); `ImageBase` (24, 8 bytes); `SectionAlignment` (32); `FileAlignment` (36); `SizeOfImage` (56); `SizeOfHeaders` (60); `CheckSum` (64); `Subsystem` (68); `DllCharacteristics` (70); stack and heap reserve/commit (72 to 104); `NumberOfRvaAndSizes` (108); the **data directories** (112, 16 entries of RVA and size, 8 bytes each) |
| Section header | after the optional header | 40 | `Name` (0, 8 bytes); `VirtualSize` (8); `VirtualAddress` (12); `SizeOfRawData` (16); `PointerToRawData` (20); `Characteristics` (36) |

The 32-bit format (PE32, magic `0x10b`) has a 224-byte optional header with a 4-byte `ImageBase` and a `BaseOfData` field: always read the magic before trusting any offset. Machine, file characteristics, subsystem and DLL characteristics values:

<!-- run: samples/peconst.sh 'IMAGE_FILE_MACHINE_(I386|AMD64|ARM64|ARMNT)|IMAGE_FILE_(EXECUTABLE_IMAGE|LARGE_ADDRESS_AWARE|DLL|RELOCS_STRIPPED)|IMAGE_SUBSYSTEM_(NATIVE|WINDOWS_GUI|WINDOWS_CUI|EFI_APPLICATION)|IMAGE_DLLCHARACTERISTICS_(HIGH_ENTROPY_VA|DYNAMIC_BASE|NX_COMPAT|NO_SEH|GUARD_CF)' -->
```text
IMAGE_FILE_RELOCS_STRIPPED                   0x0001
IMAGE_FILE_EXECUTABLE_IMAGE                  0x0002
IMAGE_FILE_LARGE_ADDRESS_AWARE               0x0020
IMAGE_FILE_DLL                               0x2000
IMAGE_FILE_MACHINE_I386                      0x014c
IMAGE_FILE_MACHINE_ARMNT                     0x01c4
IMAGE_FILE_MACHINE_ARM64                     0xaa64
IMAGE_FILE_MACHINE_AMD64                     0x8664
IMAGE_SUBSYSTEM_NATIVE                       1
IMAGE_SUBSYSTEM_WINDOWS_GUI                  2
IMAGE_SUBSYSTEM_WINDOWS_CUI                  3
IMAGE_SUBSYSTEM_EFI_APPLICATION              10
IMAGE_DLLCHARACTERISTICS_HIGH_ENTROPY_VA     0x0020
IMAGE_DLLCHARACTERISTICS_DYNAMIC_BASE        0x0040
IMAGE_DLLCHARACTERISTICS_NX_COMPAT           0x0100
IMAGE_DLLCHARACTERISTICS_NO_SEH              0x0400
IMAGE_DLLCHARACTERISTICS_GUARD_CF            0x4000
```

Read the sample with them: `Characteristics 0x26` is `EXECUTABLE_IMAGE | LARGE_ADDRESS_AWARE | (0x4, line numbers stripped)`; `Subsystem 3` is a console program; `DllCharacteristics 0x160` is `HIGH_ENTROPY_VA | DYNAMIC_BASE | NX_COMPAT`. `DYNAMIC_BASE` means the loader may relocate the image (ASLR) and needs the `.reloc` section to do so.

## G.3 Sections

<!-- run: python3 -I samples/pedecode.py samples/out/appdemo.exe | sed -n '/^section table/,$p' | head -11 -->
```text
section table at 0x188 (40 bytes per section); VA = VirtualAddress, Raw = PointerToRawData/SizeOfRawData:
  .text    VA   0x1000 VirtualSize   0x7870 Raw    0x600/ 0x7a00 0x60000020
  .data    VA   0x9000 VirtualSize    0x100 Raw   0x8000/  0x200 0xc0000040
  .rdata   VA   0xa000 VirtualSize    0xfa8 Raw   0x8200/ 0x1000 0x40000040
  .pdata   VA   0xb000 VirtualSize    0x4d4 Raw   0x9200/  0x600 0x40000040
  .xdata   VA   0xc000 VirtualSize    0x520 Raw   0x9800/  0x600 0x40000040
  .bss     VA   0xd000 VirtualSize    0xb80 Raw      0x0/    0x0 0xc0000080
  .idata   VA   0xe000 VirtualSize    0x6d0 Raw   0x9e00/  0x800 0x40000040
  .tls     VA   0xf000 VirtualSize     0x10 Raw   0xa600/  0x200 0xc0000040
  .reloc   VA  0x10000 VirtualSize     0x7c Raw   0xa800/  0x200 0x42000040
  /4       VA  0x11000 VirtualSize    0x6d0 Raw   0xaa00/  0x800 0x42000040
```

Section flags: `0x20` code, `0x40` initialized data, `0x80` uninitialized data, `0x20000000` executable, `0x40000000` readable, `0x80000000` writable, `0x02000000` discardable:

<!-- run: samples/peconst.sh 'IMAGE_SCN_(CNT_CODE|CNT_INITIALIZED_DATA|CNT_UNINITIALIZED_DATA|MEM_DISCARDABLE|MEM_EXECUTE|MEM_READ|MEM_WRITE)' -->
```text
IMAGE_SCN_CNT_CODE                           0x00000020
IMAGE_SCN_CNT_INITIALIZED_DATA               0x00000040
IMAGE_SCN_CNT_UNINITIALIZED_DATA             0x00000080
IMAGE_SCN_MEM_DISCARDABLE                    0x02000000
IMAGE_SCN_MEM_EXECUTE                        0x20000000
IMAGE_SCN_MEM_READ                           0x40000000
IMAGE_SCN_MEM_WRITE                          0x80000000
```

Reading it: `.text` is `0x60000020` (code, executable, readable); `.rdata` is read-only data; `.data` is writable; `.bss` has `SizeOfRawData 0` (zero-filled in memory, nothing in the file); `.pdata` and `.xdata` hold the unwind information that 64-bit Windows requires for every function that is not a leaf. A name like `/4` is not a name: it is an offset into the COFF string table, used when a section name is longer than eight characters (these are the compiler's DWARF debug sections, which this toolchain left in the file; Microsoft's toolchain keeps debug information in a separate `.pdb`).

| Section | Holds |
|---|---|
| `.text` | code |
| `.rdata` | read-only data: strings, import lookup tables, debug directory, exception-handler tables |
| `.data`, `.bss` | initialized and zero-initialized writable data |
| `.idata` | the import directory (Microsoft's linker folds it into `.rdata`) |
| `.edata` | the export directory (DLLs) |
| `.pdata`, `.xdata` | the function table (12-byte entries: begin RVA, end RVA, unwind info RVA) and the unwind data it points to |
| `.reloc` | base relocations |
| `.rsrc` | resources: icons, dialogs, string tables, the version information |
| `.tls` | thread-local storage template and callbacks |

## G.4 The data directories

Sixteen (RVA, size) pairs at offset 112 of the optional header, indexed by these constants; an unused entry is all zero. The sample uses five:

<!-- run: samples/peconst.sh 'IMAGE_DIRECTORY_ENTRY_[A-Z_]+' -->
```text
IMAGE_DIRECTORY_ENTRY_EXPORT                 0
IMAGE_DIRECTORY_ENTRY_IMPORT                 1
IMAGE_DIRECTORY_ENTRY_RESOURCE               2
IMAGE_DIRECTORY_ENTRY_EXCEPTION              3
IMAGE_DIRECTORY_ENTRY_SECURITY               4
IMAGE_DIRECTORY_ENTRY_BASERELOC              5
IMAGE_DIRECTORY_ENTRY_DEBUG                  6
IMAGE_DIRECTORY_ENTRY_ARCHITECTURE           7
IMAGE_DIRECTORY_ENTRY_GLOBALPTR              8
IMAGE_DIRECTORY_ENTRY_TLS                    9
IMAGE_DIRECTORY_ENTRY_LOAD_CONFIG            10
IMAGE_DIRECTORY_ENTRY_BOUND_IMPORT           11
IMAGE_DIRECTORY_ENTRY_IAT                    12
IMAGE_DIRECTORY_ENTRY_DELAY_IMPORT           13
IMAGE_DIRECTORY_ENTRY_COM_DESCRIPTOR         14
```

<!-- run: python3 -I samples/pedecode.py samples/out/appdemo.exe | sed -n '/^data directories/,/^section table/p' | grep -v '^section' -->
```text
data directories (RVA, size) start at +112; present ones:
  [ 1] Import      rva   0xe000 size   0x6d0
  [ 3] Exception   rva   0xb000 size   0x4d4
  [ 5] BaseReloc   rva  0x10000 size    0x7c
  [ 9] TLS         rva   0xa140 size    0x28
  [12] IAT         rva   0xe1c8 size   0x188
```

| Index | Directory | What it is |
|---|---|---|
| 0 | Export | functions and data this module offers: names, ordinals, **forwarders** (an export that is really another DLL's function) |
| 1 | Import | the DLLs it needs and, per DLL, the functions: an import name table and the **import address table** (IAT) the loader fills in |
| 2 | Resource | a tree: type, then name or id, then language, then the data |
| 3 | Exception | the `.pdata` function table |
| 4 | Security | the Authenticode certificate (the only one that is a *file offset*) |
| 5 | Base relocation | blocks of 16-bit entries (type in the top 4 bits, page offset in the low 12) to patch absolute addresses when the image is not at its preferred base |
| 6 | Debug | entries; the CodeView entry names the `.pdb` file and carries the GUID and age that must match it |
| 9 | TLS | thread-local data and the **TLS callbacks**, which run before the entry point |
| 10 | Load configuration | security features: SafeSEH, control-flow-guard tables |
| 11 | Bound import | pre-resolved addresses (rare today) |
| 12 | IAT | the import address table itself |
| 13 | Delay import | imports resolved on first use |
| 14 | CLR | a .NET header: present means a managed program (see [Chapter 18](../chapters/18-managed-and-vm-programs/README.md)) |

## G.5 From an RVA to the bytes

The entry point is an RVA. The sample's `.text` has `VirtualAddress` `0x1000` (`VA` in the listing) and `PointerToRawData` `0x600` (`Raw`), and `AddressOfEntryPoint` is `0x1420`, so the entry is at file offset `0x1420 - 0x1000 + 0x600 = 0xa20`. Both views, the raw file bytes and the disassembler's view at `ImageBase + RVA`, agree:

<!-- run: xxd -s 0xa20 -l 8 samples/out/appdemo.exe; x86_64-w64-mingw32-objdump -d -M intel --start-address=0x140001420 --stop-address=0x140001428 samples/out/appdemo.exe | grep -E '^ +[0-9a-f]+:' | tr -s '\t ' ' ' -->
```text
00000a20: 5548 89e5 4883 ec20                      UH..H.. 
 140001420: 55 push rbp
 140001421: 48 89 e5 mov rbp,rsp
 140001424: 48 83 ec 20 sub rsp,0x20
```

## G.6 Which command for which question

| Question | Command (all run on `appdemo.exe` here, except where noted) |
|---|---|
| Headers, sections | `llvm-readobj --file-headers --sections F`; `x86_64-w64-mingw32-objdump -x F` |
| Imported DLLs | the next block; Windows only: `dumpbin /imports F` (*Microsoft's tool: not run here*) |
| Exports | `llvm-readobj --coff-exports F`; `dumpbin /exports F` (*not run*) |
| Base relocations | `llvm-readobj --coff-basereloc F` |
| Debug directory, PDB name | `llvm-readobj --coff-debug-directory F` |
| Unwind data | `llvm-readobj --unwind F` |
| Disassemble | `x86_64-w64-mingw32-objdump -d -M intel F` or `llvm-objdump -d F` |
| Authenticode signature | PowerShell `Get-AuthenticodeSignature F` (*Windows only: run in [Chapter 16](../chapters/16-pe-coff-internals/README.md)*) |
| Quick type | `file F` |

The libraries of the sample, as `llvm-readobj` lists them:

<!-- run: llvm-readobj --coff-imports samples/out/appdemo.exe | grep -E '^\s+Name:' -->
```text
  Name: KERNEL32.dll
  Name: msvcrt.dll
```

[Chapter 16](../chapters/16-pe-coff-internals/README.md) covers the details this appendix leaves out (forwarders, the Rich header, resources, TLS callbacks) and what the Windows loader does with all of it; [Chapter 22](../chapters/22-investigating-windows-applications/README.md) uses these structures to take a program apart.
