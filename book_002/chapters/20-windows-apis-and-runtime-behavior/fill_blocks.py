#!/usr/bin/env python3
"""fill_blocks.py - README.tmpl.md -> README.md. Every  {{run: COMMAND}}  in the template becomes a run marker and a fenced block
holding the command's real output (run here, in the chapter directory, after `make`). Edit the template, never the README:
the README is generated, and `make test` (check_prose.py) proves that every block still equals what its command prints."""
import os, re, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__))
subprocess.run(["make", "-s", "-C", HERE], check=True, capture_output=True)
text = open(os.path.join(HERE, "README.tmpl.md"), encoding="utf-8").read()


def expand(m):
    status, cmd = m.group(1), m.group(2).strip()
    p = subprocess.run(cmd, shell=True, cwd=HERE, capture_output=True, text=True, timeout=600)
    out = (p.stdout + p.stderr).strip("\n")
    out = "\n".join(l.rstrip() for l in out.split("\n"))
    return f"<!-- run{status or ''}: {cmd} -->\n```text\n{out}\n```"


def readfile(m):
    return open(os.path.join(HERE, m.group(1).strip()), encoding="utf-8").read().rstrip("\n")


result = re.sub(r"\{\{file:\s*(.+?)\}\}", readfile, text)
result = re.sub(r"\{\{run(\[\d+\])?:\s*(.+?)\}\}", expand, result)
open(os.path.join(HERE, "README.md"), "w", encoding="utf-8").write(result)
print("wrote README.md")
