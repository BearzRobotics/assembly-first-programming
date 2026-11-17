#!/usr/bin/env python3
"""apitrace.py PROGRAM.exe [ARGS] - show which Windows API calls a program makes, and what each one calls below it.

It runs the program under Wine with WINEDEBUG=+relay (Wine's own call tracer: it logs every call and return of every DLL function),
keeps the thread of the program (found by the first call that mentions its file name), and prints for every call that the PROGRAM ITSELF makes (the return address is in the
program's image) the chain of the first calls below it, down to the NT system-call layer (NtXxx in NTDLL). Wine's DLLs are Wine's
code: this shows the SHAPE of the layering, which Windows shares, with Wine's names. Options:
  --only NAME[,NAME...]   only the program calls to these functions
  --below                 also print every nested call, indented (long)
  --strings               print the text arguments (the quoted strings) of the program's own calls instead of the chain below them
  --image-base HEX        the address range of the program (default: 0x140000000..0x150000000)"""
import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
LINE = re.compile(r"^([0-9a-f]{4}):(Call|Ret ) +([\w.@$?]+)\((.*)\)(.*)$")


def run(argv):
    env = dict(os.environ, WINEDEBUG="+relay")
    p = subprocess.run([os.path.join(HERE, "winerun.sh")] + argv, env=env, capture_output=True, text=True, timeout=600)
    return p.stderr.splitlines(), p.stdout


def main(args):
    only, below, strings = None, False, False
    base_lo, base_hi = 0x140000000, 0x150000000
    while args and args[0].startswith("--"):
        if args[0] == "--only":
            only = set(args[1].split(","))
            args = args[2:]
        elif args[0] == "--strings":
            strings = True
            args = args[1:]
        elif args[0] == "--below":
            below = True
            args = args[1:]
        elif args[0] == "--image-base":
            base_lo = int(args[1], 16)
            base_hi = base_lo + 0x10000000
            args = args[2:]
        else:
            break
    lines, _ = run(args)
    exe = os.path.basename(args[0]).lower()
    # the program's thread: the one whose first call comes from the program image
    tid = None
    events = []
    for l in lines:
        m = LINE.match(l)
        if not m:
            continue
        t, kind, fn, argtext, tail = m.groups()
        r = re.search(r"\bret=([0-9a-f]+)", tail)
        events.append((t, kind.strip(), fn, argtext, int(r.group(1), 16) if r else None))
    for t, kind, fn, argtext, ret in events:        # the first call that mentions the program's own file name: its command line
        if kind == "Call" and exe in argtext.lower().replace("\\\\", "\\"):
            tid = t
            break
    stack, out, cur = [], [], None
    for t, kind, fn, argtext, ret in events:
        if t != tid:
            continue
        if kind == "Call":
            if cur is None and ret and base_lo <= ret < base_hi:
                cur = [fn, [], len(stack), argtext]
                out.append(cur)
            elif cur is not None:
                cur[1].append((len(stack) - cur[2], fn))
            stack.append(fn)
        else:
            if stack:
                stack.pop()
            if cur is not None and len(stack) == cur[2]:
                cur = None
    for fn, kids, _d, argtext in out:
        if only and fn.split(".")[-1] not in only and fn not in only:
            continue
        if strings:
            q = re.findall(r'L?"((?:[^"\\\\]|\\\\.)*)"', argtext)
            if q:
                print(fn + "  " + "  ".join("'" + s.replace("\\\\", "\\") + "'" for s in q))
            continue
        if below:
            print(fn)
            for depth, k in kids:
                print("  " * depth + k)
        else:
            chain = [k for d, k in kids if k.split(".")[-1].startswith(("Nt", "Zw"))]
            seen = []
            for k in chain:
                if k not in seen:
                    seen.append(k)
            print(fn + (" -> " + ", ".join(seen) if seen else ""))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
