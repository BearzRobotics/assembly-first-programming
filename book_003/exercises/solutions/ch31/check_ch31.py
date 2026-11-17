#!/usr/bin/env python3
"""check_ch31.py: re-derive every answer of Chapter 31's exercises and the chapter's own claims. Needs `make` in the chapter
(zig-out/bin) and strace, GNU coreutils, groff. Usage: python3 -I check_ch31.py"""
import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.normpath(os.path.join(HERE, "..", "..", "..", "chapters", "31-project-unix-utility-suite"))
fails = 0


def run(cmd, cwd=HERE, **kw):
    return subprocess.run(cmd, cwd=cwd, capture_output=True, text=True, timeout=900, **kw)


def check(name, ok, detail=""):
    global fails
    print(("pass  " if ok else "FAIL  ") + name + ("" if ok else "  " + detail))
    fails += not ok


p = run(["python3", "-I", "ex1_reads.py"])
check("ex1: 17 reads, 16 writes for zcat; 26 writes with -n; cat reads 256 KiB at a time",
      "zcat     reads of the file: 17 (request sizes [65536]), writes to standard output: 16" in p.stdout
      and "zcat -n  reads of the file: 17 (request sizes [65536]), writes to standard output: 26" in p.stdout
      and "request sizes [262144]" in p.stdout, p.stdout + p.stderr)
p = run(["python3", "-I", "ex2_case.py"])
check("ex2: the tab case separates the broken zwc from the others, and the shipped suite has one such case",
      "reference        pass" in p.stdout and "coreutils (alt)  pass" in p.stdout and "broken           FAIL" in p.stdout
      and "['zwc ws']" in p.stdout, p.stdout + p.stderr)
p = run(["python3", "-I", "ex3_whitespace.py"])
check("ex3: GNU wc also treats byte 160 as white space", "only GNU        : [160]" in p.stdout, p.stdout + p.stderr)
p = run(["./ex4_gnu_head.sh"])
exp = open(os.path.join(HERE, "ex4-answer.md")).read()
block = re.search(r"```text\n(.*?)```", exp, re.S).group(1)
check("ex4: GNU head accepts negative counts and leaves the offset of a seekable standard input", p.stdout == block, p.stdout)
p = run(["./doc_getopt.sh"])
check("doc: POSIXLY_CORRECT makes cat treat a late -n as a file; zcat does not",
      "cat: -n: No such file or directory" in p.stdout and p.stdout.count("     1\ta") == 3
      and "stops as soon as a nonoption argument is encountered" in p.stdout, p.stdout + p.stderr)

b = run(["zig", "build"])
check("challenge: zuniq builds", b.returncode == 0, b.stderr[-300:])
t = run(["zig", "build", "test"])
check("challenge: zuniq unit tests", t.returncode == 0, t.stderr[-300:])
for label, args in (("fixed cases, reference", []), ("fixed cases, coreutils", ["--bin", "alt"]),
                    ("300 random cases, reference", ["--random", "300"]), ("300 random cases, coreutils", ["--random", "300", "--bin", "alt"])):
    p = run(["python3", "-I", "challenge_accept.py"] + args)
    check("challenge: " + label, p.returncode == 0, p.stdout[-300:])

# the chapter's own claims
for label, args in (("reference passes the fixed cases", []), ("coreutils implementation passes the fixed cases", ["--bin", "alt"]),
                    ("reference passes 200 random cases per tool", ["--random", "200"]),
                    ("coreutils implementation passes 200 random cases per tool", ["--random", "200", "--bin", "alt"])):
    p = run(["python3", "-I", "accept.py", "-q"] + args, cwd=CH)
    check("suite: " + label, p.returncode == 0, p.stdout[-300:])
env = dict(os.environ, ACCEPT_TIMEOUT="5")
p = run(["python3", "-I", "accept.py", "-q", "--bin", "broken", "--only", "zwc"], cwd=CH, env=env)
check("suite: the broken zwc is rejected", p.returncode == 1 and "zwc ws" in p.stdout, p.stdout[-200:])
p = run(["python3", "-I", "accept.py", "-q", "--bin", "broken", "--only", "zhead"], cwd=CH, env=env)
check("suite: the broken zhead is rejected", p.returncode == 1 and "zhead -n 3 lines" in p.stdout, p.stdout[-200:])
p = run(["python3", "-I", "check_man.py"], cwd=CH)
check("manual pages agree with --help", p.returncode == 0, p.stdout)
p = run(["python3", "-I", "accept.py", "--list"], cwd=CH)
check("suite: 113 fixed cases", "113 cases" in p.stdout, p.stdout)
sys.exit(1 if fails else 0)
