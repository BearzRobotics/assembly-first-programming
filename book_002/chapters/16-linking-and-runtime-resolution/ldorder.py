#!/usr/bin/env python3
"""ldorder.py PROGRAM: was `puts` bound by the dynamic loader before or after it handed control to the program?
(Runs PROGRAM with LD_DEBUG=bindings,files and reads the loader's own log, which goes to standard error.)"""
import os, re, subprocess, sys
env = dict(os.environ, LD_DEBUG="bindings,files")
p = subprocess.run([sys.argv[1]], env=env, capture_output=True, text=True)
lines = [re.sub(r"^\s*\d+:\s*", "", l) for l in p.stderr.splitlines()]
start = next(i for i, l in enumerate(lines) if l.startswith("transferring control"))
bound = next(i for i, l in enumerate(lines) if "normal symbol `puts'" in l)
print("puts is bound %s the loader hands control to the program" % ("BEFORE" if bound < start else "AFTER"))
