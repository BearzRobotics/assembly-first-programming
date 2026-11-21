#!/usr/bin/env python3
"""fdtable.py - rebuild a process's table of open file descriptors from a system-call trace.

    strace -f -o trace.log ./program ; python3 fdtable.py trace.log [--steps] [--pid N]

The table starts with descriptors 0, 1 and 2 (the program's standard streams; the trace cannot say what they were connected to).
Every call that creates, duplicates or closes a descriptor changes it; --steps prints the table after each change.
Rules: open/openat/creat take the number the kernel returns (the LOWEST free one), dup/dup2/dup3/fcntl(F_DUPFD) copy an entry,
pipe/pipe2/socketpair create two, socket/accept create one, close removes one, and a descriptor number can be reused at once."""
import re
import sys

from straceparse import calls


def quoted(args):
    m = re.search(r'"((?:[^"\\]|\\.)*)"', args)
    return m.group(1) if m else "?"


def rebuild(path, steps=False, pid=None):
    fds = {0: "stdin", 1: "stdout", 2: "stderr"}
    out = []
    for p, name, args, ret, err in calls(path):
        if pid and p != str(pid):
            continue
        if err or ret in ("?", "") or not re.fullmatch(r"-?\d+", ret) or int(ret) < 0:
            if name not in ("pipe", "pipe2", "socketpair") or err:
                continue
        r = int(ret) if re.fullmatch(r"-?\d+", ret) else 0
        what = None
        if name in ("open", "openat", "creat", "openat2"):
            fds[r] = quoted(args)
            what = f"{name} -> {r}"
        elif name == "socket":
            kind = re.match(r"(AF_\w+),\s*(SOCK_\w+)", args)
            fds[r] = "socket " + (f"{kind.group(1)} {kind.group(2)}" if kind else "")
            what = f"socket -> {r}"
        elif name in ("accept", "accept4"):
            fds[r] = "socket (accepted)"
            what = f"{name} -> {r}"
        elif name in ("pipe", "pipe2"):
            a, b = map(int, re.search(r"\[(\d+), (\d+)\]", args).groups())
            fds[a], fds[b] = "pipe (read end)", "pipe (write end)"
            what = f"{name} -> {a}, {b}"
        elif name == "socketpair":
            a, b = map(int, re.search(r"\[(\d+), (\d+)\]", args).groups())
            fds[a] = fds[b] = "socket pair"
            what = f"socketpair -> {a}, {b}"
        elif name in ("dup", "dup2", "dup3"):
            src = int(re.match(r"(\d+)", args).group(1))
            fds[r] = fds.get(src, "?") + f" (dup of {src})"
            what = f"{name}({src}) -> {r}"
        elif name == "fcntl" and "F_DUPFD" in args:
            src = int(re.match(r"(\d+)", args).group(1))
            fds[r] = fds.get(src, "?") + f" (dup of {src})"
            what = f"fcntl F_DUPFD({src}) -> {r}"
        elif name == "close":
            n = int(re.match(r"(\d+)", args).group(1))
            if n in fds:
                del fds[n]
                what = f"close({n})"
        if what and steps:
            out.append(what + "   table: " + ", ".join(str(k) for k in sorted(fds)))
    return fds, out


def main(argv):
    steps = "--steps" in argv
    pid = None
    if "--pid" in argv:
        pid = argv[argv.index("--pid") + 1]
    path = [a for a in argv if not a.startswith("--") and a != pid][0]
    fds, out = rebuild(path, steps, pid)
    if steps:
        print("\n".join(out))
        print()
    print("descriptors open at the end:")
    for n in sorted(fds):
        print(f"  {n:>3}  {fds[n]}")


if __name__ == "__main__":
    main(sys.argv[1:])
