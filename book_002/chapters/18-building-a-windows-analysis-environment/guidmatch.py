#!/usr/bin/env python3
"""guidmatch.py EXE PDB - does this PDB belong to this image?  The loader of a debugger answers with the same test: the GUID and the age
in the image's CodeView record (RSDS) must equal the GUID and the age inside the PDB. Prints one line; exit status 0 only on a match."""
import re
import subprocess
import sys

sys.path.insert(0, __import__("os").path.dirname(__import__("os").path.abspath(__file__)))
from pe_info import PE

exe, pdb = sys.argv[1], sys.argv[2]
rec = next((e for e in PE(exe).debug() if "guid" in e), None)
if rec is None:
    print(f"{exe}: no CodeView record, so no PDB to match")
    sys.exit(1)
out = subprocess.run(["llvm-pdbutil", "dump", "--summary", pdb], capture_output=True, text=True).stdout
g = re.search(r"GUID: \{([0-9A-F-]+)\}", out)
a = re.search(r"Age: (\d+)", out)
if not g or not a:
    print(f"{pdb}: cannot read the GUID and the age")
    sys.exit(1)
if g.group(1) == rec["guid"] and int(a.group(1)) == rec["age"]:
    print(f"match: {exe} and {pdb} agree on the GUID and on age {rec['age']}")
    sys.exit(0)
print(f"MISMATCH: image has {rec['guid']} age {rec['age']}, PDB has {g.group(1)} age {a.group(1)}")
sys.exit(1)
