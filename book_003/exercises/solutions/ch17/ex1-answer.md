# Exercise 1 — the layout, from the image

```
$ xxd -s 33280 -l 4 out/disk.img          # LBA 65 * 512 = 33280
00008200: 7f45 4c46                       .ELF
$ xxd -s 131584 -l 14 out/disk.img        # LBA 257 * 512 = 131584: the last sector
00020200: 7363 656e 6172 696f 3d68 656c 6c6f  scenario=hello
$ ls -l out/disk.img                      # 258 sectors * 512 = 132096
```

The loader starts at byte `0x1000` of its 64-sector area, so at image offset `512 + 0x1000 = 4608` (LBA 9):
`entry.bin` is 294 bytes, and `mkdisk.py` pads it to `0x1000` because the loader is *linked* at `0x8E00 = 0x7E00 + 0x1000`
(`loader/link.ld`): the loader's own addresses assume it sits exactly 4096 bytes after the first byte of the area that stage 1
loads at 0x7E00. If `entry.bin` grew past 4096 bytes, `mkdisk.py` stops with "entry.bin does not fit before the loader".
`check_ch17.py` re-derives each of these facts.
