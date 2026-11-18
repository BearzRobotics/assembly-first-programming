# model_arena.py - an independent model of arena.asm. It keeps a cursor and a stack of marks, nothing else.
import sys

CAP, MAXMARKS = 4096, 8
used = peak = 0
marks = []


def parse(line):
    """The command letter and its numbers, or None if the line is malformed (single spaces, digits only)."""
    if not line:
        return None
    if len(line) == 1:
        return line, []
    if line[1] != " ":
        return None
    nums = []
    for tok in line[2:].split(" "):
        if tok == "" or any(c not in "0123456789" for c in tok) or int(tok) >= 2**32:
            return None
        nums.append(int(tok))
    return (line[0], nums) if len(nums) <= 3 else None


for raw in sys.stdin:
    line = raw.rstrip("\n")
    p = parse(line) if len(line) <= 64 else None
    cmd, a = p if p else (None, None)
    if cmd == "a" and len(a) == 2:
        size, align = a
        if align == 0 or align & (align - 1) or align > 4096:
            print("bad alignment")
            continue
        start = (used + align - 1) // align * align
        if start > CAP or size > CAP - start:
            print("out of memory")
        else:
            used = start + size
            peak = max(peak, used)
            print(f"offset {start}")
    elif cmd == "m" and not a:
        if len(marks) >= MAXMARKS:
            print("too many marks")
        else:
            marks.append(used)
            print(f"mark {len(marks)} at {used}")
    elif cmd == "r" and not a:
        if not marks:
            print("no mark")
        else:
            m = marks.pop()
            if m > used:
                print("stale mark")
            else:
                used = m
                print(f"released to {m}")
    elif cmd == "x" and not a:
        print(f"reset (was {used})")
        used = 0
    elif cmd == "t" and len(a) == 1:
        if a[0] <= used:
            used = a[0]
            print(f"trimmed to {a[0]}")
        else:
            print("bad trim")
    elif cmd == "s" and not a:
        print(f"used {used} of {CAP}, peak {peak}, marks {len(marks)}")
    else:
        print("unknown command")
