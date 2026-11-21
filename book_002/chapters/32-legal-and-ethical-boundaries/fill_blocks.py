#!/usr/bin/env python3
"""fill_blocks.py - README.tmpl.md -> README.md. Edit the template, never the README: `make test` proves that every block still
equals what its command prints or what its file holds.

   {{run: COMMAND}}            becomes a run marker and a fenced block: "$ COMMAND" then the command's real output
                                (run here, in the chapter directory, after `make`)
   {{listing: FILE:A-B}}       becomes a listing marker and the lines A to B of FILE
   {{listing: FILE}}           the whole file
   {{quote: FILE | LABEL | TEXT}}  an expect marker that runs quote.py FILE TEXT (it must print TEXT) and a block quotation of TEXT with its label.
                                TEXT must not contain a single quote or `-->`.  FILE is a file of reference/manuals/legal/."""
import os
import re
import subprocess

HERE = os.path.dirname(os.path.abspath(__file__))
subprocess.run(["make", "-s", "-C", HERE], check=True, capture_output=True)
text = open(os.path.join(HERE, "README.tmpl.md"), encoding="utf-8").read()


def run(m):
    cmd = m.group(1).strip()
    p = subprocess.run(cmd, shell=True, cwd=HERE, capture_output=True, text=True, timeout=600)
    out = (p.stdout + p.stderr).strip("\n")
    out = "\n".join(l.rstrip() for l in out.split("\n"))
    return f"<!-- run: {cmd} -->\n```text\n$ {cmd}\n{out}\n```"


def listing(m):
    spec = m.group(1).strip()
    f, _, rng = spec.partition(":")
    lines = open(os.path.join(HERE, f), encoding="utf-8").read().split("\n")
    if rng:
        a, b = (int(x) for x in rng.split("-"))
        lines = lines[a - 1:b]
    lang = {"c": "c", "py": "python", "sh": "bash", "java": "java"}.get(f.rsplit(".", 1)[-1], "text")
    return f"<!-- listing: {spec} -->\n```{lang}\n" + "\n".join(lines).rstrip("\n") + "\n```"


def quote(m):
    f, label, text = (x.strip() for x in m.group(1).split("|", 2))
    assert "'" not in text and "-->" not in text, text
    return f"<!-- expect: python3 -I quote.py {f} '{text}' => {text} -->\n> {text}\n> ({label})"


result = re.sub(r"\{\{quote:\s*(.+?)\}\}", quote, text)
result = re.sub(r"\{\{run:\s*(.+?)\}\}", run, result)
result = re.sub(r"\{\{listing:\s*(.+?)\}\}", listing, result)
open(os.path.join(HERE, "README.md"), "w", encoding="utf-8").write(result)
print("wrote README.md")
