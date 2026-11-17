#!/usr/bin/env python3
"""Scenario tests for zsup, with real processes: restart policies, backoff, graceful stop and SIGKILL, reload, shutdown
order, daemon mode, a second supervisor, and a random sequence of start/stop/restart commands checked against a model.
`TEST_BREAK=1` changes one expectation: the run must then FAIL (the control)."""
import os, random, re, shutil, signal, subprocess, sys, tempfile, time

HERE = os.path.dirname(os.path.abspath(__file__))
BIN = os.path.join(HERE, "zig-out", "bin")
BREAK = bool(os.environ.get("TEST_BREAK"))
fails = []


def check(name, ok, detail=""):
    print(("pass  " if ok else "FAIL  ") + name + ("" if ok else "  " + str(detail)))
    if not ok: fails.append(name)


class Sup:
    def __init__(self, conf, *opts):
        self.dir = tempfile.mkdtemp(prefix="zsup-test-")
        self.conf, self.log, self.sock = f"{self.dir}/conf", f"{self.dir}/log", f"{self.dir}/ctl"
        open(self.conf, "w").write(conf.replace("@BIN@", BIN))
        self.p = subprocess.Popen([f"{BIN}/zsup", *opts, "--log", self.log, "--socket", self.sock, self.conf])
        for _ in range(500):
            if os.path.exists(self.sock): break
            time.sleep(0.02)

    def ctl(self, *args, timeout=15):
        r = subprocess.run([f"{BIN}/zsupctl", "--socket", self.sock, *args], capture_output=True, text=True, timeout=timeout)
        return r.returncode, r.stdout + r.stderr

    def wait(self, name, state, ms=5000):
        return self.ctl("wait", name, state, str(ms))[0] == 0

    def status(self):
        out = {}
        for line in self.ctl("status")[1].splitlines():
            f = line.split()
            if len(f) >= 4: out[f[0]] = (f[1], int(f[2].split("=")[1]), f[3].split("=")[1])
        return out

    def text(self):
        return open(self.log).read()

    def lines(self, name):
        return [re.sub(r"^\[ *\d+ms\] ", "", l) for l in self.text().splitlines() if re.match(rf"^(\[ *\d+ms\] )?(\[{name}\]|zsup: {name}:)", l)]

    def close(self):
        if self.p.poll() is None:
            self.ctl("shutdown")
            try: self.p.wait(timeout=15)
            except subprocess.TimeoutExpired: self.p.kill()
        shutil.rmtree(self.dir, ignore_errors=True)


def svc(*a): return f"{BIN}/svc " + " ".join(str(x) for x in a)


# 1. output capture: stdout and stderr both come back, line by line, tagged
s = Sup(f"[service noisy]\ncommand = @BIN@/svc noisy\nrestart = no\n[service tick]\ncommand = @BIN@/svc tick tick 3 30\nrestart = no\n")
s.wait("noisy", "stopped"); s.wait("tick", "stopped")
check("output: stdout and stderr lines are captured and tagged", "[noisy] this goes to standard output" in s.text() and "[noisy] this goes to standard error" in s.text(), s.text())
check("output: a service's lines keep their order", [l for l in s.lines("tick") if l.startswith("[tick]")] == ["[tick] tick tick 1", "[tick] tick tick 2", "[tick] tick tick 3"])
check("output: the last lines come before the exit report", s.lines("tick")[-2:] == ["zsup: tick: exited with status 0", "zsup: tick: not restarting (restart = no)"], s.lines("tick"))
s.close()

# 2. the restart policy: (policy, exit code) -> (number of starts, final state)
expect = {("no", 0): (1, "stopped"), ("no", 3): (1, "failed"), ("on-failure", 0): (1, "stopped"),
          ("on-failure", 3): (3, "failed"), ("always", 0): (3, "failed"), ("always", 3): (3, "failed")}
if BREAK: expect[("on-failure", 0)] = (3, "failed")          # the control: a wrong expectation must be caught
conf = "".join(f"[service {p.replace('-', '_')}_{c}]\ncommand = @BIN@/svc exit {c}\nrestart = {p}\nmax_restarts = 2\nbackoff_ms = 20\n" for (p, c) in expect)
s = Sup(conf)
for (p, c), (starts, final) in expect.items():
    name = f"{p.replace('-', '_')}_{c}"
    time.sleep(0.01)
    s.wait(name, final, 8000)
    n = sum(1 for l in s.lines(name) if l == f"zsup: {name}: started")
    check(f"policy {p}, exit {c}: {starts} start(s), then {final}", n == starts and s.status()[name][0] == final, (n, s.status().get(name)))
s.close()

# 3. a graceful service gets SIGTERM and finishes; a stubborn one is killed after stop_timeout_ms
s = Sup("[service polite]\ncommand = @BIN@/svc serve polite\n[service stubborn]\ncommand = @BIN@/svc stubborn stubborn\nstop_timeout_ms = 300\n")
time.sleep(0.4)
t0 = time.time(); s.ctl("stop", "stubborn"); s.wait("stubborn", "stopped"); dt = time.time() - t0
s.ctl("stop", "polite"); s.wait("polite", "stopped")
check("stop: SIGTERM is enough for a service that handles it", "[polite] polite: got SIGTERM, cleaning up" in s.lines("polite") and s.status()["polite"][2] == "exit(0)", s.lines("polite"))
check("stop: an unresponsive service is killed after the timeout", s.status()["stubborn"][2] == "signal(9)" and dt >= 0.3, (dt, s.status()))
s.close()

