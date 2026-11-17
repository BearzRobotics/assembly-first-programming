#!/usr/bin/env python3
"""source_graph.py MULTI_C - the transfer state machine as the SOURCE of curl (lib/multi.c) defines it: the answer key for what you
recover from the binary in section 12.7.

For each `case MSTATE_X:` of the switch in multi_runsingle() it finds the handler function the case calls, collects every
`multistate(data, MSTATE_Y)` written directly in that handler, and prints the edges X -> Y. Calls to multistate() that are not in a handler
(when a handle is added, or at the end of multi_runsingle) are printed last, with the function they are in. Transitions made by helpers that a
handler calls (e.g. a rate-limit check) are not followed: the list is what the handlers themselves say.
"""
import re, sys

src = open(sys.argv[1], encoding="utf-8").read().split("\n")
# function bodies: a definition starts at column 0 and its body ends at the first "}" in column 0
funcs = {}
i = 0
while i < len(src):
    m = re.match(r"^(?:static\s+)?[A-Za-z_][\w\s\*]*?\b(\w+)\($", src[i]) or re.match(r"^(?:static\s+)?[A-Za-z_][\w\s\*]*?\b(\w+)\(.*[,)]$", src[i])
    if m and not src[i].startswith(("#", " ", "\t")):
        j = i
        while j < len(src) and src[j] != "{":
            j += 1
        k = j
        while k < len(src) and src[k] != "}":
            k += 1
        if j < len(src) and k < len(src) and j - i < 6:
            funcs[m.group(1)] = (i + 1, k + 1)
            i = k
    i += 1
run0, run1 = funcs["multi_runsingle"]
body = "\n".join(src[run0 - 1:run1])
handler = {}
for m in re.finditer(r"case MSTATE_(\w+):((?:\s*case MSTATE_\w+:)*)([^;]*?)(?:mresult = (\w+)\()?", body):
    pass
pending = []
for line in src[run0 - 1:run1]:
    m = re.match(r"\s*case MSTATE_(\w+):", line)
    if m:
        pending.append(m.group(1))
    m = re.search(r"mresult = (\w+)\(", line)
    if m and pending:
        for st in pending:
            handler[st] = m.group(1)
        pending = []
    if re.match(r"\s*break;", line):
        pending = []


def targets(name, depth=0, seen=None):
    seen = seen or set()
    if name in seen or name not in funcs:
        return []
    seen.add(name)
    a, b = funcs[name]
    text = "\n".join(src[a - 1:b])
    out = [(m.group(1), a + text[:m.start()].count("\n")) for m in re.finditer(r"multistate\(data, MSTATE_(\w+)\)", text)]
    if depth:
        for callee in re.findall(r"\b(\w+)\(", text):
            if callee != name and callee in funcs and callee != "multi_runsingle":
                out += targets(callee, depth - 1, seen)
    return out


order = ["INIT", "PENDING", "SETUP", "CONNECT", "CONNECTING", "PROTOCONNECT", "PROTOCONNECTING", "DO", "DOING", "DOING_MORE", "DID",
         "PERFORMING", "RATELIMITING", "DONE", "COMPLETED", "MSGSENT"]
edges = set()
handlers = set(handler.values())
for st in order:
    h = handler.get(st)
    if h:
        for t, line in targets(h):
            edges.add((st, t))
for st in order:
    outs = sorted({t for a, t in edges if a == st}, key=order.index)
    print(f"{st:<16} -> {', '.join(outs) if outs else '-'}")
print("outside the handlers:")
for name, (a, b) in funcs.items():
    if name in handlers:
        continue
    text = "\n".join(src[a - 1:b])
    for m in re.finditer(r"multistate\(data, MSTATE_(\w+)\)", text):
        print(f"  {name} sets {m.group(1)} (line {a + text[:m.start()].count(chr(10))})")
