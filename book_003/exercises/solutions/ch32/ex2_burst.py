#!/usr/bin/env python3
"""Exercise 2: three services die at once (one kill command, three SIGKILLs). Does the supervisor report all three? One
SIGCHLD can stand for several children, which is why the reaping loop does not stop at the first. Usage: ex2_burst.py"""
import os
import re
import signal
import tempfile

import os.path
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))     # python3 -I does not
from common import MINISUP, accept

with tempfile.TemporaryDirectory(prefix="supex.") as tmp:
    s = accept.Sup(MINISUP, tmp, "")
    s.write_config("".join(f"[service {n}]\ncommand = {s.sh('serve.sh', n)}\nrestart = no\n\n" for n in "abc"))
    s.start()
    try:
        s.until(r"^\[c\] c ready")
        pids = [s.pids(n)[0] for n in "abc"]
        for p in pids:                      # back to back: the kernel may merge the three SIGCHLDs into one
            os.kill(p, signal.SIGKILL)
        s.until(r"killed by signal 9", count=3)
        print("killed-by-signal lines:", len(re.findall(r"killed by signal 9", s.log())))
        print("services reported:", sorted(re.findall(r"(\w): killed by signal 9", s.log())))
    finally:
        s.cleanup()
