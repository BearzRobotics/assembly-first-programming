#!/usr/bin/env python3
"""accept.py: acceptance tests for Project 2, a process supervisor. They run ANY supervisor that has the command line and the
log format of README section 32.2:

    SUPERVISOR --log LOGFILE CONFIG          (SIGHUP reloads CONFIG; SIGTERM or SIGINT stops everything)

    python3 accept.py                         test ./zig-out/bin/minisup
    python3 accept.py --sup PATH              test another supervisor (its messages begin with its file name and a colon, or --prefix NAME)
    python3 accept.py --only NAME             one scenario        python3 accept.py --list     the scenarios
    python3 accept.py -q                      print only failures and the summary

Each scenario writes a configuration and a few small service scripts into a fresh directory, starts the supervisor in its own process
group, watches the log and the processes, and judges what it sees: the lines of the log, the exit status, whether processes are
left behind. Nothing is judged by timing alone: a scenario waits for a line to appear (with a limit) instead of sleeping.
Services are /bin/sh scripts that print one line and wait; they need nothing but sh and sleep."""
import argparse
import os
import re
import signal
import subprocess
import sys
import tempfile
import time

HERE = os.path.dirname(os.path.abspath(__file__))
LIMIT = float(os.environ.get("ACCEPT_TIMEOUT", "8"))      # how long a scenario waits for any one thing

SERVE = """#!/bin/sh
echo "$1 ready pid $$"
trap 'echo "$1 terminating"; exit 0' TERM
while :; do sleep 0.05; done
"""
CRASH = """#!/bin/sh
echo "crash starting"
sleep 0.05
exit ${1:-3}
"""
STUBBORN = """#!/bin/sh
echo "$1 ready pid $$"
trap '' TERM
while :; do sleep 0.05; done
"""
CHATTER = """#!/bin/sh
i=0
while [ $i -lt 150 ]; do echo "$1 line $i abcdefghijklmnopqrstuvwxyz0123456789"; i=$((i+1)); done
echo "$1 done"
sleep 30
"""
ONCE = """#!/bin/sh
echo "$1 ready pid $$"
exit 0
"""
ECHOES = """#!/bin/sh
echo "to out"
echo "to err" >&2
printf 'no newline at the end'
"""
STDIN = """#!/bin/sh
read x
echo "stdin gave EOF, x=[$x]"
sleep 30
"""
SCRIPTS = {"serve.sh": SERVE, "crash.sh": CRASH, "stubborn.sh": STUBBORN, "chatter.sh": CHATTER, "once.sh": ONCE,
           "echoes.sh": ECHOES, "stdin.sh": STDIN}


class Fail(Exception):
    pass


def expect(cond, msg):
    if not cond:
        raise Fail(msg)


class Sup:
    """One running supervisor and the directory it works in."""

    def __init__(self, binary, tmp, config, prefix=None):
        self.binary, self.tmp = binary, tmp
        self.prefix = prefix or os.path.basename(binary)
        for name, text in SCRIPTS.items():
            with open(os.path.join(tmp, name), "w") as f:
                f.write(text)
        self.conf, self.logp = os.path.join(tmp, "conf"), os.path.join(tmp, "log")
        self.write_config(config)
        self.proc = None

    def sh(self, name, *args):
        """The `command =` text for one of the scripts."""
        return "/bin/sh " + os.path.join(self.tmp, name) + "".join(" " + a for a in args)

    def write_config(self, text):
        with open(self.conf, "w") as f:
            f.write(text)

    def start(self):
        self.proc = subprocess.Popen([self.binary, "--log", self.logp, self.conf], cwd=self.tmp, stdin=subprocess.DEVNULL,
                                     stdout=subprocess.DEVNULL, stderr=open(os.path.join(self.tmp, "stderr"), "w"),
                                     start_new_session=True)
        return self

    def log(self):
        try:
            return open(self.logp, errors="replace").read()
        except FileNotFoundError:
            return ""

    def until(self, pattern, count=1, timeout=None, why=""):
        """Wait until `pattern` (a regular expression, multi-line) matches `count` times in the log."""
        end = time.time() + (timeout or LIMIT)
        while time.time() < end:
            if len(re.findall(pattern, self.log(), re.M)) >= count:
                return
            if self.proc.poll() is not None and len(re.findall(pattern, self.log(), re.M)) < count:
                break
            time.sleep(0.02)
        raise Fail(f"waited {timeout or LIMIT:.0f} s for {count} x /{pattern}/{(' (' + why + ')') if why else ''}; the log is:\n" + indent(self.log()))

    def lines(self):
        return self.log().splitlines()

    def event(self, text):
        return re.escape(self.prefix + ": ") + text

    def pids(self, name):
        return [int(m) for m in re.findall(rf"^\[{name}\] {name} ready pid (\d+)$", self.log(), re.M)]

    def send(self, sig):
        os.kill(self.proc.pid, sig)

    def stop(self, sig=signal.SIGTERM, timeout=None):
        """Send the stop signal and wait for the supervisor to exit; returns its status."""
        self.send(sig)
        try:
            return self.proc.wait(timeout or LIMIT + 4)
        except subprocess.TimeoutExpired:
            raise Fail("the supervisor did not exit after the stop signal; log:\n" + indent(self.log()))

    def cleanup(self):
        """Kill everything left in the supervisor's process group and any process that runs our scripts; return their count."""
        leaked = 0
        if self.proc and self.proc.poll() is None:
            leaked += 1
        try:
            os.killpg(self.proc.pid, signal.SIGKILL)
        except (ProcessLookupError, PermissionError, AttributeError):
            pass
        out = subprocess.run(["pgrep", "-f", self.tmp + "/"], capture_output=True, text=True).stdout.split()
        for p in out:
            if int(p) != os.getpid():
                leaked += 1
                try:
                    os.kill(int(p), signal.SIGKILL)
                except ProcessLookupError:
                    pass
        if self.proc:
            self.proc.wait()
        return leaked


