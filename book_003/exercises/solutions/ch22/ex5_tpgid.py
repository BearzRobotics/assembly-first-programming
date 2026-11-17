#!/usr/bin/env python3
"""ex5_tpgid.py ZISH - run `sleep 3` under an interactive zish on a pty and report who owns the terminal (ps: pgid and tpgid)."""
import os, pty, re, select, subprocess, sys, time, signal

zish = os.path.abspath(sys.argv[1])
pid, fd = pty.fork()
if pid == 0:
    os.execv(zish, [zish])

def rd(t=0.5):
    out = b""
    end = time.time() + t
    while time.time() < end:
        r, _, _ = select.select([fd], [], [], 0.1)
        if r:
            try:
                out += os.read(fd, 4096)
            except OSError:
                break
    return out

rd(0.8)
os.write(fd, b"sleep 3\n")
time.sleep(0.6)
ps = subprocess.run(["ps", "-o", "pid=,pgid=,tpgid=,stat=,comm=", "-p", str(pid), "--ppid", str(pid)], capture_output=True, text=True).stdout
rows = {}
for l in ps.strip().splitlines():
    f = l.split()
    rows[f[4]] = (int(f[0]), int(f[1]), int(f[2]), f[3])
os.write(fd, b"\x03")
rd(0.5)
os.write(fd, b"exit\n")
rd(0.5)
os.close(fd)
os.waitpid(pid, 0)
z, s = rows["zish"], rows["sleep"]
print(f"sleep: pgid == tpgid: {s[1] == s[2]}; zish: pgid == tpgid: {z[1] == z[2]}; sleep in the shell's group: {s[1] == z[1]}; sleep stat has +: {'+' in s[3]}")
