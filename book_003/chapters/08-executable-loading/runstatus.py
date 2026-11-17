#!/usr/bin/env python3
"""runstatus.py COMMAND [ARGS...] - run a command with core dumps off; print its output, then how it ended."""
import resource
import signal
import subprocess
import sys

r = subprocess.run(sys.argv[1:], capture_output=True, text=True, timeout=60,
                   preexec_fn=lambda: resource.setrlimit(resource.RLIMIT_CORE, (0, 0)))
sys.stdout.write(r.stdout + r.stderr)
print("-> killed by " + signal.Signals(-r.returncode).name if r.returncode < 0 else "-> exit status %d" % r.returncode)
