#!/usr/bin/env python3
"""libsearch.py PROGRAM LIBRARY: where does the loader look for LIBRARY, and which file does it load?
Reads the loader's own log (LD_DEBUG=libs, standard error). Only the search paths that are not the system's are shown, in the order the
loader uses them, and this machine's absolute path is printed as '.'"""
import os, re, subprocess, sys
prog, lib = sys.argv[1], sys.argv[2]
p = subprocess.run([prog], env=dict(os.environ, LD_DEBUG="libs"), capture_output=True, text=True)
lines = [re.sub(r"^\s*\d+:\s*", "", l).replace(os.getcwd(), ".") for l in p.stderr.splitlines()]
seen = set()
for l in lines:
    m = re.match(r"search path=(\S+)\s+\((.*)\)", l)
    if m and not m.group(1).startswith(("/lib", "/usr")):
        dirs = [d for d in m.group(1).split(":") if "glibc-hwcaps" not in d]
        entry = "search path=%s  (%s)" % (":".join(dirs), m.group(2))
        if entry not in seen:
            seen.add(entry)
            print(entry)
loaded = next(l for l in lines if l.startswith("trying file=") and l.endswith("/" + lib) and "glibc-hwcaps" not in l)
print("loaded " + loaded[len("trying file="):])
