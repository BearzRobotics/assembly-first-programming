#!/usr/bin/env python3
"""check_leaks.py - audit: when the program ends, has it given back every block it took and closed every file it opened?
strace records every mmap/munmap (the allocator's only system calls, lib/heap_functions.inc) and every open/close.
A block that was mapped and never unmapped is a leak; so is a descriptor that was opened and never closed.
Runs the session tests, two loads of bad files, and random sessions of add/remove/undo/save/load (the commands that allocate).
HISTORY: the first version loaded only good files and missing files, and did NOT notice a planted leak on the 'rejected file' path;
the two bad-file sessions above were added after that was found (Chapter 26, exercise 4)."""
import glob, os, random, re, subprocess, sys, tempfile
prog = os.path.abspath(sys.argv[1])
work = tempfile.mkdtemp()
fails = 0
def audit(data, label):
    global fails
    p = subprocess.run(["strace", "-f", "-e", "trace=mmap,munmap,mremap,open,openat,close", "-o", work + "/trace", prog],
                       input=data, capture_output=True, timeout=30)
    live = {}; fds = set(); opened = 0
    for line in open(work + "/trace"):
        m = re.match(r"(?:\d+\s+)?mmap\(NULL, (\d+), .*MAP_ANONYMOUS.* = (0x[0-9a-f]+)", line)
        if m: live[m.group(2)] = int(m.group(1)); continue
        m = re.match(r"(?:\d+\s+)?munmap\((0x[0-9a-f]+), (\d+)\) += 0", line)
        if m: live.pop(m.group(1), None); continue
        if "mremap(" in line: print("note: mremap used:", line.strip())
        m = re.match(r"(?:\d+\s+)?(?:open|openat)\(.* = (\d+)$", line)
        if m: fds.add(m.group(1)); opened += 1; continue
        m = re.match(r"(?:\d+\s+)?close\((\d+)\) += 0", line)
        if m: fds.discard(m.group(1))
    if live or fds:
        fails += 1
        print(f"FAIL  {label}: {len(live)} block(s) not unmapped ({sum(live.values())} bytes), descriptors still open: {sorted(fds)}")
    return opened
files = sorted(glob.glob("tests/*.in")); total = 0
for f in files:
    total += audit(open(f, "rb").read(), f)
# Files that are rejected part-way through (after one character has been built) or that are empty: the error paths of load_path.
rej = os.path.join(work, "rejected.ini")
open(rej, "w").write("format=1\n[character]\nname=A\nclass=Fighter\nlevel=1\nxp=0\nhp=1\nhp_max=1\nstr=10\nint=10\nwis=10\ndex=10\ncon=10\ncha=10\n[character]\nname=B\n")
empty = os.path.join(work, "empty.ini"); open(empty, "w").write("# nothing\n")
for path in (rej, empty):
    total += audit(f"l\n{path}\nq\n".encode(), "a session that loads " + os.path.basename(path))
r = random.Random(5)
for i in range(int(sys.argv[2]) if len(sys.argv) > 2 else 100):
    names = [os.path.join(work, "s%d.txt" % r.randint(0, 2)).encode(), b"/nonexistent/x", rej.encode(), empty.encode()]
    lines = []
    for _ in range(r.randint(5, 60)):
        c = r.choice([b"7", b"7", b"r", b"u", b"s", b"l", b"8", b"9", b"x", b"3", b"2"])
        lines.append(c)
        if c == b"7": lines += [b"N%d" % r.randint(0, 99), b"1", b"10", b"10", b"10", b"10", b"10", b"10"]
        elif c in (b"s", b"l"): lines.append(r.choice(names))
        elif c == b"r": lines.append(b"N%d" % r.randint(0, 99))
        elif c == b"9": lines.append(b"%d" % r.randint(0, 6))
    lines.append(b"q")
    total += audit(b"\n".join(lines) + b"\n", f"random session {i}")
print(("pass " if not fails else "FAIL ") + f" {len(files)} session tests and the random sessions: every mapping unmapped, every file closed ({total} files opened in all)")
sys.exit(1 if fails else 0)
