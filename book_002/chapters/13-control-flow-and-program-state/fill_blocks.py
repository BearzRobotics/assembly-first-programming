#!/usr/bin/env python3
"""fill_blocks.py - README.tmpl.md -> README.md. Every  {{run: COMMAND}}  in the template becomes a run marker and a fenced block
holding the command's real output (run here, in the chapter directory, after `make`); every  {{listing: FILE:A-B}}  becomes a listing marker and
the block of those lines of the file. Edit the template, never the README:
the README is generated, and `make test` (check_prose.py) proves that every block still equals what its command prints."""
import os, re, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__))
subprocess.run(["make", "-s", "-C", HERE], check=True, capture_output=True)
text = open(os.path.join(HERE, "README.tmpl.md"), encoding="utf-8").read()


def expand(m):
    cmd = m.group(1).strip()
    p = subprocess.run(cmd, shell=True, cwd=HERE, capture_output=True, text=True, timeout=300)
    out = (p.stdout + p.stderr).strip("\n")
    out = "\n".join(l.rstrip() for l in out.split("\n"))
    return f"<!-- run: {cmd} -->\n```text\n{out}\n```"


def listing(m):
    spec = m.group(1).strip()
    path, _, rng = spec.partition(":")
    lines = open(os.path.join(HERE, path), encoding="utf-8").read().split("\n")
    if rng:
        a, b = rng.split("-")
        lines = lines[int(a) - 1:int(b)]
    kind = "c" if path.endswith((".c", ".h")) else "cpp" if path.endswith(".cpp") else "bash" if path.endswith(".sh") else "text"
    return f"<!-- listing: {spec} -->\n```{kind}\n" + "\n".join(l.rstrip() for l in lines).strip("\n") + "\n```"


result = re.sub(r"\{\{listing:\s*(.+?)\}\}", listing, text)
result = re.sub(r"\{\{run:\s*(.+?)\}\}", expand, result)
open(os.path.join(HERE, "README.md"), "w", encoding="utf-8").write(result)
print("wrote README.md")
