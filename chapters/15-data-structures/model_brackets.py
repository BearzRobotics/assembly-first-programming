# model_brackets.py - an independent model of brackets.asm: reads lines on stdin, prints the verdict for each.
import sys
CLOSERS = {")": "(", "]": "[", "}": "{"}
def verdict(line):
    stack = []
    for i, c in enumerate(line, 1):
        if c in "([{":
            stack.append((i, c))
        elif c in CLOSERS:
            if not stack:
                return f"not balanced: unexpected '{c}' at position {i}"
            p, o = stack.pop()
            if o != CLOSERS[c]:
                return f"not balanced: '{c}' at position {i} does not match '{o}' from position {p}"
    if stack:
        p, o = stack[-1]
        return f"not balanced: '{o}' at position {p} is never closed"
    return "balanced"
for raw in sys.stdin:
    print(verdict(raw.rstrip("\n")))
