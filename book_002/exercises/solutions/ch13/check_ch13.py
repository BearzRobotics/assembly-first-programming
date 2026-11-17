#!/usr/bin/env python3
"""check_ch13.py - re-derive the Chapter 13 exercise answers from the samples (run after `make` in the chapter directory
and after the case study is built; the two Ghidra analyses of the static program are cached by demos.sh in the chapter's out/demo/)."""
import os
import re
import subprocess
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.join(HERE, "..", "..", "..", "chapters", "13-system-and-library-interfaces")
CASE = os.path.join(CH, "..", "..", "case-study", "out")
os.chdir(CH)
sys.path.insert(0, CH)
failed = 0


def sh(cmd, **kw):
    return subprocess.run(cmd, shell=True, capture_output=True, text=True, cwd=CH, timeout=600, **kw)


def check(ok, what, detail=""):
    global failed
    print(("pass  " if ok else "FAIL  ") + what)
    if not ok:
        failed += 1
        if detail:
            print("      " + str(detail)[:500])


subprocess.run(["make", "-s"], cwd=CH, check=True, capture_output=True)
os.makedirs("out/demo", exist_ok=True)

# ---- ex1: the configuration file's format is shown by the read; without peer= there is no socket
sh("printf 'log=out/demo/only-log.txt\\n' > out/demo/only-log.conf; rm -f out/demo/only-log.txt")
t = sh("TOOL_CONF=out/demo/only-log.conf strace -f -o out/demo/ex1.trace ./out/unknown2; cat out/demo/ex1.trace").stdout
check('read(3, "log=out/demo/only-log.txt\\n"' in t, "ex1: the read of the configuration file shows its format: key=value lines")
check("connect(" not in t and "socket(" not in t, "ex1: with no peer= line the program makes no socket and no connect call")

# ---- ex2: a census of spawner
import census
sh("strace -f -o out/demo/ex2.trace ./out/spawner > /dev/null")
n, groups, files, libs, sockets, ran, signals, status = census.census("out/demo/ex2.trace")
check(ran[1:] == ["/bin/echo"] and signals == ["SIGCHLD", "SIGUSR1"] and status == 0,
      "ex2: spawner runs /bin/echo, receives SIGCHLD then SIGUSR1, exits 0", (ran, signals, status))

# ---- ex3: descriptor 3 comes back
steps = sh("./demos.sh fdwalk_trace; python3 fdtable.py out/demo/fdwalk.trace --steps").stdout.splitlines()
i = next(k for k, l in enumerate(steps) if l.startswith("close(3)"))
check(steps[i + 1].startswith("openat -> 3") and "3  /etc/passwd" in sh("python3 fdtable.py out/demo/fdwalk.trace").stdout,
      "ex3: close(3) is followed by an open that returns 3 again, now /etc/passwd (the lowest free number)", steps[i:i + 2])

# ---- ex4: network calls of the static program: socket from syscalls.sh, the others only from callers.sh
sh("./demos.sh static_sites; ./demos.sh static_callers_")
sites = open("out/demo/static.sites").read()
callers = open("out/demo/static.callers").read()
direct = set(re.findall(r"\s(socket|connect|sendto|recvfrom)\s*$", sites, re.M))
via = set(re.findall(r"\s\d+ (socket|connect|sendto|recvfrom)\s*$", callers, re.M))
check(direct == {"socket"} and via == {"connect", "sendto", "recvfrom"},
      "ex4: syscalls.sh finds only socket (a constant at its syscall); callers.sh finds connect, sendto, recvfrom", (direct, via))

# ---- ex5: one request, two clients, through the recording proxy
import mkpcap  # noqa: F401  (the capture is made by the chapter's script; here only the log is read)


def request_through_proxy(client_cmd):
    log = "out/demo/ex5.log"
    r = sh(f"./with-server.sh bash -c 'python3 recproxy.py 18314 $PORT {log} >/dev/null & sleep 0.5; {client_cmd} >/dev/null; wait'")
    first = open(log).readline()
    import ast
    return ast.literal_eval(first.split(" ", 2)[2].strip()).decode().split("\r\n")


fs = request_through_proxy("./out/fetchsample 18314 /hello.txt")
cu = request_through_proxy(f"{CASE}/stripped/src/curl -s http://127.0.0.1:18314/hello.txt")
check(fs[0] == "GET /hello.txt HTTP/1.0" and fs[1:3] == ["Host: localhost", ""], "ex5: fetchsample sends HTTP/1.0 with a Host header only", fs)
check(cu[0] == "GET /hello.txt HTTP/1.1" and cu[1] == "Host: 127.0.0.1:18314" and cu[2] == "User-Agent: curl/8.23.0" and cu[3] == "Accept: */*",
      "ex5: curl sends HTTP/1.1 with Host (including the port), User-Agent and Accept", cu)

# ---- ex6: what malloc costs
raw = sh("strace -e trace=brk,mmap,munmap ./out/memuser 2>&1 >/dev/null").stdout
heap = re.findall(r"^brk\((0x[0-9a-f]+|NULL)\)\s+= (0x[0-9a-f]+)", raw, re.M)
grown = int(heap[-1][1], 16) - int(heap[-2][1], 16)
big = re.search(r"mmap\(NULL, (\d+), PROT_READ\|PROT_WRITE, MAP_PRIVATE\|MAP_ANONYMOUS", raw[raw.index("brk(0x"):])
check(grown == 135168 and heap[-1][0] != "NULL", f"ex6: the first malloc extends the heap with brk by {grown} bytes (132 KiB), once", heap[-2:])
check(int(big.group(1)) - 1048576 == 4096, f"ex6: malloc(1 MiB) is a separate mmap of {big.group(1)} bytes: 4096 more than requested")

