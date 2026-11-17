#!/usr/bin/env python3
"""zpkcases.py record|check [CMD...] - golden test cases for the ZPK archive writer (Chapter 23's format), the same method as speccheck.py.

  zpkcases.py record      run the real writer (Chapter 23's out/zpkw) on each scenario of this file and write cases/zpk.jsonl
  zpkcases.py check CMD   run CMD (default: the real writer) on each case: the archive's sha256, the exit status and the standard error must match
A case holds its input files (base64), the command line (with %OUT as the archive name), the environment, and what was observed:
"expect": {"sha256": of the archive or null when none was written, "status": int, "stderr": text with the program name replaced by PROG}."""
import base64
import hashlib
import json
import os
import shlex
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
REAL = os.path.join(HERE, "..", "23-reverse-engineering-binary-file-formats", "out", "zpkw")
CASES = os.path.join(HERE, "cases", "zpk.jsonl")

SCENARIOS = [  # id, rule, args, input files, environment
    ("Z1", "Z1", ["%OUT", "a.txt"], {"a.txt": b"hi\n"}, {}),
    ("Z2", "Z2", ["-2", "%OUT", "a.txt"], {"a.txt": b"hi\n"}, {}),
    ("Z3", "Z3", ["-2", "%OUT", "a.txt"], {"a.txt": b"hi\n"}, {"ZPK_MTIME": "1234567890"}),
    ("Z4", "Z4", ["%OUT", "runs.dat"], {"runs.dat": b"A" * 300 + b"BCD" + b"E" * 7}, {}),
    ("Z5", "Z4", ["%OUT", "same.dat"], {"same.dat": b"AAAB"}, {}),          # run-length not strictly smaller: stored as is
    ("Z6", "Z5", ["-2", "%OUT", "a.txt", "runs.dat", "e.txt"], {"a.txt": b"hi\n", "runs.dat": b"x" * 40, "e.txt": b""}, {}),
    ("Z7", "Z6", ["%OUT"], {}, {}),
    ("Z8", "Z7", ["%OUT", "nope.txt"], {}, {}),
]


def run(cmd, case):
    with tempfile.TemporaryDirectory() as d:
        for name, b64 in case["inputs"].items():
            os.makedirs(os.path.dirname(os.path.join(d, name)), exist_ok=True)
            open(os.path.join(d, name), "wb").write(base64.b64decode(b64))
        env = {k: v for k, v in os.environ.items() if k != "ZPK_MTIME"}
        env.update(case["env"])
        args = [d + "/out.zpk" if a == "%OUT" else a for a in case["args"]]
        p = subprocess.run(cmd + args, cwd=d, env=env, capture_output=True, text=True, timeout=60)
        out = os.path.join(d, "out.zpk")
        sha = hashlib.sha256(open(out, "rb").read()).hexdigest() if os.path.exists(out) else None
        err = p.stderr.replace(d + "/", "").replace(cmd[-1], "PROG")
        return {"sha256": sha, "status": p.returncode, "stderr": err}


def main(argv):
    if argv[:1] == ["record"]:
        with open(CASES, "w") as f:
            for cid, rule, args, files, env in SCENARIOS:
                c = {"id": cid, "rules": [rule], "args": args, "inputs": {k: base64.b64encode(v).decode() for k, v in files.items()}, "env": env}
                c["expect"] = run([REAL], c)
                f.write(json.dumps(c) + "\n")
        print(f"wrote {CASES}")
        return 0
    cmd = shlex.split(argv[1]) if argv[:1] == ["check"] and len(argv) > 1 else [REAL]
    cmd = [os.path.abspath(a) if os.path.exists(a) else a for a in cmd]      # the writer runs in a scratch directory: make paths absolute
    cases = [json.loads(l) for l in open(CASES)]
    bad = 0
    for c in cases:
        got = run(cmd, c)
        if got != c["expect"]:
            bad += 1
            print(f"FAIL  {c['id']} ({','.join(c['rules'])}): expected {c['expect']} got {got}")
    print(f"zpk: {len(cases) - bad} of {len(cases)} cases pass")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
