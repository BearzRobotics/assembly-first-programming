#!/usr/bin/env python3
"""ex4-compare-phdrs.py FILE... - the program headers from elfparse.py and from readelf -l, side by side; exit 1 if they differ."""
import os
import re
import subprocess
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "chapters", "14-elf-internals"))
import elfparse  # noqa: E402

status = 0
for f in sys.argv[1:]:
    mine = [(p["type"], p["offset"], p["vaddr"], p["filesz"], p["memsz"]) for p in elfparse.Elf(f).phdrs]
    theirs = []
    for l in subprocess.run(["readelf", "-lW", f], capture_output=True, text=True).stdout.splitlines():
        m = re.match(r"\s+([A-Z_]+)\s+(0x[0-9a-f]+) (0x[0-9a-f]+) 0x[0-9a-f]+ (0x[0-9a-f]+) (0x[0-9a-f]+) [R ][W ][E ]\s+0x", l)
        if m:
            theirs.append((m.group(1), *(int(m.group(i), 16) for i in range(2, 6))))
    loads = [p for p in elfparse.Elf(f).phdrs if p["type"] == "LOAD"]
    print(f"{os.path.basename(f)}: {len(mine)} program headers, {len(loads)} LOAD, flags {[elfparse.flags(p['flags']).strip() for p in loads]}, same as readelf: {mine == theirs}")
    status |= mine != theirs
sys.exit(status)
