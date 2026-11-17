#!/usr/bin/env python3
"""strerror_table.py - recover a table from a stripped program without running it.

curl_easy_strerror(CURLcode) is a `switch`: the compiler turned it into a bounds check, a jump table of 32-bit offsets and,
at each target, `lea rax, [rip+string]; ret`. Starting from nothing but the function's address (found in Chapter 7's way,
or from the answer key), this script reads the jump table out of the file, follows every entry to the string it returns, and
prints  code -> message.

    python3 strerror_table.py [CODE ...]       print those codes (default: all), from the STRIPPED binary
    python3 strerror_table.py --count          how many codes the table covers, and how many distinct messages"""
import os, re, struct, subprocess, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))   # python3 -I does not do it
import curlkey

path = curlkey.STRIPPED
FUNC = curlkey.by_name("curl_easy_strerror")[0]                    # the only thing taken from the answer key

sections = []                                                       # (vaddr, file offset, size, name)
for l in subprocess.run(["readelf", "-SW", path], capture_output=True, text=True).stdout.splitlines():
    m = re.search(r"\]\s+(\.\S+)\s+\S+\s+([0-9a-f]+)\s+([0-9a-f]+)\s+([0-9a-f]+)", l)
    if m:
        sections.append((int(m.group(2), 16), int(m.group(3), 16), int(m.group(4), 16), m.group(1)))
blob = open(path, "rb").read()


def read(vaddr, n):
    for va, off, size, _ in sections:
        if va <= vaddr < va + size:
            return blob[off + vaddr - va: off + vaddr - va + n]
    raise ValueError(hex(vaddr))


def cstr(vaddr):
    b = read(vaddr, 200)
    return b[:b.index(b"\0")].decode()


dis = subprocess.run(["objdump", "-d", "-M", "intel", "--no-show-raw-insn", f"--start-address={FUNC:#x}",
                      f"--stop-address={FUNC + curlkey.by_name('curl_easy_strerror')[1]:#x}", path],
                     capture_output=True, text=True).stdout
lines = [re.match(r"\s*([0-9a-f]+):\t(\S+)\s*(.*)", l) for l in dis.splitlines()]
lines = [m for m in lines if m]
code = {int(m.group(1), 16): (m.group(2), m.group(3)) for m in lines}
# 1. the bounds check:  cmp edi, N ; ja default
limit = next(int(rest.split(",")[1], 16) for op, rest in code.values() if op == "cmp" and rest.startswith("edi"))
# 2. the table:  lea rdx, [rip+...] # TABLE
table = next(int(re.search(r"# ([0-9a-f]+)", rest).group(1), 16) for op, rest in code.values() if op == "lea" and rest.startswith("rdx"))
# 3. the default string: the first  lea rax, [rip+...] # STR  after the jump (the fall-through of the 'ja')
default = next(int(re.search(r"# ([0-9a-f]+)", rest).group(1), 16) for a, (op, rest) in sorted(code.items())
               if op == "lea" and rest.startswith("rax"))
messages = {}
for i in range(limit + 1):
    off = struct.unpack("<i", read(table + 4 * i, 4))[0]
    target = table + off                                            # offsets are relative to the table's address
    op, rest = code[target]
    assert op == "lea" and rest.startswith("rax"), (i, op, rest)
    messages[i] = cstr(int(re.search(r"# ([0-9a-f]+)", rest).group(1), 16))

if sys.argv[1:] == ["--count"]:
    print(f"bounds check: codes 0 to {limit}  ({limit + 1} entries); jump table at {table:#x}; "
          f"{len(set(messages.values()))} distinct messages; anything else returns {cstr(default)!r}")
else:
    wanted = [int(a) for a in sys.argv[1:]] or sorted(messages)
    for i in wanted:
        print(f"{i:>3}  {messages.get(i, cstr(default))}")
