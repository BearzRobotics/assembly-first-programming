#!/usr/bin/env python3
"""memmap.py PROGRAM [COMMANDS...] - show where the running program keeps its data.
Starts PROGRAM, feeds it the given input lines (each ended by a newline), waits until it is asking for the next command, then
reads /proc/PID/maps (the memory map) and /proc/PID/mem (the memory itself) and prints:
  * every memory region: address, size, permissions, and what is in it,
  * the party and the undo stack: the `vec` records at the program's own symbols `party` and `undo` (found with nm), and
    which region each vec's storage pointer points into.
Usage:  python3 -I tour/memmap.py ./character          python3 -I tour/memmap.py ./character 7 Pip 8"""
import os, re, struct, subprocess, sys, time

def snapshot(prog, lines):
    p = subprocess.Popen([prog], stdin=subprocess.PIPE, stdout=subprocess.PIPE)
    os.set_blocking(p.stdout.fileno(), False)
    for l in lines:
        p.stdin.write(l.encode() + b"\n")
    p.stdin.flush()
    # The program is idle when it is blocked in read(): the kernel says so in /proc/PID/syscall (0 = read).
    for _ in range(400):
        try:
            if open(f"/proc/{p.pid}/syscall").read().split()[0] == "0":
                break
        except OSError:
            pass
        time.sleep(0.01)
    time.sleep(0.05)
    maps = open(f"/proc/{p.pid}/maps").read().splitlines()
    sym = {}
    for line in subprocess.run(["nm", prog], capture_output=True, text=True).stdout.splitlines():
        f = line.split()
        if len(f) == 3: sym[f[2]] = int(f[0], 16)
    mem = open(f"/proc/{p.pid}/mem", "rb")
    def read(addr, n):
        mem.seek(addr); return mem.read(n)
    vecs = {}
    for name in ("party", "undo"):
        data, length, cap, elem = struct.unpack("<QIII", read(sym[name], 20))
        vecs[name] = (sym[name], data, length, cap, elem)
    result = (maps, sym, vecs)
    p.kill(); p.wait()
    return result

def describe(maps, sym, vecs):
    regions = []
    for m in maps:
        f = m.split(None, 5)
        lo, hi = (int(x, 16) for x in f[0].split("-"))
        regions.append((lo, hi, f[1], f[5].strip() if len(f) > 5 else ""))
    return regions

if __name__ == "__main__":
    prog = os.path.abspath(sys.argv[1]); lines = sys.argv[2:]
    maps, sym, vecs = snapshot(prog, lines)
    regions = describe(maps, sym, vecs)
    print(f"{'region':33} {'size':>8}  perms  contents")
    for lo, hi, perms, name in regions:
        what = os.path.basename(name) if name.startswith("/") else (name or "(anonymous)")
        for vn, (addr, data, length, cap, elem) in vecs.items():
            if lo <= data < hi and data: what = f"the storage of `{vn}` (a vec block)"
        if name == "[stack]": what = "[stack]"
        for s in ("_start", "party", "undo", "choice"):
            if lo <= sym[s] < hi: what += f"   <- `{s}` is at {sym[s]:#x}"
        print(f"{lo:#014x}-{hi:#014x} {hi-lo:>8}  {perms}  {what}")
    print()
    print(f"{'vec':6} {'at':>10}  {'storage pointer':>16}  {'length':>6} {'capacity':>8} {'element size':>12}")
    for vn, (addr, data, length, cap, elem) in vecs.items():
        print(f"{vn:6} {addr:#10x}  {data:#16x}  {length:6} {cap:8} {elem:12}")
