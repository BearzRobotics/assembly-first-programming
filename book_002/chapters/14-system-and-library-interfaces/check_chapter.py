#!/usr/bin/env python3
"""check_chapter.py - tests of the Chapter 14 tools and of the claims the chapter makes about the samples.
Run from this directory after `make` (the case study must be built: make -C ../../case-study). The solutions have their own checker."""
import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
os.chdir(HERE)
sys.path.insert(0, HERE)
CASE = os.path.join(HERE, "..", "..", "case-study", "out")
failed = 0


def sh(cmd, **kw):
    return subprocess.run(cmd, shell=True, capture_output=True, text=True, cwd=HERE, timeout=600, **kw)


def check(ok, what, detail=""):
    global failed
    print(("pass  " if ok else "FAIL  ") + what)
    if not ok:
        failed += 1
        if detail:
            print("      " + str(detail)[:400])


os.makedirs("out/demo", exist_ok=True)

# --- the descriptor table rebuilt from a trace equals the real one
sh("strace -f -o out/demo/fdwalk.trace ./out/fdwalk > /dev/null")
import fdtable
fds, _ = fdtable.rebuild("out/demo/fdwalk.trace")
real = sorted(int(x) for x in sh("./out/fdwalk").stdout.split(":")[1].split())
check(sorted(fds) == real, f"fdtable.py: the table rebuilt from the trace ({sorted(fds)}) equals the real table ({real})")
check(fds[3] == "/etc/passwd" and fds[5].startswith("/etc/hostname") and fds[12].startswith("/dev/null"),
      "fdtable.py: descriptor 3 is /etc/passwd (the number was reused), 5 duplicates /etc/hostname, 12 is /dev/null")

# --- the census
import census
sh("printf 'log=out/demo/tool.log\\npeer=18399\\n' > out/demo/tool.conf; rm -f out/demo/tool.log")
sh("TOOL_CONF=out/demo/tool.conf strace -f -o out/demo/u.trace ./out/unknown2")
n, groups, files, libs, sockets, ran, signals, status = census.census("out/demo/u.trace")
check(status == 0 and ("connect", "127.0.0.1:18399", "ECONNREFUSED") in sockets, "census.py: unknown2 connects to 127.0.0.1:18399 (refused) and exits 0", sockets)
check([f[0] for f in files] == ["out/demo/tool.conf", "out/demo/tool.log"], "census.py: unknown2 opens exactly its configuration file and its log", files)
sh("TOOL_CONF=/nonexistent strace -f -o out/demo/u2.trace ./out/unknown2")
_, _, files2, _, _, _, _, status2 = census.census("out/demo/u2.trace")
check(status2 == 4 and files2 == [("/nonexistent", "O_RDONLY", "ENOENT")], "census.py: without the configuration file: ENOENT and exit status 4", (status2, files2))

# --- normalization
t = "1234 clone(child_stack=NULL) = 1235\n1235 execve(\"/bin/echo\", [\"echo\"], 0x7ffd12345678 /* 75 vars */) = 0\n"
out = subprocess.run(["python3", "norm.py"], input=t, capture_output=True, text=True).stdout
check("P1 clone" in out and "= P2" in out and "PTR" in out and "/* N vars */" in out, "norm.py: process numbers, pointers and the environment count become fixed words", out)

# --- the syscall table and the static analysis of rawsys
tab = dict((int(a), b) for a, b in (l.split() for l in sh("./syscall-table.sh").stdout.splitlines()))
check(tab[0] == "read" and tab[1] == "write" and tab[39] == "getpid" and tab[60] == "exit" and tab[257] == "openat" and len(tab) == 385,
      f"syscall-table.sh: {len(tab)} calls; 0 read, 1 write, 39 getpid, 60 exit, 257 openat")
r = sh("./syscalls.sh out/rawsys").stdout.strip().splitlines()
got = [(l.split()[2], l.split()[3]) for l in r[:-1]]
check(got == [("39", "getpid"), ("1", "write"), ("2", "open"), ("60", "exit")] and r[-1] == "sites: 4, resolved: 4, unresolved: 0",
      "syscalls.sh: rawsys has four syscall sites: getpid, write, open, exit, all resolved", r)
st = sh("strace ./out/rawsys 2>&1 >/dev/null").stdout
check("exit(3)" in st and "-1 ENOENT" in st and "write(1, \"raw hello\\n\", 10)" in st, "strace of rawsys shows write(1, ..., 10), open = -1 ENOENT and exit(3)")
g = sh("./demos.sh errno_gdb").stdout
check("$1 = -2" in g and "0xfffffffffffffffe" in g, "gdb: the raw return value of the failed open is -2 (-ENOENT)", g)

