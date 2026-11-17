#!/usr/bin/env python3
"""matrix.py: run hcheck on the variants and print one row per file."""
import subprocess
import sys

rows = [("weak", "gcc, every protection off"), ("default", "gcc -O1, Ubuntu's defaults"), ("hardened", "gcc, every protection on"),
        ("zigcc", "zig cc -O2"), ("zigexe", "a Zig program")]
print(f"{'file':9}{'pie':5}{'nx':5}{'relro':9}{'canary':8}{'fortify':9}wx")
for name, _ in rows:
    out = subprocess.run(["./zig-out/bin/hcheck", f"out/variants/{name}"], capture_output=True, text=True, check=True).stdout
    f = {l.split(":")[0]: l.split(":", 1)[1].split()[0] for l in out.strip().split("\n")}
    print(f"{name:9}{f['pie']:5}{f['nx']:5}{f['relro']:9}{f['canary']:8}{f['fortify']:9}{f['wx']}")
