# Documentation exercise

1. `man 4 null`: "Data written to the null device is discarded. Reads from the null device always return end of file (i.e., read(2) returns 0)."
   `man 4 full`: "Writes to the /dev/full device will fail with an ENOSPC error." Both are checked by `chardev`.
2. `proc(5)`, `/proc/devices`: lists the character and block devices whose drivers are registered, by major number. `check_ch12.py` finds `mem` at 1
   and `pts` at 136 on this machine.
3. `Documentation/ABI/stable/sysfs-block` (kernel documentation, not fetched here): `size` is in 512-byte sectors, which `sysview block` multiplies by 512;
   Chapter 11's checker verifies it against `lsblk -b` for every device of the machine.
