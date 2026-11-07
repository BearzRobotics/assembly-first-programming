# model_lists.py - an independent model of lists.asm, using a Python list (the walk counts are computed from it).
import sys
a = []
for raw in sys.stdin:
    line = raw.rstrip("\n")
    cmd = line[:1]
    if line == "p":
        print("list:" + ("".join(f" {x}" for x in a) if a else " (empty)"))
    elif line == "v":
        a.reverse(); print("reversed")
    elif cmd in "fbr" and cmd and line[1:2] == " " and line[2:].isdigit() and int(line[2:]) < 2**32:
        n = int(line[2:])
        if cmd == "f":
            a.insert(0, n); print("ok")
        elif cmd == "b":
            print(f"ok (walked {len(a)} nodes)"); a.append(n)
        else:
            if n in a:
                i = a.index(n); del a[i]; print(f"removed (checked {i + 1} nodes)")
            else:
                print(f"not found (checked {len(a)} nodes)")
    else:
        print("unknown command")
