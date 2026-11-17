#!/usr/bin/env python3
"""Re-derives the answers of Chapter 13's exercises. Builds the chapter and the solutions, starts servers on ports
19505-19512 (the chapter's own demos use 19501-19504 and 19530-19531), and compares with the stored answers."""
import os, re, shutil, subprocess, sys, tempfile, time

HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.join(HERE, "..", "..", "..", "chapters", "13-networking")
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


def start(cmd):
    p = subprocess.Popen(cmd, stdout=subprocess.PIPE, text=True)
    line = p.stdout.readline()
    assert "listening" in line, line
    return p


for d in (CH, HERE):
    r, out = run(["zig", "build"], cwd=d)
    if r: print(out); sys.exit(1)

# ex1
r, out = run([f"{BIN}/addr", "192.168.1.20:8080"])
check("ex1: sockaddr_in bytes", "02 00 1f 90 c0 a8 01 14 00 00 00 00 00 00 00 00" in out, out)

# ex2
p = start([f"{SBIN}/udp_echo", "serve", "19505"])
r, out = run([f"{SBIN}/udp_echo", "client", "19505", "a", "bb", "ccc"])
p.kill(); p.wait()
check("ex2: three datagrams, three echoes", out == "echo: a\necho: bb\necho: ccc\n", out)

# ex3
d = start([f"{BIN}/dnsd", "19506"])
r, out = run([sys.executable, "-I", f"{HERE}/ex3_dns_hex.py", "19506"])
d.kill(); d.wait()
flat = re.sub(r"^[0-9a-f]{4}  ", "", out, flags=re.M).replace("\n", " ")
check("ex3: ttl 300 and 10.1.2.4 at the offsets of the answer", "00 00 01 2c 00 04 0a 01 02 04" in flat and flat.split().index("c0") == 35, out)
check("ex3: the stored hexdump is the real one", open(f"{HERE}/ex3-answer.md").read().count(out.strip()) == 1)

# ex4
r, out = run([f"{SBIN}/fill"])
m = re.search(r"after (\d+) bytes", out)
check("ex4: send returns EAGAIN after 100 KB .. 64 MiB", bool(m) and 100_000 < int(m.group(1)) < 64 * 2**20, out)

# ex5
with tempfile.TemporaryDirectory() as t:
    shutil.copytree(os.path.join(CH, "src"), os.path.join(t, "src"))
    shutil.copy(os.path.join(CH, "build.zig"), t)
    r, out = run(["patch", "-p1", "-i", f"{HERE}/ex5-reverse.patch"], cwd=t)
    check("ex5: the patch applies", r == 0, out)
    r, out = run(["zig", "build"], cwd=t)
    check("ex5: the patched chapter builds", r == 0, out)
    s = start([f"{t}/zig-out/bin/framed", "19507", "--max", "1"])
    r, out = run([f"{t}/zig-out/bin/znet", "frame", "127.0.0.1", "19507", "R", "abc", "R", "", "E", "x"])
    s.wait(timeout=10)
    check("ex5: R reverses (and R with no argument is fine)", out == "<- ok cba\n<- ok \n<- ok x\n", out)

# challenge: relay between znet tcp and znet serve
s = start([f"{BIN}/znet", "serve", "19508", "--max", "1"])
rl = start([f"{SBIN}/relay", "19509", "19508", "--max", "1"])
r, out = run([f"{BIN}/znet", "tcp", "127.0.0.1", "19509", "--bytes", "3000000"])
check("challenge: 3,000,000 bytes through the relay, no mismatch, half-close passed on",
      "sent 3000000 bytes, received 3000000 bytes, mismatches 0" in out, out)
for pr in (s, rl): pr.wait(timeout=10)
s = start([f"{BIN}/znet", "serve", "19510", "--max", "1"])
rl = start([f"{SBIN}/relay", "19511", "19510", "--max", "1"])
r, out = run([f"{BIN}/znet", "tcp", "127.0.0.1", "19511", "hello"])
check("challenge: a short text through the relay", out == "hello\n", out)
for pr in (s, rl): pr.wait(timeout=10)

# doc
r, out = run([f"{SBIN}/doc_trunc"])
check("doc: MSG_TRUNC returns the real length", out.strip() == "buffer 1 byte, datagram 6 bytes, recv with MSG_TRUNC returned 6", out)

print("check_ch13:", "FAIL" if fails else "pass")
sys.exit(1 if fails else 0)
