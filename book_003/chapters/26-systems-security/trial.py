#!/usr/bin/env python3
"""trial.py CMD [ARGS...]: run a command and print its first line of output (standard output and error together) and how it ended.
Addresses, thread numbers and source paths are removed so that the result can be pinned in the text."""
import re
import signal
import subprocess
import sys

p = subprocess.run(sys.argv[1:], capture_output=True, text=True, timeout=60, preexec_fn=lambda: __import__("resource").setrlimit(__import__("resource").RLIMIT_CORE, (0, 0)))
def clean(t):
    t = t.strip().split("\n")[0] if t.strip() else ""
    return re.sub(r"0x[0-9a-f]+", "0x...", re.sub(r"^thread \d+ ", "", t))


err, out = clean(p.stderr), clean(p.stdout)
first = "; ".join(x for x in ([f"stderr: {err}"] if err else []) + ([out] if out else [])) or "(no output)"
if p.returncode < 0:
    how = f"killed by {signal.Signals(-p.returncode).name}"
else:
    how = f"exit status {p.returncode}"
print(f"{first}  [{how}]")
