#!/usr/bin/env python3
"""fill_blocks.py: README.tmpl.md -> README.md. Edit the template, never the README: `make test` (tools/check_prose.py) proves that
every block equals what its command prints or what its file says.

  {{run: COMMAND}}            a run marker and a fenced block holding the command's real output (run here, after `make`)
  {{run[N]: COMMAND}}         the same, and the command must exit with status N
  {{listing: FILE A-B LANG}}  those lines of FILE (the whole file if no range)
  {{excerpt: FILE /FROM/ /TO/ LANG}}   the lines from the first line matching FROM through the next line matching TO (regular expressions):
                              the listing keeps pointing at the right lines when the file changes"""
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
    if m.group(2):
        a, b = int(m.group(2)), int(m.group(3))
        lines, where = lines[a - 1:b], f"{path}:{a}-{b}"
    else:
        where = path
    return f"<!-- listing: {where} -->\n```{lang}\n" + "\n".join(l.rstrip() for l in lines) + "\n```"


def excerpt(m):
    path, frm, to, lang = m.group(1), m.group(2), m.group(3), m.group(4)
    lines = open(os.path.join(HERE, path), encoding="utf-8").read().rstrip("\n").split("\n")
    a = next((i for i, l in enumerate(lines) if re.search(frm, l)), None)
    if a is None:
        sys.exit(f"excerpt: {frm!r} not found in {path}")
    b = next((i for i in range(a, len(lines)) if re.search(to, lines[i])), None)
    if b is None:
        sys.exit(f"excerpt: {to!r} not found in {path} after line {a + 1}")
    return f"<!-- listing: {path}:{a + 1}-{b + 1} -->\n```{lang}\n" + "\n".join(l.rstrip() for l in lines[a:b + 1]) + "\n```"


result = re.sub(r"\{\{run(?:\[(\d+)\])?:\s*(.+?)\}\}", run, text)
result = re.sub(r"\{\{listing:\s*(\S+)(?:\s+(\d+)-(\d+))?\s+(\w+)\}\}", listing, result)
result = re.sub(r"\{\{excerpt:\s*(\S+)\s+/(.+?)/\s+/(.+?)/\s+(\w+)\}\}", excerpt, result)
open(os.path.join(HERE, "README.md"), "w", encoding="utf-8").write(result)
print("wrote README.md")