def indent(text):
    return "\n".join("      | " + l for l in text.splitlines()[-40:])


def position(log, pattern):
    m = re.search(pattern, log, re.M)
    return m.start() if m else -1


def in_order(sup, patterns):
    """Each pattern must match a line, and after the line the previous pattern matched."""
    log = sup.log()
    at = 0
    for p in patterns:
        m = re.compile(p, re.M).search(log, at)
        expect(m, f"no line matching /{p}/ after the previous one; the log is:\n" + indent(log))
        at = m.end()


def pid_alive(pid):
    try:
        os.kill(pid, 0)
    except ProcessLookupError:
        return False
    return not zombie(pid)


def zombie(pid):
    try:
        return open(f"/proc/{pid}/stat").read().rsplit(") ", 1)[1].split()[0] == "Z"
    except (FileNotFoundError, ProcessLookupError):
        return False


# ---- the scenarios --------------------------------------------------------------------------------------------------

def three_services(s):
    return "\n".join(f"[service {n}]\ncommand = {s.sh('serve.sh', n)}\n" for n in ("db", "app", "web"))


def sc_start_and_stop_order(s):
    """Services start in the order of the file and stop in the reverse order; the exit status is 0 and no process is left."""
    s.write_config(three_services(s))
    s.start()
    s.until(r"^\[web\] web ready", why="all three services should start")
    p = s.prefix
    in_order(s, [s.event("db: started"), s.event("app: started"), s.event("web: started")])
    expect(s.stop() == 0, "the exit status after SIGTERM must be 0")
    in_order(s, [s.event("web: stopping \\(SIGTERM\\)"), s.event("app: stopping \\(SIGTERM\\)"), s.event("db: stopping \\(SIGTERM\\)")])
    expect(s.lines()[-1] == f"{p}: all services stopped, bye", "the last line must be '" + p + ": all services stopped, bye'; got: " + s.lines()[-1])
    for n in ("db", "app", "web"):
        expect(re.search(rf"^\[{n}\] {n} terminating$", s.log(), re.M), f"{n} never saw SIGTERM (an inherited signal mask?)")
        expect(re.search(s.event(f"{n}: exited with status 0"), s.log(), re.M), f"no 'exited with status 0' for {n}")


def sc_output(s):
    """Standard output and error of a service become `[name] line` lines; a last line without a newline is kept."""
    s.write_config(f"[service e]\ncommand = {s.sh('echoes.sh')}\nrestart = no\n")
    s.start()
    s.until(r"^\[e\] no newline at the end$")
    log = s.log()
    for line in ("[e] to out", "[e] to err", "[e] no newline at the end"):
        expect(line in log.splitlines(), f"missing log line {line!r}")
    s.stop()


