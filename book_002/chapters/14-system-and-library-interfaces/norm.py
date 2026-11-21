#!/usr/bin/env python3
"""norm.py [--tidy] - make a trace repeatable. Reads standard input, writes standard output: process numbers become P1, P2, ... in
order of first appearance, the user id becomes UID, long hexadecimal addresses become PTR, and the count of environment variables in
an execve line becomes N. Everything else (sizes, port numbers, descriptor numbers) is left alone.

--tidy (for `strace -f` output): strace interleaves processes in an order that changes from run to run, and splits a call that
blocks into "<unfinished ...>" and "resumed>" halves, and a signal can arrive before or after the call returns. --tidy puts each
call where it STARTED (with its result), and groups the lines by process, in order of first appearance. Within one process the
order of calls is fixed, so the result is the same every time."""
import re
import sys

text = sys.stdin.read()
pids = []


def note(p):
    if p not in pids:
        pids.append(p)


if "--tidy" in sys.argv:
    joined, pending, order = [], {}, []
    for line in text.split("\n"):
        if not line:
            continue
        m = re.match(r"^(\d+)\s+(.*) <unfinished \.\.\.>$", line)
        if m:                                   # keep the place where the call STARTED; its result is filled in later
            pending[m.group(1)] = (len(joined), m.group(2))
            line = f"{m.group(1)} {m.group(2)}"
        else:
            m = re.match(r"^(\d+)\s+<\.\.\. \w+ resumed>(.*)$", line)
            if m and m.group(1) in pending:
                at, head = pending.pop(m.group(1))
                joined[at] = f"{m.group(1)} {head}{m.group(2)}"
                continue
        m = re.match(r"^(\d+)\s", line)
        if m and m.group(1) not in order:
            order.append(m.group(1))
        joined.append(line)

    def key(line):
        m = re.match(r"^(\d+)\s", line)
        return order.index(m.group(1)) if m else 0

    text = "\n".join(sorted(joined, key=key)) + "\n"      # sorted() is stable: the order inside a process is kept

for pat in (r"(?m)^(\d+)\s", r"clone3?\([^\n]*\)\s+=\s+(\d+)", r"getpid\(\)\s+=\s+(\d+)", r"si_pid=(\d+)", r"kill\((\d+),",
            r"wait4\((\d+)", r"\[pid\s+(\d+)\]"):
    for m in re.finditer(pat, text):
        note(m.group(1))
for i, p in enumerate(pids, 1):
    text = re.sub(rf"(?<![\w.]){p}(?![\w.])", f"P{i}", text)
text = re.sub(r"si_uid=\d+", "si_uid=UID", text)
text = re.sub(r"0x[0-9a-f]{6,}", "PTR", text)
text = re.sub(r"/\* \d+ vars \*/", "/* N vars */", text)
sys.stdout.write(text)
