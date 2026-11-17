#!/usr/bin/env python3
"""fillruns.py README.md - rewrite every output block that follows a  <!-- run: CMD -->  or  <!-- run[N]: CMD -->  marker with the
command's real output (run in the README's directory), keeping the marker and the fence. Use it after changing code, then run
tools/check_prose.py to confirm. Other chapters of Book 3 reuse this file: python3 ../01-what-is-systems-programming/fillruns.py README.md"""
import re, subprocess, sys, os
path = sys.argv[1]
os.chdir(os.path.dirname(os.path.abspath(path)))
text = open(os.path.basename(path)).read().split("\n")
out, i = [], 0
while i < len(text):
    out.append(text[i])
    lm = re.match(r"<!-- listing: ([^:]+):(\d+)-(\d+) -->$", text[i])
    if lm and i + 1 < len(text) and text[i + 1].startswith("```"):   # a listing: copy the lines FILE:A-B into the block
        src = open(lm.group(1)).read().split("\n")
        j = i + 2
        while not text[j].startswith("```"): j += 1
        out.append(text[i + 1]); out += src[int(lm.group(2)) - 1:int(lm.group(3))]; out.append("```"); i = j + 1
        continue
    m = re.match(r"<!-- run(?:\[\d+\])?: (.*) -->$", text[i])
    if m and i + 1 < len(text) and text[i + 1].startswith("```"):
        r = subprocess.run(m.group(1), shell=True, capture_output=True, text=True, timeout=300)
        body = (r.stdout + r.stderr).rstrip("\n").split("\n")
        out.append(text[i + 1])
        shown = [l for l in body if True]
        if text[i + 2].startswith("$ "):
            out.append(text[i + 2])
        out += shown if body != [""] else []
        j = i + 2
        while not text[j].startswith("```"): j += 1
        out.append("```"); i = j
    i += 1
open(os.path.basename(path), "w").write("\n".join(out))
