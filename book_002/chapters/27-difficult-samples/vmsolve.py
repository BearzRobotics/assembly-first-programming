#!/usr/bin/env python3
"""vmsolve.py BINARY [MAP] - solve the key of a vm.c program from its bytecode. The default MAP is vm1's (0=loadin,1=xori,2=addi,3=eq,4=end).
Each character is a group `loadin i, <operations>, eq t`; the operations are undone in reverse order starting from t."""
import sys
sys.path.insert(0, __import__("os").path.dirname(__import__("os").path.abspath(__file__)))
import vmtools

def solve(path, opmap):
    ops = [l.split() for l in vmtools.dis(path, opmap)]
    key, i, group = {}, 0, []
    for l in ops:
        name = l[1]
        if name == "end": break
        arg = int(l[2])
        if name == "loadin": pos, group = arg, []
        elif name == "eq":
            v = arg
            for op, a in reversed(group):
                if op == "xori": v ^= a
                elif op == "addi": v = (v - a) & 255
                elif op == "roli": v = ((v >> a) | (v << (8 - a))) & 255
            key[pos] = v
        else: group.append((name, arg))
    return bytes(key[i] for i in sorted(key)).decode()

if __name__ == "__main__":
    print(solve(sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else "0=loadin,1=xori,2=addi,3=eq,4=end"))
