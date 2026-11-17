#!/usr/bin/env python3
"""fill_blocks.py - README.tmpl.md -> README.md.

  {{run: COMMAND}}                a run marker and a fenced block holding the command's real output (run in this directory after `make`)
  {{run[N]: COMMAND}}             the same, and the command must exit with status N
  {{listing: FILE [FIRST-LAST] LANG}}   a listing marker and a fenced block holding those lines of FILE (the whole file if no range)
  {{snippet: FILE FROM_TEXT | TO_TEXT LANG}}   the lines from the first line containing FROM_TEXT to the first later line containing
                                          TO_TEXT (both included), as a listing: the README keeps the line numbers up to date;
                                          TO_TEXT "<end>" = up to the next line that is just "}"; "<TEXT" = up to just before the line with TEXT

Edit the template, never the README: the README is generated, and `make test` (tools/check_prose.py) proves that every block still
equals what its command prints (or what its file says)."""
import os, re, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__))
subprocess.run(["make", "-s", "-C", HERE], check=True, capture_output=True)
text = open(os.path.join(HERE, "README.tmpl.md"), encoding="utf-8").read()


def run(m):
    status, cmd = m.group(1), m.group(2).strip()
    p = subprocess.run(cmd, shell=True, cwd=HERE, capture_output=True, text=True, timeout=900)
    if status is not None and p.returncode != int(status):
        sys.exit(f"{cmd!r} exited {p.returncode}, the template says {status}")
    out = (p.stdout + p.stderr).strip("\n")
    out = "\n".join(l.rstrip() for l in out.split("\n"))
    tag = f"run[{status}]" if status is not None else "run"
    return f"<!-- {tag}: {cmd} -->\n```console\n$ {cmd}\n{out}\n```"


def read_lines(path):
    return open(os.path.join(HERE, path), encoding="utf-8").read().rstrip("\n").split("\n")


def listing(m):
    path, lang = m.group(1), m.group(4)
    lines = read_lines(path)
    if m.group(2):
        a, b = int(m.group(2)), int(m.group(3))
        lines, where = lines[a - 1:b], f"{path}:{a}-{b}"
    else:
        where = path
    return f"<!-- listing: {where} -->\n```{lang}\n" + "\n".join(l.rstrip() for l in lines) + "\n```"


def snippet(m):
    path, frm, to, lang = m.group(1), m.group(2).strip(), m.group(3).strip(), m.group(4)
    lines = read_lines(path)
    a = next((i for i, l in enumerate(lines) if frm in l), None)
    if a is None: sys.exit(f"snippet: {frm!r} not found in {path}")
    if to == "<end>":                                  # the closing brace of the declaration: a line that is exactly "}"
        b = next((i for i in range(a, len(lines)) if lines[i].rstrip() == "}"), None)
    elif to.startswith("<"):                           # exclusive: stop before the first line containing the text
        j = next((i for i in range(a + 1, len(lines)) if to[1:] in lines[i]), None)
        b = None if j is None else j - 1
        while b is not None and not lines[b].strip(): b -= 1
    else:
        b = next((i for i in range(a, len(lines)) if to in lines[i]), None)
    if b is None: sys.exit(f"snippet: {to!r} not found in {path} after line {a + 1}")
    return f"<!-- listing: {path}:{a + 1}-{b + 1} -->\n```{lang}\n" + "\n".join(l.rstrip() for l in lines[a:b + 1]) + "\n```"


result = re.sub(r"\{\{run(?:\[(\d+)\])?:\s*(.+?)\}\}", run, text)
result = re.sub(r"\{\{listing:\s*(\S+)(?:\s+(\d+)-(\d+))?\s+(\w+)\}\}", listing, result)
result = re.sub(r"\{\{snippet:\s*(\S+)\s+(.+?)\s*\|\s*(.+?)\s+(\w+)\}\}", snippet, result)
open(os.path.join(HERE, "README.md"), "w", encoding="utf-8").write(result)
print("wrote README.md")
