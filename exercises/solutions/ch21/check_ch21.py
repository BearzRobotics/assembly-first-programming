#!/usr/bin/env python3
"""check_ch21.py - build and check the Chapter 21 exercise solutions (run from anywhere)."""
import os, shutil, subprocess, sys, tempfile
HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.abspath(os.path.join(HERE, "..", "..", "..", "projects", "ose-character-manager"))
fails = 0
def check(ok, what, extra=""):
    global fails
    print(("pass  " if ok else "FAIL  ") + what + ("" if ok else "\n    " + extra)); fails += not ok
def sh(cmd, **kw): return subprocess.run(cmd, capture_output=True, timeout=120, **kw)
def stage_copy(patch=None):
    tmp = tempfile.mkdtemp()
    shutil.copytree(os.path.join(PROJ, "lib"), tmp + "/lib")
    shutil.copytree(os.path.join(PROJ, "ch21-final"), tmp + "/stage", ignore=shutil.ignore_patterns("character", "character_*", "*.o", "__pycache__"))
    if patch:
        p = sh(["patch", "-p1", "-d", tmp + "/stage", "-i", os.path.join(HERE, patch)])
        check(p.returncode == 0, f"{patch} applies cleanly", p.stdout.decode() + p.stderr.decode())
    p = sh(["make", "-s", "character", "character_debug"], cwd=tmp + "/stage")
    check(p.returncode == 0, "the patched stage builds", p.stderr.decode())
    return tmp + "/stage"

stage = os.path.join(PROJ, "ch21-final")
sh(["make", "-s", "character"], cwd=stage)
prog = os.path.join(stage, "character")

# ex1
p = sh([prog, "--", "--help"], input=b"q\n")
check(p.returncode == 1 and b"Could not read --help: No such file or directory." in p.stdout and p.stderr == b"character: cannot start with --help\n",
      "ex1: after '--', '--help' is a FILE name: status 1, no such file", repr(p))
# ex2
sys.path.insert(0, os.path.join(stage, "tour"))
import memmap
_, _, v0 = memmap.snapshot(prog, [])
_, _, v1 = memmap.snapshot(prog, ["7", "Pip"])
check(v0["party"][2:4] == (4, 4) and v1["party"][2:4] == (5, 8) and v1["party"][1] & 0xfff == 0x010,
      "ex2: the fifth character doubles the capacity 4 -> 8 and the storage is a new block (pointer ends in 0x010)", f"{v0['party']} {v1['party']}")
# ex3
import callgraph
funcs, calls, _ = callgraph.parse()
check(sorted(f for f, cs in calls.items() if "vec_free" in cs) == ["_start", "load_path", "save_party"],
      "ex3: vec_free is called from _start, load_path and save_party")
# ex4: the planted leak on the rejected-file path
s4 = stage_copy("ex4-leak-rejected.patch")
p = sh([sys.executable, "-I", os.path.join(stage, "tests", "check_leaks.py"), os.path.join(s4, "character"), "20"], cwd=stage)
check(p.returncode == 1 and b"rejected.ini" in p.stdout, "ex4: check_leaks.py reports the leak, in the session that loads rejected.ini", p.stdout.decode()[-300:])
# challenge: --list
s5 = stage_copy("challenge-list.patch")
p = sh([os.path.join(s5, "character"), "--list"])
check(p.returncode == 0 and p.stdout.startswith(b"1. Brannoc Thistledown (level 1)  <- current\n2. Isolde Verrane (level 2)\n") and b"> " not in p.stdout,
      "challenge: --list prints the party without the menu", repr(p.stdout))
tmp = tempfile.mkdtemp(); f = tmp + "/p.ini"
sh([prog], input=f"7\nZed\ns\n{f}\nq\n".encode())
p = sh([os.path.join(s5, "character"), "--list", f])
check(p.returncode == 0 and b"5. Zed (level 1)" in p.stdout and b"Loaded 5" in p.stdout, "challenge: --list FILE lists the loaded party", repr(p.stdout))
p = sh([os.path.join(s5, "character"), "--list", tmp + "/missing"])
check(p.returncode == 1, "challenge: --list with a missing file: status 1", repr(p))
sys.exit(1 if fails else 0)
