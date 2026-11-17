# Chapter 15, exercise 4: check the relocations

`python3 ex4-reloc-check.py ../../../chapters/15-pe-coff-internals/out/widget.dll`:

    31 DIR64 relocations, 31 of them hold an address inside [0x180000000, 0x18001f000)
    the entry at RVA 0x4020 holds 0x180004000; loaded at 0x7ffa00000000 it would hold 0x7ffa00004000

`0x180004000 - 0x180000000 = 0x4000`, the RVA of the string `"anvil"`; at the new base the value is `0x7ffa00000000 + 0x4000 = 0x7ffa00004000`, i.e. the loader adds the delta `0x7ffa00000000 - 0x180000000 = 0x7ff880000000` to every one of them. The 32nd entry of the table has type 0 (`ABSOLUTE`): it pads the last block to a multiple of 4 bytes and is skipped.
