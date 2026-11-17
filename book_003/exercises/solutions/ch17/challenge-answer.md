# Independent challenge — `memsum`

`challenge_memsum.zig` loops over the known types (usable, reserved, ACPI reclaimable, ACPI NVS, bad) and prints, for each type
that occurs, the number of ranges and the total in KiB, then the highest usable address. For `-m 64` (software emulation) the
usable ranges are `0x0 +0x9fc00` and `0x100000 +0x3ee0000`, so the highest usable address is `0x3fdffff`.
`check_ch17.py` derives the expected numbers from the chapter kernel's own table and also checks SeaBIOS's debug log, which
states `addr 0x0000000000000000 len 0x0000000004000000 [RAM]` (64 MiB): the two sources agree that the RAM is 64 MiB with the
top 128 KiB (`0x3fe0000`) and the BIOS areas reserved.
