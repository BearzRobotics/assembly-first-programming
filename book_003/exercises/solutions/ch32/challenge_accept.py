#!/usr/bin/env python3
"""The independent challenge: log reopening on SIGUSR1 (what a log-rotation tool needs). The new scenario is added to the
chapter's suite; challenge-usr1.patch is applied to a COPY of the chapter (built in a temporary directory) and must pass the new
scenario and all of the old ones, while the unpatched supervisor must fail the new one.
Usage: challenge_accept.py   (builds the patched supervisor: a minute or two the first time)"""
import os
import shutil
import signal
import subprocess
import sys
import tempfile

import os.path
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))     # python3 -I does not
from common import CH, accept

HERE = os.path.dirname(os.path.abspath(__file__))
CH15 = os.path.join(CH, "..", "15-services-and-process-supervision")


def sc_reopen_log(s):
    """SIGUSR1 makes the supervisor open its log file again: after a rename, new lines go to the new file and the old one stays."""
    s.write_config(f"[service v]\ncommand = {s.sh('serve.sh', 'v')}\nrestart = on-failure\nbackoff_ms = 50\n")
    s.start()
    s.until(r"^\[v\] v ready pid \d+$")
    first = s.pids("v")[0]
    rotated = s.logp + ".1"
    os.rename(s.logp, rotated)                          # what logrotate does
    s.send(signal.SIGUSR1)
    s.until(s.event("SIGUSR1: log reopened"), why="the supervisor should open the log again and say so in the NEW file")
    old_size = os.path.getsize(rotated)
    os.kill(first, signal.SIGKILL)
    s.until(r"^\[v\] v ready pid \d+$", why="the restarted service's output must reach the new file")
    expect = accept.expect
    expect(os.path.getsize(rotated) == old_size, "the rotated file must not grow any more")
    expect("killed by signal 9" in s.log(), "events after the reopening must be in the new file")
    s.stop()


def patched_binary(tmp):
    shutil.copytree(os.path.join(CH15, "src"), os.path.join(tmp, "15-services-and-process-supervision", "src"))
    d = os.path.join(tmp, "32-project-process-supervisor")
    os.makedirs(d)
    shutil.copytree(os.path.join(CH, "src"), os.path.join(d, "src"))
    shutil.copy(os.path.join(CH, "build.zig"), d)
    subprocess.run(["patch", "-p1", "-s", "-i", os.path.join(HERE, "challenge-usr1.patch")], cwd=d, check=True)
    subprocess.run(["zig", "build"], cwd=d, check=True, capture_output=True, timeout=900)
    return os.path.join(d, "zig-out", "bin", "minisup")


if __name__ == "__main__":
    bad = 0
    plain = os.path.join(CH, "zig-out", "bin", "minisup")
    r = accept.run_scenario(plain, sc_reopen_log, "minisup")
    print("unpatched supervisor, new scenario :", "FAIL (as it must)" if r else "pass (it must not!)")
    bad += not r
    with tempfile.TemporaryDirectory(prefix="supchal.") as tmp:
        patched = patched_binary(tmp)
        r = accept.run_scenario(patched, sc_reopen_log, "minisup")
        print("patched supervisor, new scenario   :", "pass" if not r else "FAIL: " + r)
        bad += bool(r)
        results = [accept.run_scenario(patched, f, "minisup") for _, f in accept.SCENARIOS]
        print(f"patched supervisor, old scenarios  : {results.count(None)} of {len(results)} pass")
        bad += any(results)
    sys.exit(1 if bad else 0)
