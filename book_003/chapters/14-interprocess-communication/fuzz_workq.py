#!/usr/bin/env python3
"""workq against a Python model: for many (workers, chunks, crash) combinations the master's output must equal the
hashes computed here from the same formula as src/workq.zig (`inputByte`, FNV-1a 64, the chunk split). A crashed worker
must change only the 'crashed / re-run' line. A control with a deliberately wrong model must fail (FUZZ_BREAK=1)."""
import itertools, os, subprocess, sys

N = 1 << 20
M = (1 << 64) - 1


def input_bytes():
    return bytes(((i * 131 + (i >> 3)) & 0xFF) for i in range(N))


def fnv1a(data):
    h = 0xCBF29CE484222325
    for b in data:
        h = ((h ^ b) * 0x100000001B3) & M
    return h


def expected(data, chunks):
    base = N // chunks
    hs = []
    for c in range(chunks):
        start = c * base
        end = N if c == chunks - 1 else start + base
        hs.append(fnv1a(data[start:end]))
    if os.environ.get("FUZZ_BREAK"):
        hs[0] ^= 1                                           # a deliberately wrong model: the test must fail
    lines = [f"chunk {i:02d} {h:016x}" for i, h in enumerate(hs)]
    x = 0
    for h in hs: x ^= h
    return lines + [f"combined xor {x:016x}"]


def main():
    data = input_bytes()
    cache, bad, runs = {}, 0, 0
    for workers, chunks, crash in itertools.product([1, 2, 4, 7], [1, 5, 16, 64], [None, 0, 1]):
        if chunks not in cache: cache[chunks] = expected(data, chunks)
        cmd = [os.path.join("zig-out", "bin", "workq"), "--workers", str(workers), "--chunks", str(chunks)]
        if crash is not None: cmd += ["--crash", str(crash)]
        p = subprocess.run(cmd, capture_output=True, text=True, timeout=60)
        runs += 1
        lines = p.stdout.rstrip("\n").split("\n")
        if crash == 0 and workers == 1:
            # the only worker dies with its first job: the master must fail, loudly
            if p.returncode != 1 or "every worker died" not in p.stderr:
                print("FAIL", cmd, "should have failed with 'every worker died'", p.returncode, p.stderr); bad += 1
            continue
        if p.returncode != 0 or lines[:-1] != cache[chunks]:
            print("FAIL", cmd, p.returncode, p.stderr[:200]); bad += 1; continue
        summary = lines[-1]
        # worker K dies only if it is given a job: at the start the first jobs go to workers 0, 1, ... in order
        crashed_expected = 1 if (crash is not None and crash < workers and crash < chunks) else 0
        if f"workers crashed: {crashed_expected}," not in summary:
            print("FAIL", cmd, summary); bad += 1
    print(f"fuzz_workq: {runs} configurations (workers x chunks x crash):", "FAIL" if bad else "pass")
    return 1 if bad else 0


sys.exit(main())
