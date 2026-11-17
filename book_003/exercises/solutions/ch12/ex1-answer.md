# Exercise 1: reading device numbers

`ls -l /dev/null /dev/zero /dev/full /dev/random /dev/urandom` shows `1, 3`, `1, 5`, `1, 7`, `1, 8`, `1, 9`: major 1, minors 3, 5, 7, 8 and 9. The
major number selects the **driver**; `/proc/devices` lists the drivers that are registered, and says that major 1 is `mem`, the driver of "memory
devices" (null, zero, full, random, urandom and a few more). The minor number selects the device within the driver. `devnode --known` checks the
seven numbers of the table in section 12.3 against this machine, and `check_ch12.py` checks `/proc/devices` for `1 mem`, `5 /dev/tty` and `136 pts`.
The numbers are assigned by the kernel project (`Documentation/admin-guide/devices.txt`; not fetched here), and a few, like 259 for NVMe, are
allocated dynamically.
