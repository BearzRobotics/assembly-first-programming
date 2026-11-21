# Chapter 26, exercise 6: the checksum

Flip bit 0 of byte 10 (the minor version, 2 becomes 3) and boot the file with the loader: it prints `ACME-RV boot loader` and then `bad header checksum`, and stops without printing `boot ok`. The sum of the first 28 bytes is now 1 more than the stored checksum at offset 28. Writing the new sum (`sum(img[:28])` as a little-endian 32-bit word at offset 28) repairs it: the loader then prints `image version 1.3` and the same table. Done in Python in `check_ch26.py` (copy, flip, boot, repair, boot).
Why it matters: a **checksum** protects against accidents, not against an attacker: anyone who can edit the header can recompute it. A signature would be different (it needs a key you do not have).
