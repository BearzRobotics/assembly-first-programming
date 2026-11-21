#!/usr/bin/env python3
"""loadtrace.py [--cwd DIR] PROGRAM.exe [ARGS] - the DLLs a program's process loads, in order, from Wine's loader trace (WINEDEBUG=+loaddll).
Prints  NAME  how  where  one per line (how = builtin: a DLL that is part of Wine; native: a real PE file loaded from disk;
where = the directory of a native DLL relative to the directory of the program: "." is the program's own directory)."""
import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
args = sys.argv[1:]
cwd = None
if args and args[0] == "--cwd":
    cwd, args = os.path.abspath(args[1]), args[2:]
exe = os.path.abspath(args[0])
env = dict(os.environ, WINEDEBUG="+loaddll")
p = subprocess.run([os.path.join(HERE, "winerun.sh"), exe] + args[1:], env=env, capture_output=True, text=True, cwd=cwd or os.getcwd(), timeout=600)
rx = re.compile(r'^([0-9a-f]{4}):trace:loaddll:\w+ Loaded L"(.*)" at ([0-9A-F]+): (\w+)')
rows = [(m.group(1), m.group(2).replace("\\\\", "\\"), m.group(4)) for m in map(rx.match, p.stderr.splitlines()) if m]
tid = next(t for t, path, how in rows if path.lower().endswith("\\" + os.path.basename(exe).lower()))
exedir = os.path.dirname(exe)
shown = set()
for t, path, how in rows:
    if t != tid or path.lower().endswith("\\" + os.path.basename(exe).lower()):
        continue
    name = path.split("\\")[-1]
    if how == "native":
        unix = path[2:].replace("\\", "/") if path.upper().startswith("Z:") else path
        where = os.path.relpath(os.path.dirname(unix), exedir)
    else:
        where = "system32"
    if (name, where) in shown:
        continue
    shown.add((name, where))
    print(f"{name}  {how}  {where}")
