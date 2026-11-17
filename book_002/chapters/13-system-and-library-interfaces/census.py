#!/usr/bin/env python3
"""census.py - an INTERFACE CENSUS: what does this program ask the operating system for?

    strace -f -o trace.log ./program ARGS ; python3 census.py trace.log

Counts the calls by interface (files, network, processes, memory, signals, time, other), lists every file the program tried to
open (with the result), every socket and connection, every program it ran, and the exit status. Libraries loaded by the dynamic
loader are summarized on one line, because they say what the program links against, not what it does."""
import collections
import re
import sys

from straceparse import calls

GROUPS = {
    "files": "open openat openat2 creat close read write pread64 pwrite64 readv writev lseek stat fstat lstat newfstatat statx access faccessat faccessat2 "
             "getdents64 readlink readlinkat unlink unlinkat rename renameat2 mkdir mkdirat rmdir ftruncate fsync fdatasync fcntl ioctl dup dup2 dup3 pipe pipe2 "
             "chdir getcwd chmod fchmod flock utimensat statfs fstatfs".split(),
    "network": "socket connect bind listen accept accept4 sendto recvfrom sendmsg recvmsg send recv shutdown getsockname getpeername getsockopt setsockopt "
               "socketpair poll ppoll select pselect6 epoll_create1 epoll_ctl epoll_wait epoll_pwait".split(),
    "processes": "clone clone3 fork vfork execve execveat wait4 waitid exit exit_group getpid getppid gettid kill tgkill prlimit64 setpgid setsid".split(),
    "memory": "brk mmap munmap mprotect mremap madvise mlock".split(),
    "signals": "rt_sigaction rt_sigprocmask rt_sigreturn sigaltstack pause".split(),
    "time": "nanosleep clock_nanosleep clock_gettime gettimeofday time timer_create timerfd_create".split(),
}
WHICH = {c: g for g, cs in GROUPS.items() for c in cs}
SETUP = {"arch_prctl", "set_tid_address", "set_robust_list", "rseq", "getrandom", "uname", "sysinfo", "getuid", "geteuid", "getgid", "getegid"}
LOADER = re.compile(r"(\.so(\.\d+)*$|ld\.so\.cache|/ld-linux)")


def first_string(args):
    m = re.search(r'"((?:[^"\\]|\\.)*)"', args)
    return m.group(1) if m else ""


def census(path):
    n = collections.Counter()
    groups = collections.Counter()
    files, libs, sockets, ran, signals = [], [], [], [], []
    status = None
    names = set()
    fdkind = {}
    for pid, name, args, ret, err in calls(path):
        if name in ("---", "+++"):
            m = re.match(r"exited with (\d+)", args)
            if name == "+++" and m:
                status = int(m.group(1))
            elif name == "---":
                signals.append(args.split()[0])
            continue
        n[name] += 1
        names.add(name)
        groups[WHICH.get(name, "setup" if name in SETUP else "other")] += 1
        if name in ("open", "openat"):
            p = first_string(args)
            mode = re.search(r"(O_[A-Z_|0-9]+)", args)
            entry = (p, mode.group(1).split("|")[0] if mode else "", err or "ok")
            (libs if LOADER.search(p) else files).append(entry)
        elif name == "socket":
            sockets.append(("socket", args.split(",")[0] + " " + args.split(",")[1].strip(), ret))
            fdkind[ret] = "socket"
        elif name == "connect":
            addr = re.search(r'sin_port=htons\((\d+)\).*?inet_addr\("([\d.]+)"\)', args) or re.search(r'sun_path="([^"]*)"', args)
            where = f"{addr.group(2)}:{addr.group(1)}" if addr and addr.lastindex == 2 else (addr.group(1) if addr else "?")
            sockets.append(("connect", where, err or "ok"))
        elif name in ("bind", "listen", "accept", "accept4"):
            sockets.append((name, "", err or ret))
        elif name == "execve":
            ran.append(first_string(args))
    return n, groups, files, libs, sockets, ran, signals, status


def main(path):
    n, groups, files, libs, sockets, ran, signals, status = census(path)
    total = sum(n.values())
    print(f"{total} calls, {len(n)} different system calls")
    print("by interface: " + ", ".join(f"{g} {groups[g]}" for g in ("files", "network", "processes", "memory", "signals", "time", "setup", "other") if groups[g]))
    real = sorted({re.match(r'.*/((?:lib|ld-linux)[^/]*?)\.so', p).group(1) for p, _, _ in libs if re.match(r'.*/(?:lib|ld-linux)[^/]*\.so', p)})
    print(f"libraries loaded: {len(real)}  ({', '.join(real)})")
    print("files opened:")
    for p, mode, res in files:
        print(f"  {p:<40} {mode:<10} {res}")
    if not files:
        print("  (none)")
    if sockets:
        print("network:")
        for kind, a, res in sockets:
            print(f"  {kind:<8} {a:<28} {res}")
    if len(ran) > 1:
        print("programs run: " + ", ".join(ran[1:]))
    if signals:
        print("signals received: " + ", ".join(signals))
    print(f"exit status: {status}")


if __name__ == "__main__":
    main(sys.argv[1])
