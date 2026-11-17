"""straceparse.py - read the text that `strace -f -o FILE` writes: yield (pid, name, args, result, errno) for every completed call.
Lines that strace splits ("<unfinished ...>" / "resumed>") are rejoined; signals and exit notices are yielded as ('--- SIGxxx', ...) / ('+++', ...)."""
import re

CALL = re.compile(r"^(?:(\d+)\s+)?(\w+)\((.*)\)\s+=\s+(-?\d+|\?|0x[0-9a-f]+)(?:\s+([A-Z][A-Z0-9_]+))?")


def calls(path):
    pending = {}
    for raw in open(path, encoding="utf-8", errors="replace"):
        line = raw.rstrip("\n")
        if not line or line.startswith(" >"):          # blank, or a stack frame printed by `strace -k`
            continue
        m = re.match(r"^(?:(\d+)\s+)?(\w+)\((.*) <unfinished \.\.\.>$", line)
        if m:
            pending[m.group(1)] = (m.group(2), m.group(3))
            continue
        m = re.match(r"^(?:(\d+)\s+)?<\.\.\. (\w+) resumed>(.*)$", line)
        if m and m.group(1) in pending:
            name, head = pending.pop(m.group(1))
            line = f"{m.group(1) + ' ' if m.group(1) else ''}{name}({head}{m.group(3)}"
        m = CALL.match(line)
        if m:
            pid, name, args, ret, err = m.groups()
            yield pid or "", name, args, ret, err or ""
            continue
        m = re.match(r"^(?:(\d+)\s+)?(---|\+\+\+) (.*) (---|\+\+\+)$", line)
        if m:
            yield m.group(1) or "", m.group(2), m.group(3), "", ""
