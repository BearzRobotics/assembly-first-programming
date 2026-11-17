#!/usr/bin/env python3
"""check_ch32.py: re-derive the answers of Chapter 32's exercises. Needs `make` in the chapter (zig-out/bin/minisup, minisup-nomask)
and Chapter 15 built (the wrapper alt/zsup uses its zsup). Usage: python3 -I check_ch32.py   (a few minutes: it builds two copies)"""
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.normpath(os.path.join(HERE, "..", "..", "..", "chapters", "32-project-process-supervisor"))
fails = 0


def run(cmd, cwd=HERE, env=None, timeout=1500):
    return subprocess.run(cmd, cwd=cwd, capture_output=True, text=True, timeout=timeout, env=dict(os.environ, **(env or {})))


def check(name, ok, detail=""):
    global fails
    print(("pass  " if ok else "FAIL  ") + name + ("" if ok else "  " + detail))
    fails += not ok


def answer_block(name):
    text = open(os.path.join(HERE, name)).read()
    return text.split("```text\n", 1)[1].split("```", 1)[0]


# the Chapter 15 supervisor must be built for the wrapper
subprocess.run(["zig", "build"], cwd=os.path.join(CH, "..", "15-services-and-process-supervision"), capture_output=True, timeout=1500)

for ex in ("ex1", "ex2"):
    script = {"ex1": "ex1_backoff.py", "ex2": "ex2_burst.py"}[ex]
    p = run(["python3", "-I", script])
    check(f"{ex}: output equals the answer", p.stdout == answer_block(f"{ex}-answer.md"), p.stdout + p.stderr)
p = run(["python3", "-I", "ex4_strace.py"])
exp = answer_block("ex4-answer.md").replace("<the service's pid>", "")
got = p.stdout
check("ex4: two wait4 calls, the first returns the pid, the second ECHILD",
      "wait4 calls: 2" in got and "first : wait4(-1, [exited 0], WNOHANG, NULL) = " in got and "second: = -1 ECHILD" in got, got + p.stderr)
p = run(["python3", "-I", "ex3_shutdown_bug.py"])
check("ex3: zsup as shipped hangs at shutdown during a backoff; with the patch it does not",
      p.stdout == answer_block("ex3-answer.md"), p.stdout + p.stderr)
p = run(["./doc_sigmask.sh"])
check("doc: the mask is 0 for minisup and 0x14003 for minisup-nomask", p.stdout == answer_block("doc-answers.md"), p.stdout)
p = run(["python3", "-I", "challenge_accept.py"])
check("challenge: the patch adds the reopening and the old scenarios still pass", p.stdout == answer_block("challenge-usr1.md"), p.stdout + p.stderr)

# the chapter's own claims about the suite
p = run(["python3", "-I", "accept.py", "-q"], cwd=CH)
check("suite: the reference passes every scenario", p.returncode == 0, p.stdout[-300:])
p = run(["python3", "-I", "accept.py", "-q", "--sup", "zig-out/bin/minisup-nomask", "--prefix", "minisup"], cwd=CH)
check("suite: the build without the mask reset is rejected by sigterm-reaches-service only",
      p.returncode == 1 and p.stdout.count("FAIL") == 1 and "sigterm-reaches-service" in p.stdout, p.stdout[-300:])
p = run(["python3", "-I", "accept.py", "-q", "--sup", "alt/zsup", "--only", "stop-during-backoff"], cwd=CH)
check("suite: Chapter 15's zsup as shipped is rejected by stop-during-backoff", p.returncode == 1 and "FAIL  stop-during-backoff" in p.stdout, p.stdout[-300:])
p = run(["python3", "-I", "accept.py", "--list"], cwd=CH)
check("suite: 17 scenarios", p.stdout.startswith("17 scenarios"), p.stdout[:40])
sys.exit(1 if fails else 0)