# ---- the challenge: the interface table of unknown2, every row re-derived
import socket
import threading


def run_tool(env, conf_text=None, cwd=None, args=""):
    d = os.path.join(CH, "out", "demo", "ch")
    sh(f"rm -rf {d}; mkdir -p {d}")
    if conf_text is not None:
        open(os.path.join(d, "tool.conf"), "w").write(conf_text)
    p = subprocess.run(f"cd {d} && env {env} strace -f -o t.trace {CH}/out/unknown2 {args}", shell=True, capture_output=True, text=True)
    trace = open(os.path.join(d, "t.trace")).read() if os.path.exists(os.path.join(d, "t.trace")) else ""
    return d, p, trace


d, p, tr = run_tool("-u TOOL_CONF", "log=a.log\n")                    # default configuration name, ./tool.conf
check(p.returncode == 0 and 'openat(AT_FDCWD, "./tool.conf"' in tr, "challenge: without TOOL_CONF the default is ./tool.conf")
check(open(os.path.join(d, "a.log")).read() == "start on Linux\n", "challenge: the log gets one line, 'start on ' and the kernel's name (uname)")
d, p, tr = run_tool("-u TOOL_CONF", "x=1\n")                          # no log= key: default tool.log
check(os.path.exists(os.path.join(d, "tool.log")), "challenge: without log= the log is tool.log in the current directory")
d, p, tr = run_tool("-u TOOL_CONF")                                   # no configuration file at all
check(p.returncode == 4 and "no configuration" in p.stderr, "challenge: no configuration file: message on stderr, exit status 4", (p.returncode, p.stderr))
d, p, tr = run_tool("-u TOOL_CONF", "log=/no/such/dir/x.log\n")
check(p.returncode == 5, "challenge: a log that cannot be opened: exit status 5", p.returncode)
d, p, tr = run_tool("-u TOOL_CONF", "log=a.log\npeer=18399\n")
check("connect(" in tr and "ECONNREFUSED" in tr and open(os.path.join(d, "a.log")).read().endswith("peer unreachable\n"), "challenge: peer=PORT connects to 127.0.0.1:PORT; a refusal is logged as 'peer unreachable'")
# with something listening
srv = socket.socket()
srv.bind(("127.0.0.1", 0))
srv.listen(1)
port = srv.getsockname()[1]
got = []
t = threading.Thread(target=lambda: got.append(srv.accept()[0].recv(100)))
t.start()
d, p, tr = run_tool("-u TOOL_CONF", f"log=a.log\npeer={port}\n")
t.join(5)
check(got == [b"ping\n"] and open(os.path.join(d, "a.log")).read().endswith("peer answered\n"), "challenge: a listening peer receives 'ping\\n' (5 bytes) and the log says 'peer answered'", got)
check("nanosleep" in tr and "{tv_sec=0, tv_nsec=10000000}" in tr, "challenge: the program sleeps 10 ms (nanosleep) before it ends")
opened = re.findall(r'openat\(AT_FDCWD, "([^"]+)"', tr)
check([o for o in opened if not o.endswith((".so.6", ".cache"))] == ["./tool.conf", "a.log"], "challenge: no other file is opened", opened)

# ---- the documentation exercise
y = sh("./with-server.sh bash -c 'strace -y -e trace=sendto ./out/fetchsample $PORT /hello.txt 2>&1 >/dev/null'").stdout
yy = sh("./with-server.sh bash -c 'strace -yy -e trace=sendto ./out/fetchsample $PORT /hello.txt 2>&1 >/dev/null'").stdout
check(re.search(r"sendto\(3<socket:\[\d+\]>", y) is not None, "doc 1: -y puts what the descriptor is in angle brackets: socket:[inode number]", y.split("\n")[0])
check(re.search(r"sendto\(3<TCP:\[127\.0\.0\.1:\d+->127\.0\.0\.1:18313\]>", yy) is not None, "doc 1: -yy shows both ends of the socket", yy.split("\n")[0])
ex = sh("strace -e trace=openat ./out/fdwalk 2>&1 >/dev/null | grep passwd").stdout
check("O_RDONLY|O_CLOEXEC" in ex, "doc 2: the last open of fdwalk carries O_CLOEXEC", ex)
import signal
res = []
for s in (signal.SIGKILL, signal.SIGSTOP):
    try:
        signal.signal(s, lambda *a: None)
        res.append(False)
    except OSError:
        res.append(True)
check(res == [True, True], "doc 3: SIGKILL and SIGSTOP cannot be caught (the kernel refuses a handler)")
man = sh("man 7 signal 2>/dev/null | col -b | grep -E '^ +SIGCHLD' | head -1").stdout
check("Ign" in man, "doc 3: the default action of SIGCHLD is to ignore it (man 7 signal)", man)

print("pass" if not failed else f"{failed} FAILED")
sys.exit(1 if failed else 0)
