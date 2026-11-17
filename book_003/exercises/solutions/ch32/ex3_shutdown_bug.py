#!/usr/bin/env python3
"""Exercise 3: the acceptance suite found a bug in Chapter 15's zsup: SIGTERM while a restart is pending never finishes. Show it
on zsup as shipped, apply zsup-shutdown-fix.patch to a COPY of Chapter 15 (the chapter itself is not changed), build it, and show
that the suite is green with the fix. Usage: ex3_shutdown_bug.py   (builds zsup: a minute or two the first time)"""
import os
import shutil
import subprocess
import tempfile

import os.path
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))     # python3 -I does not
from common import CH, accept

CH15 = os.path.join(CH, "..", "15-services-and-process-supervision")
HERE = os.path.dirname(os.path.abspath(__file__))
wrapper = os.path.join(CH, "alt", "zsup")


def verdict(env):
    p = subprocess.run(["python3", "-I", os.path.join(CH, "accept.py"), "--sup", wrapper, "--only", "stop-during-backoff"],
                       capture_output=True, text=True, env=dict(os.environ, **env), cwd=CH, timeout=300)
    return "FAIL: the supervisor did not exit after the stop signal" if "did not exit" in p.stdout else (
        "pass" if p.returncode == 0 else "FAIL: " + p.stdout.strip().splitlines()[-1])


print("zsup as shipped :", verdict({}))
with tempfile.TemporaryDirectory(prefix="zsupfix.") as d:
    shutil.copytree(os.path.join(CH15, "src"), os.path.join(d, "src"))
    shutil.copy(os.path.join(CH15, "build.zig"), d)
    subprocess.run(["patch", "-p1", "-s", "-i", os.path.join(HERE, "zsup-shutdown-fix.patch")], cwd=d, check=True)
    subprocess.run(["zig", "build"], cwd=d, check=True, capture_output=True, timeout=900)
    print("zsup with patch :", verdict({"ZSUP": os.path.join(d, "zig-out", "bin", "zsup")}))
