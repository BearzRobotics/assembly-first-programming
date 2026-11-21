# Chapter 19, exercise 4: three views

With `symdemo.pdb` beside the file, Ghidra lists seven functions: `add`, `checksum`, `mainCRTStartup`, `to_decimal`, `ExitProcess`, `GetStdHandle`, `WriteFile`. For `out/nopdb/symdemo.exe` (the same bytes, no PDB) and `out/symdemo-nodebug.exe` it lists four: `FUN_140001000` (17 bytes: `add`), `FUN_140001020` (81: `checksum`), `entry` (159: `mainCRTStartup`), `FUN_140001130` (196: `to_decimal`).

Gone without the PDB: the names, and the three import thunks (`ExitProcess`, `GetStdHandle`, `WriteFile`) as functions. `entry` survives, under Ghidra's name for it, because `AddressOfEntryPoint` (0x1080) is in the PE header, not in the symbols. Command: `book_002/tools/ghidra.sh FILE functions`.
