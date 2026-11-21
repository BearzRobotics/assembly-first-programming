#!/usr/bin/env python3
"""bend.py IN OUT - overwrite the UPX signatures ("UPX!" and the "UPX0"/"UPX1" section names) of a packed ELF with other bytes.
Real malware does this so that `upx -d` refuses the file; the unpacking stub does not need the signature text, only the data around it."""
import sys
d = bytearray(open(sys.argv[1], "rb").read())
n = 0
for sig in (b"UPX!", b"UPX0", b"UPX1"):
    i = d.find(sig)
    while i != -1:
        d[i:i + 4] = b"XPU?" if sig == b"UPX!" else b"\0\0\0\0"; n += 1; i = d.find(sig, i + 4)
print(f"bend.py: overwrote {n} signatures")
open(sys.argv[2], "wb").write(d)
import os; os.chmod(sys.argv[2], 0o755)
