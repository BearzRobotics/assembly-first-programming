#!/usr/bin/env python3
"""Re-derives the answers of Chapter 14's exercises (the chapter and the solutions are built first)."""
import os, re, shutil, subprocess, sys, tempfile, time

HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.join(HERE, "..", "..", "..", "chapters", "14-interprocess-communication")
BIN = os.path.join(CH, "zig-out", "bin")
SBIN = os.path.join(HERE, "zig-out", "bin")
fails = 0


def check(name, ok, detail=""):
    global fails
    print(("pass  " if ok else "FAIL  ") + name + ("" if ok else "  " + detail))
    if not ok: fails += 1


def run(cmd, **kw):
    p = subprocess.run(cmd, capture_output=True, text=True, timeout=120, **kw)
    return p.returncode, p.stdout + p.stderr


for d in (CH, HERE):
    r, out = run(["zig", "build"], cwd=d)
    if r: print(out); sys.exit(1)

# ex1
r, out = run([f"{SBIN}/ex1_pipesz"])
m = re.search(r"now (\d+), filled (\d+)", out)
maxsz = int(open("/proc/sys/fs/pipe-max-size").read())
check("ex1: a pipe resized by F_SETPIPE_SZ holds what it says", bool(m) and m.group(1) == m.group(2) and (int(m.group(1)) == 1 << 20 or maxsz < 1 << 20), out)

# ex2
r, out = run([f"{BIN}/pipeline", "printf", "b\na\nb\n", "--", "sort", "--", "uniq", "-c"])
check("ex2: three-stage pipeline", out.split() == ["1", "a", "2", "b"], out)
with tempfile.TemporaryDirectory() as t:
    os.makedirs(f"{t}/src")
    for f in ("pipeline.zig", "sys.zig"): shutil.copy(f"{CH}/src/{f}", f"{t}/src/{f}")
    r, out = run(["patch", "-p1", "-i", f"{HERE}/ex2-leaky.patch"], cwd=t)
    check("ex2: the leaky patch applies", r == 0, out)
    r, out = run(["zig", "build-exe", "-femit-bin=leaky", "src/pipeline.zig"], cwd=t)
    check("ex2: the leaky pipeline builds", r == 0, out)
    r, out = run(["timeout", "3", f"{t}/leaky", "printf", "b\na\nb\n", "--", "sort", "--", "uniq", "-c"])
    check("ex2: without the parent's closes the pipeline hangs (timeout status 124)", r == 124, f"{r} {out}")

# ex3: two unrelated processes
with tempfile.TemporaryDirectory() as t:
    open(f"{t}/data.txt", "w").write("the secret contents")
    rcv = subprocess.Popen([f"{SBIN}/ex3_recv", f"{t}/s.sock"], stdout=subprocess.PIPE, text=True)
    assert "listening" in rcv.stdout.readline()
    r, out = run([f"{SBIN}/ex3_send", f"{t}/s.sock", f"{t}/data.txt"])
    rest = rcv.stdout.read(); rcv.wait(timeout=10)
    check("ex3: descriptor received by an unrelated process", "the file says: the secret contents" in rest and r == 0, rest + out)

# ex4
r, out = run([f"{SBIN}/ex4_mqfull"])
m = re.match(r"(\d+) messages accepted, then EAGAIN; /proc/sys/fs/mqueue/msg_max says (\d+)", out)
check("ex4: a default queue holds msg_max messages", bool(m) and m.group(1) == m.group(2) == open("/proc/sys/fs/mqueue/msg_max").read().strip(), out)

# ex5
r, out = run([f"{SBIN}/ex5_selfpipe"])
check("ex5: three signals, three reports from the main loop", out.count("main loop: signal") == 3, out)

# challenge
r, out = run([f"{SBIN}/ring"])
check("challenge: 2,000,000 values through the ring, sum matches", "2000000 values through a 1024-slot ring, sum matches: true" in out, out)
for i in range(3):
    r, out = run([f"{SBIN}/ring"])
    check(f"challenge: repeat {i + 1}", "sum matches: true" in out, out)

# doc
r, out = run([f"{SBIN}/doc_atomic"])
check("doc: 4096-byte pipe writes are atomic", out.strip() == "4000 records of 4096 bytes read, 0 of them mixed", out)

print("check_ch14:", "FAIL" if fails else "pass")
sys.exit(1 if fails else 0)
