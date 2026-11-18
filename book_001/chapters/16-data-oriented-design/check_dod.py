#!/usr/bin/env python3
"""check_dod.py - check Chapter 16's programs against an independent model, and (with --bench) time them.

  python3 -I check_dod.py            build small versions of every program, compare every checksum with the model
  python3 -I check_dod.py --bench    run the full-size programs from `make` five times each and print the best times
Run from this directory (make test / make bench do that).
"""
import re
import subprocess
import sys

M = 0xFFFFFFFF


def make_characters(n):
    """The same pseudo-random characters dod.asm builds: two numbers from a linear congruential generator each."""
    r = 12345
    out = []
    for _ in range(n):
        r = (r * 1664525 + 1013904223) & M
        xp = (r >> 20) & 1023
        r = (r * 1664525 + 1013904223) & M
        hp_max = 8 + ((r >> 24) & 31)
        hp_cur = hp_max - ((r >> 16) & 7)
        out.append((xp, hp_max, hp_cur))
    return out


def expected(mode, n, passes):
    chars = make_characters(n)
    if mode <= 3:
        return sum(c[0] for c in chars) & M
    return sum(min(c[1], c[2] + passes) for c in chars) & M


def run(prog):
    out = subprocess.run([prog], capture_output=True, text=True, timeout=120).stdout
    m = re.fullmatch(r"checksum (\d+)\ntime (\d+) ms\n", out)
    if not m:
        sys.exit(f"unexpected output from {prog}: {out!r}")
    return int(m.group(1)), int(m.group(2))


def build(args):
    subprocess.run(["make", "-s", *args], check=True, stdout=subprocess.DEVNULL)


def test():
    failed = 0
    for n, passes in ((8, 1), (64, 3), (4096, 40), (100000, 33)):
        subprocess.run(["make", "-s", "clean"], check=True)
        build([f"N={n}", f"R={passes}", "dod_0", "dod_1", "dod_2", "dod_3", "dod_4", "dod_5", "dod_6"])
        for mode in range(7):
            got, _ = run(f"./dod_{mode}")
            want = expected(mode, n, passes)
            ok = got == want
            failed += not ok
            print(f"{'pass' if ok else 'FAIL'}  N={n} R={passes} mode {mode}: checksum {got}" + ("" if ok else f" (model says {want})"))
    # the stride programs: the value at read i is i, so the checksum is the sum of 0 .. COUNT-1 (mod 2^32)
    subprocess.run(["make", "-s", "clean"], check=True)
    work = 1 << 20
    build([f"WORK={work}", "stride_4", "stride_16", "stride_64", "stride_256"])
    for s in (4, 16, 64, 256):
        got, _ = run(f"./stride_{s}")
        count = work // s
        want = sum(range(count)) & M    # one pass's sum (the program prints the last pass)
        ok = got == want
        failed += not ok
        print(f"{'pass' if ok else 'FAIL'}  stride {s}: checksum {got}" + ("" if ok else f" (model says {want})"))
    subprocess.run(["make", "-s", "clean"], check=True)
    print("all checks passed" if not failed else f"{failed} FAILED")
    sys.exit(1 if failed else 0)


def bench():
    names = {0: "total xp, array of 52-byte records", 1: "total xp, array of 8-byte hot records",
             2: "total xp, one array of xp (scalar)", 3: "total xp, one array of xp (SSE2)",
             4: "heal, array of 52-byte records", 5: "heal, two arrays (scalar)", 6: "heal, two arrays (SSE2)"}
    for mode in range(7):
        best = min(run(f"./dod_{mode}")[1] for _ in range(5))
        print(f"dod_{mode}  {names[mode]:42} {best:5d} ms")
    for s in (4, 8, 16, 32, 64, 128, 256):
        best = min(run(f"./stride_{s}")[1] for _ in range(5))
        print(f"stride_{s:<4} one 4-byte read per {s:3d} bytes  {best:5d} ms")


if __name__ == "__main__":
    bench() if "--bench" in sys.argv else test()
