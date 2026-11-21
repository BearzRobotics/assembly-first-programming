#!/usr/bin/env python3
"""challenge-model.py - the model of challenge-spec.md: predict(args, size) for `-C` (and `-r`) options on a file of SIZE bytes.
Run directly it compares the model with the real tool on 300 random command lines and prints the mismatches (none expected)."""
import os
import random
import re
import sys

CH = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "chapters", "30-writing-behavioral-specifications")
sys.path.insert(0, CH)
import range_model  # noqa: E402

def predict(args, size):
    """options are processed left to right; each is checked against the state, and only then validated"""
    has_c = has_r = False
    last_c = None
    last_r = None
    i = 0
    while i < len(args):
        name = args[i]
        if name == "-C":
            if has_r:
                return err(["curl: --continue-at is mutually exclusive with --range", f"curl: option {name}: is badly used here"])   # D6
            v = args[i + 1]
            if v != "-" and not (re.fullmatch(r"[0-9]+", v) and int(v) <= 2 ** 63 - 1):
                return err([f"curl: option {name}: expected a proper numerical parameter"])                                         # D3
            has_c, last_c = True, v
            i += 2
        elif name in ("-r", "--range"):
            if has_c:
                return err(["curl: --continue-at is mutually exclusive with --range", f"curl: option {name}: is badly used here"])
            if args[i + 1] == "":
                return err([f"curl: option {name}: blank argument where content is expected"])
            has_r, last_r = True, args[i + 1]
            i += 2
        else:
            i += 1
    data = (range_model.DATA * (size // len(range_model.DATA) + 1))[:size]
    if not has_c:
        r = range_model.predict(args, "file", size)
        return dict(r, stdout=r["stdout"].decode("latin-1"))
    n = 0 if last_c == "-" else int(last_c)                                    # D4, D5, D1
    if n > size:
        return {"stdout": "", "status": 36, "stderr": [range_model.MSG36_START]}   # D2, D7
    return {"stdout": data[n:].decode("latin-1"), "status": 0, "stderr": []}


def err(lines):
    return {"stdout": "", "status": 2, "stderr": lines + ["curl: try 'curl --help' for more information"]}


def main():
    import speccheck  # noqa: E402
    curl = [os.path.realpath(speccheck.DEFAULT_CURL)]
    rng = random.Random(7)
    nums = ["0", "1", "5", "19", "20", "21", "007", "-1", "abc", "", "5-9", " 5", "+5", "0x5", "9223372036854775807", "9223372036854775808", "-"]
    bad = 0
    for _ in range(300):
        args = []
        for _ in range(rng.choice([1, 1, 2, 2, 3])):
            if rng.random() < 0.75:
                args += ["-C", rng.choice(nums)]
            else:
                args += [rng.choice(["-r", "--range"]), rng.choice(["2-5", "5-", "-3", "3", "abc", "", "0-1,4-5"])]
        size = rng.choice([20, 20, 0, 7])
        want = predict(args, size)
        got = speccheck.observe_file(curl, args, size)
        if got != want:
            bad += 1
            print(f"MISMATCH size={size} args={args}\n  program {got}\n  model   {want}")
    print(f"challenge model: 300 command lines, {bad} mismatches")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
