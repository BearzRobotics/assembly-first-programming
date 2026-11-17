#!/usr/bin/env python3
"""Exercise 1: predict, then check, the delays of a service that always fails. Usage: ex1_backoff.py"""
import re
import tempfile

import os.path
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))     # python3 -I does not
from common import MINISUP, accept

with tempfile.TemporaryDirectory(prefix="supex.") as tmp:
    s = accept.Sup(MINISUP, tmp, "")
    s.write_config(f"[service bad]\ncommand = {s.sh('crash.sh', '1')}\nrestart = on-failure\nmax_restarts = 4\nbackoff_ms = 30\nbackoff_max_ms = 100\n")
    s.start()
    try:
        s.until(r"bad: giving up")
        delays = [int(d) for d in re.findall(r"restarting in (\d+) ms", s.log())]
        print("delays:", delays)
        print(re.search(r"bad: giving up.*", s.log()).group(0))
    finally:
        s.cleanup()
