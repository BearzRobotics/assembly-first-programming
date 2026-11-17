#!/usr/bin/env python3
"""Exercise 4: how does one service's death become one log line? Count the wait4 calls around it with strace. Usage: ex4_strace.py"""
import re
import subprocess
import tempfile
import time

import os.path
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))     # python3 -I does not
from common import MINISUP, accept

with tempfile.TemporaryDirectory(prefix="supex.") as tmp:
    s = accept.Sup(MINISUP, tmp, "")
    s.write_config(f"[service one]\ncommand = {s.sh('once.sh', 'one')}\nrestart = no\n")
    proc = subprocess.Popen(["strace", "-f", "-e", "trace=wait4,write", "-o", f"{tmp}/st", MINISUP, "--log", s.logp, s.conf],
                            stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
    s.proc = proc
    try:
        s.until(r"one: not restarting")
        time.sleep(0.3)
    finally:
        s.cleanup()
    lines = [l for l in open(f"{tmp}/st").read().splitlines() if "wait4" in l]
    print("wait4 calls:", len(lines))
    print("first :", re.sub(r"^\d+ ", "", lines[0]).replace("[{WIFEXITED(s) && WEXITSTATUS(s) == 0}]", "[exited 0]"))
    print("second:", re.sub(r"^\d+ ", "", lines[1]).split("(No")[0].strip().split(", NULL)")[-1].strip())
