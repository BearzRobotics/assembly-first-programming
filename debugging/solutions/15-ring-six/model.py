# model.py - an independent model of the six-slot ring (fixed.asm), using Python's collections.deque with capacity 6.
import sys
from collections import deque
q = deque()
for raw in sys.stdin:
    line = raw.rstrip("\n")
    if line == "d":
        print(f"dequeued {q.popleft()}" if q else "empty")
    elif line == "p":
        print("queue:" + ("".join(f" {x}" for x in q) if q else " (empty)"))
    elif line.startswith("e ") and line[2:].isdigit() and int(line[2:]) < 2**32:
        if len(q) >= 6:
            print("full")
        else:
            q.append(int(line[2:])); print(f"enqueued {int(line[2:])}")
    else:
        print("unknown command")
