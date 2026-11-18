#!/usr/bin/env python3
"""memmap.py PROGRAM [COMMANDS...] - show where the running program keeps its data.
Starts PROGRAM, feeds it the given input lines (each ended by a newline), waits until it is asking for the next command, then
reads /proc/PID/maps (the memory map) and /proc/PID/mem (the memory itself) and prints:
  * every memory region: address, size, permissions, and what is in it,
  * the party and the undo stack: the `vec` descriptors at the program's own symbols `party` and `grave` (the undo stack): seven of each in a row,
    one per column: xp, hp_max, hp_cur, name, class, level, scores; and `grave_from` (found with nm), and which region each vec's storage
    pointer points into;
  * the name index (Chapter 17), the hash table at the symbol `index`: shown in the same table as a pseudo-vec whose `length` is the
    number of entries, `capacity` the number of slots, and `element size` 8 (one slot: hash and row).
Usage:  python3 -I tour/memmap.py ./character          python3 -I tour/memmap.py ./character 7 Pip 8"""
import os, re, struct, subprocess, sys, time

COLUMNS = ("xp", "hp_max", "hp_cur", "name", "class", "level", "scores")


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
    VEC = 24                                        # vec_size: the descriptor is 20 bytes, rounded up to a multiple of 8
    for k, col in enumerate(COLUMNS):               # the party: seven vecs one after another (lib/party_functions.inc)
        addr = sym["party"] + k * VEC
        data, length, cap, elem = struct.unpack("<QIII", read(addr, 20))
        vecs["party." + col] = (addr, data, length, cap, elem)
    for k, col in enumerate(COLUMNS):               # the graveyard (the undo stack): also seven column vecs
        addr = sym["grave"] + k * VEC
        data, length, cap, elem = struct.unpack("<QIII", read(addr, 20))
        vecs["grave." + col] = (addr, data, length, cap, elem)
    data, length, cap, elem = struct.unpack("<QIII", read(sym["grave_from"], 20))
    vecs["grave_from"] = (sym["grave_from"], data, length, cap, elem)
    slots, mask, count = struct.unpack("<QII", read(sym["index"], 16))      # the hash table (lib/hash_functions.inc: slots, mask, count)
    vecs["index"] = (sym["index"], slots, count, (mask + 1) if slots else 0, 8)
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
        inside = [vn for vn, (addr, data, length, cap, elem) in vecs.items() if data and lo <= data < hi]
        if inside:
            what = "the storage of " + ", ".join(f"`{vn}`" for vn in inside) + (" (one vec block each)" if len(inside) > 1 else " (a vec block)")
        if name == "[stack]": what = "[stack]"
        for s in ("_start", "party", "grave", "choice"):
            if lo <= sym[s] < hi: what += f"   <- `{s}` is at {sym[s]:#x}"
        print(f"{lo:#014x}-{hi:#014x} {hi-lo:>8}  {perms}  {what}")
    print()
    print(f"{'vec':14} {'at':>10}  {'storage pointer':>16}  {'length':>6} {'capacity':>8} {'element size':>12}")
    for vn, (addr, data, length, cap, elem) in vecs.items():
        print(f"{vn:14} {addr:#10x}  {data:#16x}  {length:6} {cap:8} {elem:12}")