def sc_lines_whole(s):
    """Two chatty services write 150 lines each at once: every log line is whole, and each service's lines keep their order."""
    s.write_config(f"[service a]\ncommand = {s.sh('chatter.sh', 'a')}\n\n[service b]\ncommand = {s.sh('chatter.sh', 'b')}\n")
    s.start()
    s.until(r"^\[a\] a done$")
    s.until(r"^\[b\] b done$")
    ok = re.compile(rf"^(\[[ab]\] [ab] line \d+ abcdefghijklmnopqrstuvwxyz0123456789|\[[ab]\] [ab] done|{re.escape(s.prefix)}: .*)$")
    bad = [l for l in s.lines() if not ok.match(l)]
    expect(not bad, "torn or foreign log lines: " + repr(bad[:3]))
    for n in "ab":
        nums = [int(m) for m in re.findall(rf"^\[{n}\] {n} line (\d+) ", s.log(), re.M)]
        expect(nums == list(range(150)), f"service {n}: its 150 lines are not all there, once, in order (got {len(nums)})")
    s.stop()


def sc_restart_on_failure(s):
    """on-failure: the delay doubles (50, 100 ms) and after max_restarts the service is given up on, while others go on."""
    s.write_config(f"[service crashy]\ncommand = {s.sh('crash.sh', '3')}\nrestart = on-failure\nmax_restarts = 2\nbackoff_ms = 50\n\n"
                   f"[service steady]\ncommand = {s.sh('serve.sh', 'steady')}\n")
    s.start()
    s.until(s.event("crashy: giving up: 2 restarts within \\d+ ms"), why="two restarts, then give up")
    in_order(s, [s.event("crashy: started"), s.event("crashy: exited with status 3"), s.event("crashy: restarting in 50 ms"),
                 s.event("crashy: started"), s.event("crashy: exited with status 3"), s.event("crashy: restarting in 100 ms"),
                 s.event("crashy: started"), s.event("crashy: exited with status 3"), s.event("crashy: giving up")])
    expect(len(re.findall(s.event("crashy: started"), s.log())) == 3, "crashy must have been started exactly 3 times")
    expect(pid_alive(s.pids("steady")[0]), "the other service must still be running")
    s.stop()


def sc_restart_no(s):
    """restart = no: one run, one report, no restart."""
    s.write_config(f"[service once]\ncommand = {s.sh('crash.sh', '3')}\nrestart = no\n")
    s.start()
    s.until(s.event("once: not restarting \\(restart = no\\)"))
    expect(not re.search(s.event("once: restarting in"), s.log()), "restart = no must never restart")
    expect(len(re.findall(s.event("once: started"), s.log())) == 1, "started more than once")
    s.stop()


def sc_restart_always(s):
    """restart = always: even a clean exit (status 0) is followed by a restart."""
    s.write_config(f"[service loop]\ncommand = {s.sh('once.sh', 'loop')}\nrestart = always\nmax_restarts = 100\nbackoff_ms = 50\n")
    s.start()
    s.until(s.event("loop: started"), count=3, why="a clean exit must still be restarted")
    expect(re.search(s.event("loop: exited with status 0"), s.log()), "no 'exited with status 0'")
    expect(s.stop() == 0, "SIGTERM while a restart is pending must end the supervisor with status 0")


def sc_stop_during_backoff(s):
    """SIGTERM during a backoff cancels the pending restart and the supervisor ends at once.
    (A supervisor that waits for an event that never comes hangs here.)"""
    s.write_config(f"[service nap]\ncommand = {s.sh('crash.sh', '1')}\nrestart = on-failure\nmax_restarts = 5\nbackoff_ms = 1500\nbackoff_max_ms = 1500\n")
    s.start()
    s.until(s.event("nap: restarting in 1500 ms"), why="the service fails and enters its backoff")
    t0 = time.time()
    expect(s.stop() == 0, "exit status must be 0")
    expect(time.time() - t0 < 1.0, "shutdown must not wait for the backoff to run out")
    expect(s.lines()[-1] == f"{s.prefix}: all services stopped, bye", "last line must be the goodbye line")
    expect(len(re.findall(s.event("nap: started"), s.log())) == 1, "the cancelled restart must not start the service again")


def sc_killed_by_signal(s):
    """A service killed by SIGKILL is reported as killed by signal 9 and restarted under on-failure; the pid is new."""
    s.write_config(f"[service v]\ncommand = {s.sh('serve.sh', 'v')}\nrestart = on-failure\nbackoff_ms = 50\n")
    s.start()
    s.until(r"^\[v\] v ready pid \d+$")
    first = s.pids("v")[0]
    os.kill(first, signal.SIGKILL)
    s.until(s.event("v: killed by signal 9"))
    s.until(r"^\[v\] v ready pid \d+$", count=2, why="restarted after the kill")
    expect(s.pids("v")[1] != first, "the restarted service has the old pid")
    s.stop()


