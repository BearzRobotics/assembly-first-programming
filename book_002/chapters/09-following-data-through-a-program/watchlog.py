#!/usr/bin/env python3
"""watchlog.py - who touches one byte of memory? Runs a program under gdb, stops on entry to a function, puts a hardware
access watchpoint on the byte its first argument points to, and lists every read and write the program makes after that.

    python3 watchlog.py PROGRAM KEY ENTRY INPUT [HITS]

PROGRAM is the (possibly stripped) program, KEY the same program with symbols (only used to put names to addresses),
ENTRY the address of the function to stop in (hex), INPUT a file for standard input, HITS how many accesses to list (default 4).
Addresses inside the program are printed with the key's function name; anything else is 'libc'. Stack addresses are not printed:
they change with the environment, and the book never pins them."""
import re, subprocess, sys, tempfile, os, bisect

prog, key, entry, infile = sys.argv[1:5]
hits = int(sys.argv[5]) if len(sys.argv) > 5 else 4

syms = []
for line in subprocess.run(["nm", "-S", "-n", "--defined-only", key], capture_output=True, text=True).stdout.splitlines():
    p = line.split()
    if len(p) == 4 and p[2] in "tT":
        syms.append((int(p[0], 16), int(p[1], 16), p[3]))
starts = [s[0] for s in syms]
text_lo = min(starts)
text_hi = max(a + s for a, s, _ in syms)


def name_of(pc):
    if not (text_lo <= pc < text_hi):
        return "libc"
    i = bisect.bisect_right(starts, pc) - 1
    a, s, n = syms[i]
    return n if pc < a + s else "?"


script = f"""set debuginfod enabled off
set pagination off
set startup-with-shell on
break *{entry}
run < {os.path.abspath(infile)}
eval "awatch *(char*)%#lx", $rdi
delete 1
""" + "continue\n" * hits + "kill\n"
with tempfile.NamedTemporaryFile("w", suffix=".gdb", delete=False) as f:
    f.write(script)
    gdbfile = f.name
out = subprocess.run(["gdb", "-batch", "-x", gdbfile, prog], capture_output=True, text=True, timeout=300).stdout
os.unlink(gdbfile)
rows = []
for m in re.finditer(r"watchpoint \d+: [^\n]*\n\n(Old value|Value) = [^\n]*\n(?:New value = [^\n]*\n)?([^\n]*)", out):
    kind = "write" if m.group(1) == "Old value" else "read"
    loc = re.match(r"(0x[0-9a-f]+) in ", m.group(2))
    pc = int(loc.group(1), 16) if loc else None
    rows.append((kind, pc, name_of(pc) if pc else "libc"))
print(f"{'#':>2}  {'access':6}  {'pc':>10}  in")
for i, (kind, pc, where) in enumerate(rows[:hits], 1):
    shown = f"{pc:#x}" if where not in ("libc",) and pc else "-"
    print(f"{i:>2}  {kind:6}  {shown:>10}  {where}")
