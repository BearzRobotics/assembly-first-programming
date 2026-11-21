#!/usr/bin/env python3
"""mkchallenge.py - build out/challenge/, a clean-room project with problems for the independent challenge of Chapter 29.
It starts from the finished project of story.sh (out/project) and, without telling you where, breaks it in four ways."""
import json
import os
import shutil
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
os.chdir(HERE)
src, dst = "out/project", "out/challenge"
shutil.rmtree(dst, ignore_errors=True)
shutil.copytree(src, dst)
os.environ["PROV_DATE"] = "2026-02-09"
prov = os.path.join("..", "28-clean-room-principles", "provlog.py")
log = os.path.join(dst, "provenance.jsonl")

# 1. the specification is edited after it was signed
with open(os.path.join(dst, "spec", "range-spec-v0.md"), "a") as f:
    f.write("\n| R6 | `-r` may be given twice; the later one is used. |\n")
# 2. a file is dropped straight into spec/, not through the airlock
open(os.path.join(dst, "spec", "extra-hints.md"), "w").write("# extra hints\nThe tool also handles ranges for file:// URLs in a separate routine.\n")
# 3. the implementer's code uses a message that only the binary knows
p = os.path.join(dst, "impl", "range_impl.py")
s = open(p).read().replace("    print(range_header(argv[0]))", "    if argv[0].count('-') > 2:\n        sys.stderr.write('bad range specification\\n')\n        return 3\n    print(range_header(argv[0]))")
open(p, "w").write(s)
# 4. a record that calls the analyst's notes a "spec" and has the implementer read them
subprocess.run([sys.executable, "-I", prov, log, "add", "implementer", "read", "spec", "analysis/notes/range-notes.md", "a colleague said it would help"], check=True)
print("built out/challenge")