def sc_not_found(s):
    """A command that does not exist: the service 'exits with status 127', as a shell does."""
    s.write_config("[service ghost]\ncommand = /nonexistent/program --flag\nrestart = no\n")
    s.start()
    s.until(s.event("ghost: exited with status 127"))
    s.stop()


def sc_stubborn(s):
    """A service that ignores SIGTERM is killed after stop_timeout_ms, and the supervisor still finishes."""
    s.write_config(f"[service stub]\ncommand = {s.sh('stubborn.sh', 'stub')}\nstop_timeout_ms = 300\n")
    s.start()
    s.until(r"^\[stub\] stub ready")
    t0 = time.time()
    expect(s.stop() == 0, "exit status must be 0")
    expect(time.time() - t0 < 6, "shutdown took too long")
    in_order(s, [s.event("stub: stopping \\(SIGTERM\\)"), s.event("stub: did not stop within 300 ms: SIGKILL"), s.event("stub: killed by signal 9")])


def sc_reload(s):
    """SIGHUP: a new service starts, a removed one stops, a changed command restarts, an unchanged service is not touched."""
    s.write_config(f"[service keep]\ncommand = {s.sh('serve.sh', 'keep')}\n\n[service gone]\ncommand = {s.sh('serve.sh', 'gone')}\n\n"
                   f"[service chg]\ncommand = {s.sh('serve.sh', 'chg')}\n")
    s.start()
    s.until(r"^\[chg\] chg ready")
    s.until(r"^\[gone\] gone ready")
    keep_pid = s.pids("keep")[0]
    s.write_config(f"[service keep]\ncommand = {s.sh('serve.sh', 'keep')}\n\n"
                   f"[service chg]\ncommand = {s.sh('serve.sh', 'chg')} changed\n\n[service fresh]\ncommand = {s.sh('serve.sh', 'fresh')}\n")
    s.send(signal.SIGHUP)
    s.until(r"^\[fresh\] fresh ready", why="a new service starts at reload")
    s.until(s.event("gone: stopped"), why="a removed service stops")
    s.until(r"^\[chg\] chg ready", count=2, why="a service whose command changed restarts")
    expect(len(s.pids("keep")) == 1 and pid_alive(keep_pid), "an unchanged service must not be restarted")
    expect(re.search(s.event("SIGHUP: reloading"), s.log()), "no 'SIGHUP: reloading' line")
    s.stop()
    expect(not pid_alive(keep_pid), "keep is still alive after shutdown")


def sc_bad_reload(s):
    """A configuration with an error is refused at reload and changes nothing; a good one is accepted afterwards."""
    s.write_config(three_services(s))
    s.start()
    s.until(r"^\[web\] web ready")
    pids = [s.pids(n)[0] for n in ("db", "app", "web")]
    s.write_config("[service oops\ncommand = x\n")
    s.send(signal.SIGHUP)
    s.until(s.event("SIGHUP: reloading"))
    time.sleep(0.5)
    expect(all(pid_alive(p) for p in pids), "a bad reload must leave the services running")
    expect(not re.search(s.event(r"\w+: stopping"), s.log()), "a bad reload must not stop anything")
    s.write_config(three_services(s) + f"\n[service extra]\ncommand = {s.sh('serve.sh', 'extra')}\n")
    s.send(signal.SIGHUP)
    s.until(r"^\[extra\] extra ready", why="a good configuration is accepted after a bad one")
    s.stop()


def sc_bad_start(s):
    """A bad configuration at start: nothing runs and the exit status is not 0."""
    s.write_config("[service oops\ncommand = x\n")
    s.start()
    try:
        status = s.proc.wait(LIMIT)
    except subprocess.TimeoutExpired:
        raise Fail("a supervisor with a bad configuration must exit, not wait")
    expect(status != 0, "exit status must not be 0")
    expect(not re.search(": started", s.log()), "nothing may be started")


