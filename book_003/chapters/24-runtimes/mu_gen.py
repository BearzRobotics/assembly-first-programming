#!/usr/bin/env python3
"""mu_gen.py SEED - print a random, valid mu program: straight-line code that builds and drops pairs, keeps some in local slots,
and at the end prints every integer reachable from the locals and the stack (so a pair that was wrongly freed shows up)."""
import random
import sys


def dump(abs_value, out):
    """Code that consumes the value on top of the stack and prints every integer in it."""
    if abs_value == "i":
        out.append("print")
    else:
        out.append("dup")
        out.append("car")
        dump(abs_value[1], out)
        out.append("cdr")
        dump(abs_value[2], out)


def generate(seed, length=150):
    rnd = random.Random(seed)
    out, stack, locs = [], [], ["i"] * 16
    while len(out) < length:
        choices = ["push", "push", "store", "load", "load", "gc"]
        if len(stack) >= 2:
            choices += ["cons"] * 6
            if stack[-1] == "i" and stack[-2] == "i":
                choices += ["add", "sub"]
            choices += ["swap"]
        if stack:
            choices += ["dup", "drop", "drop", "isobj"]
            if stack[-1] != "i":
                choices += ["car", "cdr", "car"]
            if stack[-1] == "i":
                choices += ["print"]
        if len(stack) > 24:
            choices = ["drop", "drop", "store"] + (["cons"] if len(stack) >= 2 else [])
        op = rnd.choice(choices)
        if op == "push":
            out.append(f"push {rnd.randint(0, 9)}")
            stack.append("i")
        elif op == "cons":
            b, a = stack.pop(), stack.pop()
            out.append("cons")
            stack.append(("p", a, b))
        elif op == "car":
            out.append("car")
            stack.append(stack.pop()[1])
        elif op == "cdr":
            out.append("cdr")
            stack.append(stack.pop()[2])
        elif op in ("add", "sub"):
            stack.pop()
            stack.pop()
            out.append(op)
            stack.append("i")
        elif op == "dup":
            out.append("dup")
            stack.append(stack[-1])
        elif op == "drop":
            out.append("drop")
            stack.pop()
        elif op == "swap":
            out.append("swap")
            stack[-1], stack[-2] = stack[-2], stack[-1]
        elif op == "isobj":
            stack.pop()
            out.append("isobj")
            stack.append("i")
        elif op == "load":
            k = rnd.randrange(16)
            out.append(f"load {k}")
            stack.append(locs[k])
        elif op == "store" and stack:
            k = rnd.randrange(4)                      # few slots, so values are overwritten (and become garbage) often
            out.append(f"store {k}")
            locs[k] = stack.pop()
        elif op == "print":
            out.append("print")
            stack.pop()
        elif op == "gc":
            out.append("gc")
    for k in range(16):
        if locs[k] != "i":
            out.append(f"load {k}")
            dump(locs[k], out)
    while stack:
        dump(stack.pop(), out)
    return "\n".join(out) + "\n"


if __name__ == "__main__":
    sys.stdout.write(generate(int(sys.argv[1])))
