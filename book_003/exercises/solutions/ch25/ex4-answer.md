# Exercise 4: one relocation, by hand

Source `print(7);`. In the object file the call to the runtime is `e8 00 00 00 00` at offset `0xe`, with a relocation of type `R_X86_64_PLT32` against `zc_print` and addend `-4` at offset `0xf`. The assembler cannot know where `zc_print` will be, so it leaves four zero bytes and a note for the linker.

After linking, `zc_main` is at `0x401000` and `zc_print` at `0x40101c`. The `call` instruction is at `0x40100e` and is 5 bytes long, so the next instruction is at `0x401013`; a relative call stores `target - next = 0x40101c - 0x401013 = 9`. The linked bytes are `e8 09 00 00 00`.