# 4. reload: add, remove, change; a broken file leaves everything as it was
s = Sup("[service a]\ncommand = @BIN@/svc serve a1\n[service b]\ncommand = @BIN@/svc serve b\n")
s.wait("a", "running"); s.wait("b", "running"); time.sleep(0.2)
open(s.conf, "w").write(f"[service a]\ncommand = {BIN}/svc serve a2\n[service c]\ncommand = {BIN}/svc serve c\n")
rc, out = s.ctl("reload")
time.sleep(0.5)
st = s.status()
check("reload: b is gone, c is running, a was restarted with the new command", rc == 0 and "b" not in st and st["c"][0] == "running" and "[a] a2 ready" in s.lines("a"), (st, s.lines("a")))
open(s.conf, "w").write(f"[service a]\ncommand = {BIN}/svc serve a3\nrestart = sometimes\n")
rc, out = s.ctl("reload")
check("reload: a broken file is refused with its line number, nothing changes", rc == 1 and "line 3: restart must be" in s.text() and "a3" not in s.text(), (rc, out))
s.close()

# 5. shutdown stops in reverse order, one at a time
s = Sup("".join(f"[service {n}]\ncommand = @BIN@/svc serve {n}\n" for n in ("one", "two", "three")))
for n in ("one", "two", "three"): s.wait(n, "running")
time.sleep(0.2)
s.ctl("shutdown"); s.p.wait(timeout=15)
order = re.findall(r"zsup: (\w+): stopping", s.text())
check("shutdown: services are stopped in reverse order of their start", order == ["three", "two", "one"], order)
check("shutdown: the supervisor exits 0", s.p.returncode == 0, s.p.returncode)
s.close()

# 6. the control socket: private, and a second supervisor is refused
s = Sup("[service x]\ncommand = @BIN@/svc serve x\n")
check("control socket: mode 700", oct(os.stat(s.sock).st_mode & 0o777) == "0o700", oct(os.stat(s.sock).st_mode))
r = subprocess.run([f"{BIN}/zsup", "--socket", s.sock, s.conf], capture_output=True, text=True, timeout=10)
check("a second supervisor on the same socket is refused", r.returncode == 1 and "another zsup is running" in r.stderr, r)
s.close()

# 7. daemon mode
d = tempfile.mkdtemp(prefix="zsup-daemon-")
open(f"{d}/conf", "w").write(f"[service x]\ncommand = {BIN}/svc serve x\n")
r = subprocess.run([f"{BIN}/zsup", "--daemon", "--pidfile", f"{d}/pid", "--log", f"{d}/log", "--socket", f"{d}/ctl", f"{d}/conf"], timeout=10)
for _ in range(250):
    if os.path.exists(f"{d}/pid") and os.path.exists(f"{d}/ctl"): break
    time.sleep(0.02)
pid = int(open(f"{d}/pid").read())
tty = subprocess.run(["ps", "-o", "tty=", "-p", str(pid)], capture_output=True, text=True).stdout.strip()
sid = int(subprocess.run(["ps", "-o", "sid=", "-p", str(pid)], capture_output=True, text=True).stdout)
check("daemon: the launcher returned 0; the daemon has no terminal and is not a session leader", r.returncode == 0 and tty == "?" and sid != pid, (r.returncode, tty, sid, pid))
subprocess.run([f"{BIN}/zsupctl", "--socket", f"{d}/ctl", "shutdown"], capture_output=True, timeout=10)
for _ in range(250):
    if not os.path.exists(f"/proc/{pid}"): break
    time.sleep(0.02)
check("daemon: shutdown removes the pid file and the process", not os.path.exists(f"/proc/{pid}") and not os.path.exists(f"{d}/pid"))
shutil.rmtree(d, ignore_errors=True)

# 8. random commands against a model: each command is followed by waiting for the state the model predicts
rng = random.Random(7)
names = ["p", "q", "r"]
s = Sup("".join(f"[service {n}]\ncommand = @BIN@/svc serve {n}\nstop_timeout_ms = 500\n" for n in names))
model = {n: "running" for n in names}
for n in names: s.wait(n, "running")
ok = True
for step in range(40):
    n, cmd = rng.choice(names), rng.choice(["start", "stop", "restart"])
    rc, out = s.ctl(cmd, n)
    if cmd == "start":
        if model[n] == "running": ok &= rc == 1                        # "already running" is an error reply
        else: ok &= rc == 0; model[n] = "running"
    elif cmd == "stop": ok &= rc == 0; model[n] = "stopped"
    else:
        if model[n] == "running": ok &= rc == 0
        else: ok &= rc == 0; model[n] = "running"
    time.sleep(0.05)
    if not s.wait(n, model[n], 5000):
        check(f"random commands: step {step} ({cmd} {n}) did not reach {model[n]}", False, s.status()); ok = False; break
check("random commands: 40 start/stop/restart commands, every state as the model says", ok and {k: v[0] for k, v in s.status().items()} == model, (s.status(), model))
s.close()

print("test_zsup:", "FAIL" if fails else "pass")
sys.exit(1 if fails else 0)
