#!/usr/bin/env python3
"""check_man.py: the manual pages and the programs agree. For every tool: groff finds nothing to warn about, the page names every
option that `--help` lists, and the page has the three sections a reader needs (NAME, SYNOPSIS, EXIT STATUS).
    python3 check_man.py [--bin DIR]"""
import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
BIN = os.path.join(HERE, "zig-out", "bin")
if "--bin" in sys.argv:
    BIN = os.path.abspath(sys.argv[sys.argv.index("--bin") + 1])
fails = 0
for tool in ("zcat", "zhead", "zwc", "zgrep"):
    page = os.path.join(HERE, "man", f"{tool}.1")
    text = open(page).read()
    g = subprocess.run(["groff", "-man", "-ww", "-z", page], capture_output=True, text=True)
    help_out = subprocess.run([os.path.join(BIN, tool), "--help"], capture_output=True, text=True).stdout
    opts = re.findall(r"^\s+(?:(-\w), )?(--[\w-]+)", help_out, re.M)
    plain = text.replace("\\-", "-").replace("\\fB", "").replace("\\fR", "").replace("\\fI", "")
    problems = []
    if g.stderr.strip():
        problems.append("groff: " + g.stderr.strip().split("\n")[0])
    for short, long in opts:
        for o in (short, long):
            if o and o not in plain:
                problems.append(f"option {o} is in --help but not in the manual page")
    for sec in (".SH NAME", ".SH SYNOPSIS", ".SH EXIT STATUS"):
        if sec not in text:
            problems.append(f"no {sec[4:]} section")
    print(("FAIL " if problems else "pass ") + f"{tool}: {len(opts)} options in --help, all in the page" if not problems else f"FAIL {tool}: " + "; ".join(problems))
    fails += bool(problems)
sys.exit(1 if fails else 0)
