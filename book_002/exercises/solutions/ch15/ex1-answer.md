# Chapter 15, exercise 1: from an RVA to the instruction (`widget_add`, RVA `0x1310`)

- Section: `.text`, `VirtualAddress` `0x1000`, `PointerToRawData` `0x600`. File offset = `0x1310 - 0x1000 + 0x600` = **`0x910`** (`python3 pedump.py out/widget.dll rva 0x1310` agrees).
- `xxd -s 0x910 -l 4 out/widget.dll` shows `8d 04 11 c3`.
- `objdump -d -M intel --start-address=0x180001310 --stop-address=0x180001314 out/widget.dll` (VA = `ImageBase 0x180000000` + RVA) shows `lea eax,[rcx+rdx*1]` (`8d 04 11`) and `ret` (`c3`): **four bytes**, `return a + b` in the Microsoft x64 convention (arguments in `ecx` and `edx`, result in `eax`).
