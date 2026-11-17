#!/usr/bin/env python3
"""Exercise 3: which byte values does GNU wc treat as word separators in the C locale, and which does the specification say?
Prints both sets and their difference. Usage: ex3_whitespace.py"""
import os
import subprocess
import sys

CH = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "chapters", "31-project-unix-utility-suite")
sys.path.insert(0, CH)
import model

gnu = [b for b in range(256) if subprocess.run(["wc", "-w"], input=bytes([97, b, 98]), capture_output=True,
                                               env={"LC_ALL": "C"}).stdout.split()[0] == b"2"]
spec = [b for b in range(256) if int(model.run("zwc", ["-w"], bytes([97, b, 98]))[0].split()[0]) == 2]
print("GNU wc (C locale):", gnu)
print("specification   :", spec)
print("only GNU        :", sorted(set(gnu) - set(spec)))
