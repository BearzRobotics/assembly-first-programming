#!/bin/sh
# extract.sh IMAGE OFFSET LENGTH OUT - copy LENGTH bytes at OFFSET of IMAGE into OUT (what dd does, with numbers you can write in hex).
set -e
python3 - "$@" <<'P'
import sys
img, off, ln, out = sys.argv[1], int(sys.argv[2], 0), int(sys.argv[3], 0), sys.argv[4]
open(out, "wb").write(open(img, "rb").read()[off:off + ln])
P
