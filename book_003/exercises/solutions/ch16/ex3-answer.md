# Exercise 3 — no signature

With the last byte of the sector changed from `aa` to `00`, the BIOS rejects the disk. SeaBIOS's debug log (`qemu_lab.py bios IMAGE 25`: the machine never ends on
its own, so the script stops it after 25 seconds and prints the log) shows `No bootable device.` and never the lines
`Booting from Hard Disk...` and `Booting from 0000:7c00` that the good image produces. The BIOS decided from two bytes: the check is
for `55 AA`, nothing more (no checksum of the code). (SeaBIOS also tries the network card's option ROM first, hence a
`Booting from ROM...` line: the machine has nothing else to boot.)
