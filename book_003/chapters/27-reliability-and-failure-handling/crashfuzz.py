#!/usr/bin/env python3
"""crashfuzz.py - cut the power in the middle of random write sequences and check what recovery finds.

For each case: a random list of put/del operations is fed to `kvlog serve FILE --commit-every N --crash-after-bytes C`.
The process stops dead (exit status 99) the moment C bytes of log have been handed to the OS in that run. Then `kvlog dump`
must show exactly the state after the last record that lies completely inside the first C bytes of the log, and
`kvlog recover` must report the rest as a truncated tail. The oracle below is written from the record format alone.

  crashfuzz.py [CASES]            check (default 120 cases); prints a summary and exits 1 on any mismatch
  crashfuzz.py --control [CASES]  use a deliberately wrong oracle (a torn record counts as written): it must disagree
"""
import os
import random
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
KVLOG = os.path.join(HERE, "zig-out", "bin", "kvlog")


def record_size(key, value):
    return 8 + 3 + len(key) + len(value)  # len+crc header, kind, key length, key, value


def apply_ops(ops, k):
    state = {}
    for op, key, value in ops[:k]:
        if op == "put":
            state[key] = value
        else:
            state.pop(key, None)
    return state


def make_case(rng):
    keys = ["k%d" % i for i in range(rng.randint(1, 6))]
    ops = []
    for _ in range(rng.randint(1, 25)):
        key = rng.choice(keys)
        if rng.random() < 0.25:
            ops.append(("del", key, ""))
        else:
            ops.append(("put", key, "".join(rng.choice("abcdefgh xyz") for _ in range(rng.randint(0, 20))).strip()))
    return ops


def run_case(rng, control):
    ops = make_case(rng)
    sizes = [record_size(k, v) for _, k, v in ops]
    ends, total = [], 0
    for s in sizes:
        total += s
        ends.append(total)
    c = rng.randint(0, total)
    n = rng.choice([1, 1, 2, 3, 5])
    path = tempfile.mktemp(prefix="crashfuzz-")
    stdin = "".join(("put %s %s\n" % (k, v)) if op == "put" else ("del %s\n" % k) for op, k, v in ops)
    p = subprocess.run([KVLOG, "serve", path, "--commit-every", str(n), "--crash-after-bytes", str(c)],
                       input=stdin, capture_output=True, text=True, timeout=60)
    crashed = p.returncode == 99
    if c < total and not crashed:
        return f"expected a crash at byte {c} of {total} (rc {p.returncode})"
    # `recover` first: opening the store cuts the torn tail off, so only the first open sees it
    rep = subprocess.run([KVLOG, "recover", path], capture_output=True, text=True, timeout=60).stdout
    dump = subprocess.run([KVLOG, "dump", path], capture_output=True, text=True, timeout=60).stdout
    got = dict(line.split("=", 1) for line in dump.splitlines())
    k = sum(1 for e in ends if e <= min(c, total))
    if control and crashed and k < len(ops):
        k += 1  # the wrong oracle: the torn record "counts"
    want = apply_ops(ops, k)
    tail = min(c, total) - (ends[k - 1] if k else 0)
    os.unlink(path) if os.path.exists(path) else None
    if got != want:
        return f"ops {ops} commit_every {n} crash at {c}/{total}: recovered {got}, wanted {want}"
    if not control and f"truncated {tail} bytes" not in rep:
        return f"crash at {c}/{total}: report {rep.strip()!r}, wanted truncated {tail}"
    return None


def main():
    control = "--control" in sys.argv
    nums = [a for a in sys.argv[1:] if a.isdigit()]
    cases = int(nums[0]) if nums else 120
    rng = random.Random(2024)
    bad = []
    for i in range(cases):
        r = run_case(rng, control)
        if r:
            bad.append((i, r))
    if control:
        print(f"control: the wrong oracle disagreed with the real store in {len(bad)} of {cases} cases")
        return 0 if bad else 1
    print(f"{cases} random power cuts: {cases - len(bad)} recovered exactly the complete records, {len(bad)} did not")
    for i, r in bad[:5]:
        print("  case", i, r)
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
