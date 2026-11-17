#!/usr/bin/env python3
"""fuzz_mu.py [N] [--bug NAME] [--rt] - run N random programs through the Zig machine (with a tiny GC threshold, so it collects all the
time) and through the reference interpreter, and compare the output.  With --bug the Zig machine is the deliberately broken collector:
the run succeeds only if the comparison CATCHES it.  --rt uses the build that runs on our own runtime (mu_rt)."""
import os
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import mu_gen
import mu_ref

args = sys.argv[1:]
n = int(args[0]) if args and args[0].isdigit() else 200
bug = args[args.index("--bug") + 1] if "--bug" in args else None
exe = os.path.join(HERE, "zig-out", "bin", "mu_rt" if "--rt" in args else "mu")
bad = 0
with tempfile.TemporaryDirectory() as d:
    for seed in range(n):
        text = mu_gen.generate(seed)
        path = os.path.join(d, "p.mu")
        open(path, "w").write(text)
        want = mu_ref.run(mu_ref.parse(text))
        cmd = [exe, "--gc-threshold", "2", "--keep-dead"] + (["--bug", bug] if bug else []) + [path]
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=60)
        if r.returncode != 0 or r.stdout != want:
            bad += 1
print(f"{n} programs, {bad} differ from the reference" + (f" (collector with bug {bug})" if bug else ""))
sys.exit((0 if bad else 1) if bug else (1 if bad else 0))
