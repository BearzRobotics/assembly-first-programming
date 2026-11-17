#!/usr/bin/env python3
"""Re-derives the answers of Chapter 15's exercises (the chapter and the solutions are built first)."""
import os, re, shutil, subprocess, sys, tempfile, time

HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.join(HERE, "..", "..", "..", "chapters", "15-services-and-process-supervision")
BIN = os.path.join(CH, "zig-out", "bin")
SBIN = os.path.join(HERE, "zig-out", "bin")
fails = 0


def check(name, ok, detail=""):
    global fails
    print(("pass  " if ok else "FAIL  ") + name + ("" if ok else "  " + str(detail)))
    if not ok: fails += 1


def run(cmd, **kw):
    p = subprocess.run(cmd, capture_output=True, text=True, timeout=180, **kw)
    return p.returncode, p.stdout + p.stderr


for d in (CH, HERE):
    r, out = run(["zig", "build"], cwd=d)
    if r: print(out); sys.exit(1)


class Sup:
    def __init__(self, bindir, conf, *opts, logname="log"):
        self.dir = tempfile.mkdtemp(prefix="zsup-sol-")
        self.bin = bindir
        self.sock, self.log = f"{self.dir}/ctl", f"{self.dir}/{logname}"
        open(f"{self.dir}/conf", "w").write(conf)
        self.conf = f"{self.dir}/conf"
        self.p = subprocess.Popen([f"{bindir}/zsup", *opts, "--log", self.log, "--socket", self.sock, self.conf])
        for _ in range(500):
            if os.path.exists(self.sock): break
            time.sleep(0.02)

    def ctl(self, *a):
        r = subprocess.run([f"{BIN}/zsupctl", "--socket", self.sock, *a], capture_output=True, text=True, timeout=20)
        return r.returncode, r.stdout + r.stderr

    def close(self):
        if self.p.poll() is None:
            self.ctl("shutdown")
            try: self.p.wait(timeout=15)
            except subprocess.TimeoutExpired: self.p.kill()
        shutil.rmtree(self.dir, ignore_errors=True)


def patched_chapter(patch):
    t = tempfile.mkdtemp(prefix="zsup-patched-")
    shutil.copytree(f"{CH}/src", f"{t}/src")
    shutil.copy(f"{CH}/build.zig", t)
    r, out = run(["patch", "-p1", "-i", f"{HERE}/{patch}"], cwd=t)
    r2, out2 = run(["zig", "build"], cwd=t) if r == 0 else (1, out)
    return t, r == 0 and r2 == 0, out + out2


# ex1
r, out = run([f"{SBIN}/ex1_childstat", "/bin/sh", "-c", "exit 7"])
check("ex1: exit status 7", out.strip() == "exited with status 7", out)
r, out = run([f"{SBIN}/ex1_childstat", "/bin/sh", "-c", "kill -9 $$"])
check("ex1: killed by signal 9", out.strip() == "killed by signal 9", out)

# ex2: the grandchild survives a plain stop and does not survive the group patch
def grandchild_after_stop(bindir):
    s = Sup(bindir, f"[service forker]\ncommand = {HERE}/forker.sh\n")
    for _ in range(100):
        if subprocess.run(["pgrep", "-f", "^sleep 31337$"], capture_output=True).returncode == 0: break
        time.sleep(0.05)
    s.ctl("stop", "forker"); s.ctl("wait", "forker", "stopped", "5000"); time.sleep(0.3)
    alive = subprocess.run(["pgrep", "-f", "^sleep 31337$"], capture_output=True).returncode == 0
    subprocess.run(["pkill", "-f", "^sleep 31337$"])
    s.close()
    return alive

check("ex2: with the unpatched supervisor the helper (grandchild) outlives the stop", grandchild_after_stop(BIN))
t, ok, out = patched_chapter("ex2-group.patch")
check("ex2: the group patch applies and builds", ok, out)
check("ex2: with kill(-pid) the helper is gone", ok and not grandchild_after_stop(f"{t}/zig-out/bin"))
shutil.rmtree(t, ignore_errors=True)

# ex3: reload changes the timeout, not the pid
s = Sup(BIN, f"[service s]\ncommand = {BIN}/svc stubborn s\nstop_timeout_ms = 5000\n")
time.sleep(0.3)
pid1 = re.search(r"pid=(\d+)", s.ctl("status", "-v")[1]).group(1)
open(s.conf, "w").write(f"[service s]\ncommand = {BIN}/svc stubborn s\nstop_timeout_ms = 200\n")
s.ctl("reload")
pid2 = re.search(r"pid=(\d+)", s.ctl("status", "-v")[1]).group(1)
t0 = time.time(); s.ctl("stop", "s"); s.ctl("wait", "s", "stopped", "4000"); dt = time.time() - t0
check("ex3: the pid did not change on reload, the new timeout applied (killed within ~200 ms, not 5 s)", pid1 == pid2 and dt < 2.5, (pid1, pid2, dt))
s.close()

# ex4
s = Sup(BIN, f"[service x]\ncommand = {BIN}/svc exit 3\nrestart = on-failure\nmax_restarts = 0\n")
s.ctl("wait", "x", "failed", "4000")
log = open(s.log).read()
check("ex4: max_restarts = 0 gives up at once, with one start", "giving up: 0 restarts within 10000 ms" in log and log.count("x: started") == 1, log)
s.close()

# ex5
r, out = run([f"{SBIN}/ex5_zombie"])
check("ex5: a zombie before wait4, gone after", out == "child state before wait4: Z (Z = zombie)\nchild state after wait4: gone\n", out)

# challenge: log rotation
t, ok, out = patched_chapter("challenge-rotate.patch")
check("challenge: the rotate patch applies and builds", ok, out)
if ok:
    s = Sup(f"{t}/zig-out/bin", f"[service t]\ncommand = {BIN}/svc tick t 100 50\nrestart = no\n", logname="zsup.log")
    time.sleep(0.4)
    os.rename(s.log, s.log + ".1")
    r, out = s.ctl("rotate")
    time.sleep(0.4)
    new, old = open(s.log).read(), open(s.log + ".1").read()
    check("challenge: after rotate the new file has the reopen line and later output, the old one has neither",
          "zsup: log file reopened" in new and "[t] t tick" in new and "log file reopened" not in old and r == 0, (r, out, new[:200]))
    s.close()
shutil.rmtree(t, ignore_errors=True)

# doc
r, out = run([f"{SBIN}/doc_pidfd"])
check("doc: pidfd readable only after the exit, until reaped; ESRCH after", out == "right after the fork, pidfd readable: false\nwithin 3 s, pidfd readable: true\nstill readable before the wait4: true\npidfd_send_signal after the process is gone: SRCH\n", out)

print("check_ch15:", "FAIL" if fails else "pass")
sys.exit(1 if fails else 0)
