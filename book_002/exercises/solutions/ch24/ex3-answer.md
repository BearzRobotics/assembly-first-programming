# Chapter 24, exercise 3: what the checksums cover

Copy `out/demo/tiny.zpk`, flip a bit in the stored data (the last byte). `zpk.py` says: **`file checksum mismatch`**
(the file's CRC-32 covers bytes 16 to the end, so any change there is caught first).

Now recompute the entry's own CRC-32 (the four bytes before the data) for the changed data but leave the header's checksum alone:
the answer is still **`file checksum mismatch`**, because the *header's* checksum covers the entry's checksum field too.
Only if both are recomputed does the file parse: and then it is a *valid* archive with different content. A checksum
detects accidents; it does not stop anyone who knows the format. The order a reader checks: the cheap whole-file checks first
(magic, version, total length, file CRC), then each entry's own length and CRC. (Evidence: `check_ch24.py`, exercise 3.)
