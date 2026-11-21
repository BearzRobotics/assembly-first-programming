# Chapter 18, documentation exercise: the Java class file format

1. JVMS §4.1 (`ClassFile`): the first four bytes are `u4 magic` = `0xCAFEBABE`; then `u2 minor_version`, `u2 major_version`, `u2 constant_pool_count`. In `Tally.class`:
   `python3 classdump.py out/Tally.class` prints `magic cafebabe   version 69.0   constant pool: 75 entries` (the stored count is 76: it is one more than the number of entries).
2. Major version 69 is Java SE 25 (45 is JDK 1.1 and each release adds one; `file` also says `Java SE 25`).
3. JVMS §7.5, `ireturn`: opcode 172 (0xac). The bytes of `weight`'s code (`classdump.py out/Tally.class --code weight`) are `1a 9c 00 0a 05 1a 74 68 a7 00 04 1a ac`: the last byte is 0xac and `javap -c`
   shows `ireturn` at offset 12; `1a` is `iload_0`, `9c` is `ifge`, `05` is `iconst_2`, `74` is `ineg`, `68` is `imul`, `a7` is `goto`.
4. Python: `dis` documents that a `.pyc` header is 16 bytes in current versions and that the bytecode changes between versions: the header's magic `2b0e0d0a` is Python 3.14's and
   `importlib.util.MAGIC_NUMBER` returns the same.
