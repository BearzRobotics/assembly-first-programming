#!/usr/bin/env python3
"""fill_blocks.py - README.tmpl.md -> README.md.

  {{run: COMMAND}}                a run marker and a fenced block holding the command's real output (run in this directory after `make`)
  {{run[N]: COMMAND}}             the same, and the command must exit with status N
  {{listing: FILE [FIRST-LAST] LANG}}   a listing marker and a fenced block holding those lines of FILE (the whole file if no range)

Edit the template, never the README: the README is generated, and `make test` (tools/check_prose.py) proves that every block still
equals what its command prints (or what its file says)."""
import os, re, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__))
subprocess.run(["make", "-s", "-C", HERE], check=True, capture_output=True)
text = open(os.path.join(HERE, "README.tmpl.md"), encoding="utf-8").read()


def run(m):
    status, cmd = m.group(1), m.group(2).strip()
    p = subprocess.run(cmd, shell=True, cwd=HERE, capture_output=True, text=True, timeout=600)
    if status is not None and p.returncode != int(status):
        sys.exit(f"{cmd!r} exited {p.returncode}, the template says {status}")
    out = (p.stdout + p.stderr).strip("\n")
    out = "\n".join(l.rstrip() for l in out.split("\n"))
    tag = f"run[{status}]" if status is not None else "run"
    return f"<!-- {tag}: {cmd} -->\n```console\n$ {cmd}\n{out}\n```"


def listing(m):
    path, lang = m.group(1), m.group(4)
    lines = open(os.path.join(HERE, path), encoding="utf-8").read().rstrip("\n").split("\n")
    if m.group(2):                                   # FILE FIRST-LAST LANG: those lines; FILE LANG: the whole file
        a, b = int(m.group(2)), int(m.group(3))
        lines, where = lines[a - 1:b], f"{path}:{a}-{b}"
    else:
        where = path
    return f"<!-- listing: {where} -->\n```{lang}\n" + "\n".join(l.rstrip() for l in lines) + "\n```"


result = re.sub(r"\{\{run(?:\[(\d+)\])?:\s*(.+?)\}\}", run, text)
result = re.sub(r"\{\{listing:\s*(\S+)(?:\s+(\d+)-(\d+))?\s+(\w+)\}\}", listing, result)
open(os.path.join(HERE, "README.md"), "w", encoding="utf-8").write(result)
print("wrote README.md")
