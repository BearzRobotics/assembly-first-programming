#!/usr/bin/env python3
"""addrtaken.py - find the functions that nothing CALLS but something takes the ADDRESS of: callbacks.

    python3 addrtaken.py [NAME ...]       summary, and who takes the address of each named function

A callback is passed to another function as a pointer (curl_easy_setopt(h, CURLOPT_WRITEFUNCTION, tool_write_cb)): the code that
installs it contains `lea rdx, [rip + function]`, and no `call` of that function exists anywhere. So a function that is the target
of a lea (or is stored in a table of pointers) and of no direct call is a callback or a method in a table.
The stripped program is analysed; the symbol build is used only to put names on the results."""
import os, re, subprocess, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "09-following-data-through-a-program"))
import curlkey

path = curlkey.STRIPPED
dis = subprocess.run(["objdump", "-d", "-j", ".text", "-M", "intel", "--no-show-raw-insn", path], capture_output=True, text=True).stdout
text = None
for l in subprocess.run(["readelf", "-SW", path], capture_output=True, text=True).stdout.splitlines():
    m = re.search(r"\]\s+\.text\s+\S+\s+([0-9a-f]+)\s+[0-9a-f]+\s+([0-9a-f]+)", l)
    if m:
        text = (int(m.group(1), 16), int(m.group(1), 16) + int(m.group(2), 16))
calls, endbr, loaded = set(), set(), {}          # loaded: function address -> [addresses of the lea instructions]
for line in dis.splitlines():
    m = re.match(r"\s*([0-9a-f]+):\t(\S+)\s*(.*)", line)
    if not m:
        continue
    a, op, rest = int(m.group(1), 16), m.group(2), m.group(3)
    if op == "endbr64":
        endbr.add(a)
    elif op == "call":
        t = re.match(r"(?:0x)?([0-9a-f]+)\b", rest)
        if t and not rest.startswith(("QWORD", "[")):
            calls.add(int(t.group(1), 16))
    elif op == "lea":
        t = re.search(r"# ([0-9a-f]+) ", rest + " ")
        if t and text[0] <= int(t.group(1), 16) < text[1]:
            loaded.setdefault(int(t.group(1), 16), []).append(a)
starts = calls | endbr
candidates = {f: sites for f, sites in loaded.items() if f in starts}
never_called = {f: s for f, s in candidates.items() if f not in calls}
print(f"{len(loaded)} text addresses are loaded with lea [rip+X]; {len(candidates)} of them are function starts;")
print(f"{len(never_called)} of those functions are never the target of a direct call: they are only ever reached through a pointer")
for name in sys.argv[1:]:
    addr = curlkey.by_name(name)[0]
    sites = loaded.get(addr, [])
    called = addr in calls
    who = ", ".join(f"{curlkey.func_at(s)[0]}+{curlkey.func_at(s)[2]:#x}" for s in sites) or "nobody"
    print(f"  {name:<18} at {addr:#x}: direct calls: {'yes' if called else 'no'}; address loaded by {who}")
