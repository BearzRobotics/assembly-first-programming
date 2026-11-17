#!/usr/bin/env python3
"""Documentation exercise: UEFI 2.11, section 13.3.1.2 (File Names). Check three of its sentences on fat16.img: 8.3 names are stored
in upper case; a long name is stored with its case; a name that differs only in case is the same name. Usage: doc_names.py"""
import os
import struct
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import IMAGES, TOOL

d = open(os.path.join(IMAGES, "fat16.img"), "rb").read()
spc, reserved, nfats, root_entries = d[13], struct.unpack_from("<H", d, 14)[0], d[16], struct.unpack_from("<H", d, 17)[0]
fatsz = struct.unpack_from("<H", d, 22)[0]
root = (reserved + nfats * fatsz) * 512
rootents = [d[root + k:root + k + 32] for k in range(0, root_entries * 32, 32)]
short = next(e for e in rootents if e[:11] == b"README  TXT")
print("1. '8.3 names are always stored as uppercase ASCII':  the entry of README.TXT on disk:", short[:11])
data = root + root_entries * 32
docs = next(e for e in rootents if e[:11] == b"DOCS~1     ")
c = struct.unpack_from("<H", docs, 26)[0]
ents = [d[data + (c - 2) * spc * 512 + k:data + (c - 2) * spc * 512 + k + 32] for k in range(0, 2048, 32)]
i = next(k for k, e in enumerate(ents) if e[:11] == b"README~1MD ")
name = ents[i - 1][1:11] + ents[i - 1][14:26] + ents[i - 1][28:32]
print("2. 'LFN ... are stored case sensitive':  the long-name entry before README~1.MD holds", repr(name.decode("utf-16-le").split("\0")[0]))
same = [subprocess.run([TOOL, "cat", os.path.join(IMAGES, "fat16.img"), p], capture_output=True).stdout[:6] for p in ("/DOCS/README.MD", "/docs/readme.md", "/Docs/ReadMe.Md")]
print("3. 'unique is a case insensitive match':  three spellings of one path give the same file:", same[0] == same[1] == same[2] != b"")
