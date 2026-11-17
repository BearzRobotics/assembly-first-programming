# Exercise 6: the kernel's view and udev's view

`sysview uevent NAME` prints the kernel's description of a block device, the file `/sys/class/block/NAME/uevent`: MAJOR, MINOR, DEVNAME, DEVTYPE.
`udevadm info -q property -n /dev/NAME` prints what **udev**, the user-space daemon, knows about the same device: the same MAJOR, MINOR and DEVTYPE,
and a DEVNAME that is a full path (`/dev/nvme0n1` where the kernel says `nvme0n1`), plus a long list of properties that only udev adds (`ID_MODEL`,
`ID_SERIAL`, `ID_PATH`, ... read from the device and from rules). The kernel says what the device *is*; udev says what to *call* it and who may use it.
`check_ch12.py` compares the shared fields for the first block device of this machine (skipped when `udevadm` is missing).
