#!/usr/bin/env python3
"""mu_ref.py FILE - a reference interpreter for mu programs with NO garbage collector: Python's own memory management does the job.
The collector in src/vm.zig is correct when it prints exactly what this program prints."""
import sys

OPS = {"push", "cons", "car", "cdr", "add", "sub", "dup", "drop", "swap", "isobj", "load", "store", "jmp", "jmpz", "print", "gc", "halt"}


def wrap(n):
    n &= (1 << 64) - 1
    return n - (1 << 64) if n >= 1 << 63 else n


def parse(text):
    labels, prog, pending = {}, [], []
    for raw in text.split("\n"):
        line = raw.split("#")[0].strip()
        if not line:
            continue
        if line.endswith(":"):
            labels[line[:-1]] = len(prog)
            continue
        parts = line.split()
        op = parts[0]
        if op not in OPS:
            raise SyntaxError(line)
        if op in ("jmp", "jmpz"):
            pending.append((len(prog), parts[1]))
            prog.append([op, 0])
        else:
            prog.append([op, int(parts[1]) if len(parts) > 1 else 0])
    for at, name in pending:
        prog[at][1] = labels[name]
    return prog


def run(prog):
    out, stack, locs, pc = [], [], [0] * 16, 0
    while pc < len(prog):
        op, arg = prog[pc]
        pc += 1
        if op == "push":
            stack.append(arg)
        elif op == "cons":
            cdr, car = stack.pop(), stack.pop()
            stack.append([car, cdr])
        elif op == "car":
            stack.append(stack.pop()[0])
        elif op == "cdr":
            stack.append(stack.pop()[1])
        elif op == "add":
            b, a = stack.pop(), stack.pop()
            stack.append(wrap(a + b))
        elif op == "sub":
            b, a = stack.pop(), stack.pop()
            stack.append(wrap(a - b))
        elif op == "dup":
            stack.append(stack[-1])
        elif op == "drop":
            stack.pop()
        elif op == "swap":
            stack[-1], stack[-2] = stack[-2], stack[-1]
        elif op == "isobj":
            stack.append(int(isinstance(stack.pop(), list)))
        elif op == "load":
            stack.append(locs[arg])
        elif op == "store":
            locs[arg] = stack.pop()
        elif op == "jmp":
            pc = arg
        elif op == "jmpz":
            if stack.pop() == 0:
                pc = arg
        elif op == "print":
            out.append(str(stack.pop()))
        elif op == "halt":
            break
    return "".join(l + "\n" for l in out)


if __name__ == "__main__":
    sys.stdout.write(run(parse(open(sys.argv[1]).read())))
