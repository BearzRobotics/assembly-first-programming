# Documentation exercise

Kernel documentation `Documentation/ABI/stable/sysfs-block`: `/sys/block/<disk>/size` is "the size of the block device in 512-byte sectors",
whatever the device's logical sector size; the logical and physical sector sizes are `queue/logical_block_size` and `queue/physical_block_size`.
Experiment (`check_ch11.py`): for every device in `/sys/block`, `size x 512` equals the size `lsblk -b` reports, and `logical_block_size` is 512 or 4096.
