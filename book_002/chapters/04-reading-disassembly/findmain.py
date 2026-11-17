#!/usr/bin/env python3
"""findmain.py BINARY - find the address of main in a (possibly stripped) program that uses the C runtime.

The kernel starts the program at its entry point, _start, in the C runtime's start-up code. That code calls
__libc_start_main(main, argc, argv, ...), and the first argument goes in rdi: so the instruction that loads rdi just before
the call names main. A fixed-address program uses  mov rdi, ADDRESS ; a PIE uses  lea rdi, [rip + OFFSET]  and objdump
writes the resulting address after a '#'.
"""
import re
import subprocess
import sys

binary = sys.argv[1]
entry = int(re.search(r"start address (0x[0-9a-f]+)", subprocess.run(["objdump", "-f", binary], capture_output=True, text=True).stdout).group(1), 16)
text = subprocess.run(["objdump", "-d", "-M", "intel", "--no-show-raw-insn", f"--start-address={entry:#x}", f"--stop-address={entry + 64:#x}", binary],
                      capture_output=True, text=True).stdout
last_rdi = None
for line in text.splitlines():
    m = re.match(r"\s+[0-9a-f]+:\s+(\w+)\s*(.*)", line)
    if not m:
        continue
    op, args = m.groups()
    if op == "mov" and args.startswith("rdi,0x"):
        last_rdi = int(args.split(",")[1], 16)
    elif op == "lea" and args.startswith("rdi,["):
        last_rdi = int(re.search(r"# ([0-9a-f]+)", args).group(1), 16)
    elif op == "call" and last_rdi is not None:
        print(f"entry point {entry:#x}; main is at {last_rdi:#x}")
        sys.exit(0)
sys.exit("did not find a call to __libc_start_main with main in rdi")