def sc_no_zombies(s):
    """A service that has ended is reaped: its pid does not linger as a zombie."""
    s.write_config(f"[service once]\ncommand = {s.sh('once.sh', 'once')}\nrestart = no\n")
    s.start()
    s.until(r"^\[once\] once ready pid \d+$")
    s.until(s.event("once: not restarting"))
    pid = s.pids("once")[0]
    time.sleep(0.3)
    expect(not os.path.exists(f"/proc/{pid}"), f"pid {pid} of the finished service is still in /proc (a zombie?)")
    s.stop()


def sc_stdin_and_group(s):
    """A service's standard input is /dev/null, and it runs in its own process group (a Ctrl-C at the supervisor misses it)."""
    s.write_config(f"[service in]\ncommand = {s.sh('stdin.sh')}\n\n[service g]\ncommand = {s.sh('serve.sh', 'g')}\n")
    s.start()
    s.until(r"^\[in\] stdin gave EOF, x=\[\]$", why="stdin must be at end of file at once")
    s.until(r"^\[g\] g ready pid \d+$")
    pid = s.pids("g")[0]
    expect(os.getpgid(pid) != os.getpgid(s.proc.pid), "the service shares the supervisor's process group")
    s.stop()


def sc_sigterm_reaches_service(s):
    """A service gets SIGTERM with its default action: the supervisor's signal mask is not inherited.
    (/bin/sleep installs no handler and resets nothing, unlike a shell, which clears the mask itself and hides this bug.)"""
    s.write_config("[service nap]\ncommand = /bin/sleep 300\nstop_timeout_ms = 800\n")
    s.start()
    s.until(s.event("nap: started"))
    time.sleep(0.2)
    expect(s.stop() == 0, "exit status must be 0")
    expect(re.search(s.event("nap: killed by signal 15"), s.log()),
           "the service must die of SIGTERM (a blocked or ignored SIGTERM is inherited across fork and execve); log:\n" + indent(s.log()))
    expect(not re.search("did not stop", s.log()), "SIGKILL was needed: SIGTERM never arrived")


def sc_sigint(s):
    """SIGINT stops the supervisor like SIGTERM."""
    s.write_config(three_services(s))
    s.start()
    s.until(r"^\[web\] web ready")
    expect(s.stop(signal.SIGINT) == 0, "exit status after SIGINT must be 0")
    expect(s.lines()[-1] == f"{s.prefix}: all services stopped, bye", "last line must be the goodbye line")


SCENARIOS = [(f.__name__[3:].replace("_", "-"), f) for f in (
    sc_start_and_stop_order, sc_output, sc_lines_whole, sc_restart_on_failure, sc_restart_no, sc_restart_always, sc_stop_during_backoff, sc_killed_by_signal,
    sc_not_found, sc_stubborn, sc_reload, sc_bad_reload, sc_bad_start, sc_no_zombies, sc_stdin_and_group, sc_sigterm_reaches_service, sc_sigint)]


def run_scenario(binary, fn, prefix=None):
    with tempfile.TemporaryDirectory(prefix="supaccept.") as tmp:
        s = Sup(binary, tmp, "", prefix)
        try:
            fn(s)
            leaked = s.cleanup() if s.proc else 0
            if leaked:
                return f"{leaked} process(es) were left running after the scenario (the supervisor or a service)"
            return None
        except Fail as e:
            s.cleanup()
            return str(e)
        except Exception as e:                  # a bug in the scenario or an unexpected state: report it, do not hide it
            s.cleanup()
            return f"scenario error: {type(e).__name__}: {e}"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--sup", default=os.path.join(HERE, "zig-out", "bin", "minisup"))
    ap.add_argument("--prefix", help="what the supervisor's own log lines start with (default: its file name)")
    ap.add_argument("--only")
    ap.add_argument("--list", action="store_true")
    ap.add_argument("-q", "--quiet", action="store_true")
    a = ap.parse_args()
    if a.list:
        print(f"{len(SCENARIOS)} scenarios")
        for n, f in SCENARIOS:
            print(f"  {n:22s} {f.__doc__.splitlines()[0]}")
        return 0
    binary = os.path.abspath(a.sup)
    todo = [(n, f) for n, f in SCENARIOS if not a.only or n == a.only]
    failed = 0
    for n, f in todo:
        t0 = time.time()
        r = run_scenario(binary, f, a.prefix)
        if r:
            failed += 1
            print(f"FAIL  {n}\n      {r}")
        elif not a.quiet:
            print(f"pass  {n}   ({time.time() - t0:.1f} s)")
    print(f"{len(todo) - failed} of {len(todo)} scenarios pass")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
