# Exercise 3: where is the backup?

For the 65,536-sector image: the backup header is in the last sector, LBA 65535 (`alternate_lba` of the primary header); the backup entry array
is the 32 sectors before it, LBA 65503-65534 (`total - 33`); the last usable LBA is 65502 (`total - 34`); the first usable LBA is 34 (sector 0, the
header at 1, the 32 sectors of the array at 2-33). The checker reads these from both headers and checks that the two copies of the array are identical.
