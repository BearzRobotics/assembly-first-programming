#!/usr/bin/env python3
"""fill_blocks.py - README.tmpl.md -> README.md. Edit the template, never the README: `make test` proves that every block still
equals what its command prints or what its file holds.

   {{run: COMMAND}}          a run marker and a fenced block: "$ COMMAND" then the command's real output (run in this
                             directory after `make`)
   {{show: COMMAND}}         the command's output in a block WITHOUT a marker (machine-dependent numbers: not checked)
   {{listing: FILE:A-B}}     a listing marker and lines A to B of FILE  ({{listing: FILE}}: the whole file)
   {{fn: FILE NAME}}         the top-level declaration `[pub] fn|const|var NAME` of a Zig file, up to its closing `}`
                             (or `;`); the marker gets the computed line range
   {{fn: FILE NAME+N}}       the same, and N more lines"""
import os
import re
import subprocess

HERE = os.path.dirname(os.path.abspath(__file__))
subprocess.run(["make", "-s", "-C", HERE], check=True, capture_output=True)
text = open(os.path.join(HERE, "README.tmpl.md"), encoding="utf-8").read()
LANG = {"zig": "zig", "py": "python", "sh": "bash", "c": "c", "patch": "diff", "yml": "yaml", "md": "markdown"}


def block(spec, lines, lang):
    return f"<!-- listing: {spec} -->\n```{lang}\n" + "\n".join(lines).rstrip("\n") + "\n```"


def run(m):
    cmd = m.group(1).strip()
    p = subprocess.run(cmd, shell=True, cwd=HERE, capture_output=True, text=True, timeout=600)
    out = "\n".join(l.rstrip() for l in (p.stdout + p.stderr).strip("\n").split("\n"))
    return f"<!-- run: {cmd} -->\n```text\n$ {cmd}\n{out}\n```"


def show(m):
    cmd = m.group(1).strip()
    p = subprocess.run(cmd, shell=True, cwd=HERE, capture_output=True, text=True, timeout=600)
    out = "\n".join(l.rstrip() for l in (p.stdout + p.stderr).strip("\n").split("\n"))
    return f"```text\n$ {cmd}\n{out}\n```"


def listing(m):
    spec = m.group(1).strip()
    f, _, rng = spec.partition(":")
    lines = open(os.path.join(HERE, f), encoding="utf-8").read().split("\n")
    if rng:
        a, b = (int(x) for x in rng.split("-"))
        lines = lines[a - 1:b]
    return block(spec, lines, LANG.get(f.rsplit(".", 1)[-1], "text"))


def fn(m):
    f, name = m.group(1), m.group(2)
    extra = 0
    if "+" in name:
        name, n = name.split("+")
        extra = int(n)
    lines = open(os.path.join(HERE, f), encoding="utf-8").read().split("\n")
    pat = re.compile(rf"^(pub )?(fn|const|var) {re.escape(name)}\b")
    start = next(i for i, l in enumerate(lines) if pat.match(l))
    end = start
    if not lines[start].rstrip().endswith(";"):
        while lines[end] != "}" and not lines[end].startswith("};"):
            end += 1
    end += extra
    return block(f"{f}:{start + 1}-{end + 1}", lines[start:end + 1], "zig")


result = re.sub(r"\{\{run:\s*(.+?)\}\}", run, text)
result = re.sub(r"\{\{show:\s*(.+?)\}\}", show, result)
result = re.sub(r"\{\{listing:\s*(.+?)\}\}", listing, result)
result = re.sub(r"\{\{fn:\s*(\S+)\s+(\S+?)\s*\}\}", fn, result)
open(os.path.join(HERE, "README.md"), "w", encoding="utf-8").write(result)
print("wrote README.md")
