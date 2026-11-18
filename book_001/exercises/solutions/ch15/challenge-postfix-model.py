# challenge-postfix-model.py - independent model of challenge-postfix.asm.
import sys
M = 2**32
def ev(line):
    st = []
    for tok in line.split(" "):
        if tok == "":
            continue
        if tok in ("+", "-", "*"):
            if len(st) < 2: return "stack underflow"
            b = st.pop(); a = st.pop()
            if tok == "+": r = a + b
            elif tok == "-": r = a - b
            else: r = a * b
            if r < 0: return "negative result"
            if r >= M: return "overflow"
            st.append(r)
        elif tok.isascii() and tok.isdigit() and int(tok) < M:
            st.append(int(tok))
        else:
            return "bad token"
    if not st: return "empty expression"
    if len(st) > 1: return "too many values"
    return str(st[0])
for raw in sys.stdin: print(ev(raw.rstrip("\n")))
