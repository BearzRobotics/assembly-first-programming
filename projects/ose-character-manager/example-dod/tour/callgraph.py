#!/usr/bin/env python3
"""callgraph.py [ROOT] - print who calls whom in the program, read from the source (character.asm and everything it includes).
A FUNCTION here is a label in a code section (.text) that does not start with ".L"; an edge is a `call NAME` or `jmp NAME`
(a tail call) inside it. Usage:   python3 -I tour/callgraph.py            the tree below _start
                                  python3 -I tour/callgraph.py NAME       the tree below NAME      (--depth N: only N levels)
                                  python3 -I tour/callgraph.py --callers NAME   who calls NAME
                                  python3 -I tour/callgraph.py --count          how many functions the program has"""
import os, re, sys
HERE = os.path.dirname(os.path.abspath(__file__))
STAGE = os.path.join(HERE, "..")
LIB = os.path.join(STAGE, "..", "lib")

def source_lines(path, seen=None):
    """The file's lines with .include directives replaced by the included file's lines (searching the stage, then lib/)."""
    seen = seen if seen is not None else set()
    for line in open(path):
        m = re.match(r'\s*\.include\s+"([^"]+)"', line)
        if m:
            for d in (os.path.dirname(path), STAGE, LIB):
                f = os.path.join(d, m.group(1))
                if os.path.exists(f):
                    if f not in seen:
                        seen.add(f)
                        yield from source_lines(f, seen)
                    break
            continue
        yield line

def parse():
    funcs, calls, order = set(), {}, []
    section, cur = ".text", None
    for raw in source_lines(os.path.join(STAGE, "character.asm")):
        line = raw.split("#")[0].rstrip()
        s = line.strip()
        m = re.match(r"\.(text|data|bss)\b", s)
        if m: section = "." + m.group(1); continue
        if s.startswith(".section"): section = ".rodata" if "rodata" in s else section; continue
        m = re.match(r"^([A-Za-z_][\w.]*):", line)
        if m and section == ".text" and not m.group(1).startswith(".L") and not m.group(1).startswith("."):
            cur = m.group(1); funcs.add(cur); calls.setdefault(cur, []); order.append(cur); continue
        if m and section != ".text": cur = None; continue
        m = re.match(r"\s+(call|jmp)\s+([A-Za-z_]\w*)\s*$", line)
        if m and cur and m.group(2) not in calls[cur]: calls[cur].append(m.group(2))
        if cur and re.match(r"\s+say\s+\w+", line) and "write_buf" not in calls[cur]:
            calls[cur].append("write_buf")           # the say macro expands to a call to write_buf
    for f in calls: calls[f] = [c for c in calls[f] if c in funcs and c != f]
    return funcs, calls, order

def tree(calls, name, depth=0, path=(), limit=99):
    out = []
    if depth >= limit: return out
    for c in calls.get(name, []):
        again = c in path
        out.append("    " * depth + "- " + c + ("  (recursive)" if again else ""))
        if not again: out += tree(calls, c, depth + 1, path + (c,), limit)
    return out

if __name__ == "__main__":
    funcs, calls, order = parse()
    args = sys.argv[1:]
    limit = 99
    if "--depth" in args:
        i = args.index("--depth"); limit = int(args[i + 1]); del args[i:i + 2]
    sys.argv = [sys.argv[0]] + args
    if sys.argv[1:2] == ["--count"]:
        print(len(funcs))
    elif len(sys.argv) > 2 and sys.argv[1] == "--callers":
        print("\n".join(sorted(f for f, cs in calls.items() if sys.argv[2] in cs)))
    else:
        root = sys.argv[1] if len(sys.argv) > 1 else "_start"
        print(root); print("\n".join(tree(calls, root, limit=limit)))
