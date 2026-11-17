#!/usr/bin/env python3
"""Chapter 4, exercise 4: list the calls in main of a stripped program, and say which go to the PLT (library functions)
and which to the program's own functions.   python3 ex4-calls-in-main.py out/funcs_o1_stripped"""
import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.join(HERE, "..", "..", "..", "chapters", "04-reading-disassembly")
binary = sys.argv[1]
fm = subprocess.run([sys.executable, "-I", os.path.join(CH, "findmain.py"), binary], capture_output=True, text=True).stdout
main = int(re.search(r"main is at (0x[0-9a-f]+)", fm).group(1), 16)
# the PLT's address range
plt = [l for l in subprocess.run(["readelf", "-SW", binary], capture_output=True, text=True).stdout.splitlines() if " .plt" in l]
lo = int(plt[0].replace("[", " ").replace("]", " ").split()[3], 16)
hi = lo + int(plt[0].replace("[", " ").replace("]", " ").split()[5], 16)
text = subprocess.run(["objdump", "-d", "-M", "intel", "--no-show-raw-insn", f"--start-address={main:#x}", f"--stop-address={main + 400:#x}", binary],
                      capture_output=True, text=True).stdout
for line in text.splitlines():
    m = re.match(r"\s+([0-9a-f]+):\s+call\s+([0-9a-f]+)", line)
    if m:
        target = int(m.group(2), 16)
        kind = "library (through the PLT)" if lo <= target < hi else "the program's own function"
        print(f"{m.group(1)}: call {target:#x}  {kind}")
    if re.match(r"\s+[0-9a-f]+:\s+ret", line):
        break
