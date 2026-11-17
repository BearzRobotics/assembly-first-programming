#!/usr/bin/env python3
"""check_ch07.py - check the Chapter 7 exercise answers against the programs. Run after `make` in chapters/07-static-analysis (it needs the Ghidra project)."""
import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.join(HERE, "..", "..", "..", "chapters", "07-static-analysis")
bad = 0


def sh(cmd, **kw):
    return subprocess.run(cmd, shell=True, cwd=CH, capture_output=True, text=True, timeout=600, **kw)


def check(ok, what):
    global bad
    print(("pass  " if ok else "FAIL  ") + what)
    bad += not ok


# ex1: TALLY_AUDIT, on standard error only, only when set
base = sh("out/tally-stripped -q -t 1 samples/scores.txt")
aud = sh("TALLY_AUDIT=1 out/tally-stripped -q -t 1 samples/scores.txt")
check(base.stderr == "" and aud.stdout == base.stdout and aud.stderr == "audit: read 6, skipped 1\n",
      "ex1: TALLY_AUDIT adds 'audit: read 6, skipped 1' on standard error and changes nothing else")
check("getenv" in sh("python3 -I imports.py out/tally-stripped").stdout and "TALLY_AUDIT" in sh("strings -a out/tally-stripped").stdout,
      "ex1: the evidence (getenv imported, TALLY_AUDIT in the strings) is there")
# ex2
check(sh("out/tally-stripped -t 2 samples/scores.txt").stdout == "best 2 of 6 scores:\n1. margaret 99\n2. grace 97\n", "ex2: the predicted output is the real output")
# ex3 .. ex5 use the Ghidra project
sh("./gh.sh run curl-stripped ReDefineFunction 0x10dda0 main")
f = sh("./gh.sh run curl-stripped ReFuncForString Protocols: | sort -u").stdout.strip()
check(f == "0011e5b0 656 FUN_0011e5b0", "ex3: 'Protocols:' is used by exactly one function, at 0x11e5b0, 656 bytes")
check("tool_version_info" in sh("python3 -I keymap.py 0x11e5b0").stdout, "ex3: the answer key calls it tool_version_info")
g = sh("./gh.sh run curl-stripped ReCallGraph 0x10dda0 1").stdout.splitlines()[1:]
callees = [(l.split()[0], l.split()[1]) for l in g if "[import]" not in l]
check(sorted(l.split()[2] for l in g if "[import]" in l) == ["fcntl", "open", "signal"], "ex4: main also calls three library functions: fcntl, open and signal")
check(callees == [("00113e30", "196"), ("00113f00", "243"), ("0011f7e0", "226"), ("00122550", "2357"), ("001273d0", "19")],
      "ex4: main has exactly the five callees of its own listed in the table")
names = sh("python3 -I keymap.py 0x113e30 0x113f00 0x11f7e0 0x122550 0x1273d0").stdout
check(all(n in names for n in ("globalconf_init", "globalconf_free", "errorf", "operate", "tool_init_stderr")), "ex4: the answer-key names match the table")
top = sh("./gh.sh run curl-stripped ReListFunctions | sort -k2 -n -r | head -3").stdout.split("\n")
check([(l.split()[0], l.split()[1]) for l in top if l] == [("00119410", "18785"), ("0010e1c0", "11240"), ("00176470", "6795")],
      "ex5: the three largest functions are 0x119410, 0x10e1c0 and 0x176470")
keys = sh("python3 -I keymap.py 0x119410 0x10e1c0 0x176470").stdout
check("getparameter" in keys and "config2setopts" in keys and "http_rw_hd" in keys, "ex5: the answer-key names match")
# ex6
imp = sh("python3 -I imports.py out/curl-stripped network processes environment").stdout
check("socket" in imp and "connect" in imp and "getpwuid" in imp and re.search(r"processes\s+sigaction signal$", imp, re.M) is not None
      and not re.search(r"\b(fork|execve|system|popen)\b", imp), "ex6: sockets and getpwuid imported; no fork/exec/system/popen")
# challenge
plain = sh("printf 'sweep\\nquit\\n' | out/relay-stripped").stdout
maint = sh("printf 'sweep\\nquit\\n' | out/relay-stripped --maintenance").stdout
check(plain == "relay ready (ping, echo TEXT, quit)\n?\nbye\n" and maint == "relay ready (ping, echo TEXT, quit)\nsweep complete: 7 files removed\nbye\n",
      "challenge: 'sweep' is unknown normally and works with --maintenance")
imps = sh("python3 -I imports.py out/relay-stripped").stdout
check(not re.search(r"\b(unlink|remove|rmdir)\b", imps), "challenge: relay imports nothing that could delete files")
dec = sh("./gh.sh run relay-stripped ReDecompile 0x1011e9").stdout
check('"--maintenance"' in dec and '"sweep"' in dec, "challenge: the decompiler shows both strings in main")
# doc
check("no symbols" in sh("nm out/tally-stripped").stderr + sh("nm out/tally-stripped").stdout and "U fgets@GLIBC" in sh("nm -D out/tally-stripped").stdout,
      "doc: nm says no symbols for the stripped file, and nm -D lists the imports")
print("pass" if not bad else f"{bad} FAILED")
sys.exit(1 if bad else 0)