# --- the static library program: sites and callers
sh("./demos.sh static_sites; ./demos.sh static_callers_")
sites = open("out/demo/static.sites").read()
check(re.search(r"sites: 137, resolved: 133, unresolved: 4", sites) is not None, "syscalls.sh on the static program: 137 sites, 133 resolved, 4 not a constant (glibc 2.43)")
check(re.search(r" socket\s*$", sites, re.M) is not None and not re.search(r"\bconnect\s*$", sites, re.M), "the static program: `socket` has a constant at its syscall, `connect` does not")
callers = open("out/demo/static.callers").read()
want = {"connect": "42 connect", "recv": "45 recvfrom", "send": "44 sendto", "open": "257 openat", "read": "0 read", "write": "1 write"}
ok = all(re.search(rf"\s{fn}\s+{re.escape(w)}\s*$", callers, re.M) for fn, w in want.items())
check(ok, "callers.sh: connect=42, recv=recvfrom(45), send=sendto(44), open=openat(257), read=0, write=1 (the number is the caller's last argument)", callers)

# --- processes, memory, /proc
sp = sh("./demos.sh spawn").stdout
check('execve("/bin/echo", ["echo", "child says hi"]' in sp and "SIGCHLD" in sp and "kill(P1, SIGUSR1)" in sp, "spawner: clone, execve of /bin/echo, SIGCHLD, and a signal to itself")
ms = sh("./demos.sh memory_strace").stdout
ml = sh("./demos.sh memory_ltrace").stdout
check("mmap(NULL, 1052672" in ms and "malloc(1048576)" in ml and 1052672 - 1048576 == 4096, "memuser: malloc(1 MiB) became mmap of 1 MiB + 4096")
check(ms.startswith("brk(NULL)") and "brk(PTR)" in ms.split("\n")[1], "memuser: the first malloc created the heap with brk(NULL) and a second brk", ms)
pi = sh("./procinfo.sh").stdout
check("3 -> /etc/hostname" in pi and "4 -> /dev/null" in pi and "Name: holder" in pi and "State: S (sleeping)" in pi and "r--p hostname" in pi, "procinfo.sh: status, fd 3 and 4, and the mapped file", pi)

# --- the network: the proxy log, the capture, the traces
px = sh("./demos.sh proxy_log").stdout
check(px.startswith("C>S 88 b'GET /hello.txt HTTP/1.1") and "S>C 107 b'HTTP/1.0 200 OK" in px, "recproxy.py: curl's request (88 bytes, HTTP/1.1) and the 107-byte response")
tp = sh("./demos.sh pcap_http").stdout.splitlines()
check(tp == ["4 GET /hello.txt ", "6  /hello.txt 200"], "mkpcap.py + tshark: frame 4 is GET /hello.txt, frame 6 is the 200 response", tp)
ft = sh("./demos.sh fetch_strace").stdout
check("socket(AF_INET, SOCK_STREAM" in ft and "sendto(3," in ft and ", 44, 0" in ft and "recvfrom(3," in ft and "= 107" in ft, "fetchsample: socket, connect, a 44-byte request, a 107-byte response")

# --- the case study
ex = sh("./demos.sh curl_exit").stdout.strip()
check(ex == "exit status 7", "curl: connection refused ends with exit status 7", ex)
ee = sh("./demos.sh curl_exit_strace").stdout
check("SO_ERROR, [ECONNREFUSED]" in ee and "exit_group(7)" in ee, "curl: the pending connection error is ECONNREFUSED and the process calls exit_group(7)", ee)
check("CURLE_COULDNT_CONNECT," in sh("grep -n 'CURLE_COULDNT_CONNECT,' ../../case-study/src/curl-8.23.0/include/curl/curl.h").stdout, "the header says CURLE_COULDNT_CONNECT")
nm = sh("./demos.sh curl_names").stdout.splitlines()
check(nm[0].endswith("cf_socket_send+0x65") and any("Curl_http+" in l for l in nm), "mapoffset.py: the stripped build's stack for the request names cf_socket_send ... Curl_http", nm)
bt = sh("./demos.sh curl_gdb").stdout.splitlines()
check(bt[0] == "#0 tool_write_cb" and "Curl_client_write" in bt[6], "gdb: tool_write_cb is reached through Curl_client_write", bt)
ns = sh("./demos.sh curl_nscd").stdout
check("findfile" in ns and "getpwuid" in ns, "strace -k: curl's connect to the name-service socket comes from getpwuid, called by findfile", ns)

print("pass" if not failed else f"{failed} FAILED")
sys.exit(1 if failed else 0)
