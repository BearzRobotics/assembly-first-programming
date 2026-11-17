# Chapter 25, exercise 2: the file system

```
python3 sections.py out/device.img out/sec          # writes out/sec/rootfs.bin
unsquashfs -no-progress -d out/rootfs out/sec/rootfs.bin
grep -rl cleartext out/rootfs                       # out/rootfs/etc/shadow-ish
cat out/rootfs/etc/shadow-ish                       # operator:wdY3k9:cleartext-in-a-demo
```

The file is `etc/shadow-ish` and the account is **operator** (`/etc/passwd` also lists `root`). Offset and length of the section come from the image's table (`rootfs`, `0xa00`, 4096 bytes); `binwalk` found the same offset by signature.
