# Chapter 16, exercise 5: resources (`out/pedemo.exe`)

- `python3 pedump.py out/pedemo.exe resources`: `STRING/1/1033` (136 bytes), `RCDATA/1/1033` (23 bytes), `VERSION/1/1033` (456 bytes).
- `rstrings`: string 2 is `pedemo resource string two` (block id 1 holds strings 0 to 15, of which 1 and 2 are defined).
- `RCDATA` (resource type 10, id 1): the 23 bytes are `config=alpha;mode=fast` plus a terminating zero (`pedump.py` returns the leaf's raw `data`).
- `version`: `FileVersion = 1.2.3.4` (and `CompanyName = Example Workshop`, `FileDescription = Chapter 15 demo`, `ProductName = pedemo`).
- `strings -el -t x out/pedemo.exe | grep 'Example Workshop'` finds the UTF-16 text at a file offset inside `.rsrc` (file offsets `0xa600` to `0xaa00`: `.rsrc` is at RVA `0x10000`, raw `0xa600`, raw size `0x400`). Plain `strings` does not find it: every character is followed by a zero byte.
