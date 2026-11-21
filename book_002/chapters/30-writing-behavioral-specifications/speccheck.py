#!/usr/bin/env python3
"""speccheck.py - run the test cases of the -r specification against a program, against the model, or against random arguments.

  speccheck.py [--impl "CMD..."] [CASES.jsonl]       run every case against CMD (default: the case-study curl); exit 1 on any failure
  speccheck.py --model [CASES.jsonl]                 run every case against range_model.py (does the executable spec agree with the evidence?)
  speccheck.py --random N [--seed S] [--impl "CMD..."]  N random command lines inside the specified domain: real program against the model
  speccheck.py --coverage                            which rules have which cases (reads spec/curl-range-spec.md)
  speccheck.py --record                              (analyst tool) print a case file's `expect` by RUNNING the real tool on cases.in

A command is run as `CMD -s -S ARGS... URL` where URL is http://127.0.0.1:PORT/x (a recording server on any free port) or file:///.../data.bin.
A case is one JSON line: {"id", "rules", "kind": "http"|"file", "size", "args", "expect", "incidental"}.
`expect` keys (only the keys present are compared):
   http: range_headers (the Range header lines the server received), range_position ("after-host"/"last"), status, stderr (lines)
   file: stdout (text, the file holds 0123456789abcdefghij...), status, stderr (lines)
Cases with "incidental": true record behaviour that is observed but not required: they are run and reported as `note`, and never fail the run."""
import json
import os
import random
import re
import shlex
import socket
import subprocess
import sys
import tempfile
import threading

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import range_model  # noqa: E402

DEFAULT_CURL = os.path.join(HERE, "..", "..", "case-study", "out", "stripped", "src", "curl")


class Recorder:
    def __init__(self):
        self.srv = socket.socket()
        self.srv.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        self.srv.bind(("127.0.0.1", 0))                     # any free port: two checkers can run at once
        self.port = self.srv.getsockname()[1]
        self.srv.listen(8)
        self.seen = []
        threading.Thread(target=self.loop, daemon=True).start()

    def loop(self):
        while True:
            try:
                conn, _ = self.srv.accept()
            except OSError:
                return
            data = b""
            while b"\r\n\r\n" not in data:
                chunk = conn.recv(4096)
                if not chunk:
                    break
                data += chunk
            self.seen.append(data.decode("latin-1"))
            conn.sendall(b"HTTP/1.0 200 OK\r\nContent-Length: 0\r\n\r\n")
            conn.close()


def observe_http(cmd, args, rec):
    before = len(rec.seen)
    p = subprocess.run(cmd + ["-s", "-S"] + args + [f"http://127.0.0.1:{rec.port}/x"], capture_output=True, text=True, timeout=30)
    headers, position = [], None
    if len(rec.seen) > before:
        lines = rec.seen[-1].split("\r\n")[1:]
        lines = [l for l in lines if l]
        headers = [l for l in lines if l.lower().startswith("range:")]
        if headers:
            idx = [i for i, l in enumerate(lines) if l.lower().startswith("range:")][0]
            position = "last" if idx == len(lines) - 1 else ("after-host" if lines[idx - 1].lower().startswith("host:") else "other")
    return {"range_headers": headers, "range_position": position, "status": p.returncode, "stderr": p.stderr.strip().split("\n") if p.stderr.strip() else []}


def observe_file(cmd, args, size):
    with tempfile.TemporaryDirectory() as d:
        path = os.path.join(d, "data.bin")
        data = (range_model.DATA * (size // len(range_model.DATA) + 1))[:size]
        open(path, "wb").write(data)
        p = subprocess.run(cmd + ["-s", "-S"] + args + ["file://" + path], capture_output=True, timeout=30)
        err = p.stderr.decode("latin-1").strip()
        return {"stdout": p.stdout.decode("latin-1"), "status": p.returncode, "stderr": err.split("\n") if err else []}


def observe(cmd, case, rec):
    if case["kind"] == "http":
        return observe_http(cmd, case["args"], rec)
    return observe_file(cmd, case["args"], case.get("size", 20))


def model_observed(case):
    r = range_model.predict(case["args"], case["kind"], case.get("size", 20))
    if r is not None and "stdout" in r:
        r = dict(r, stdout=r["stdout"].decode("latin-1"))
    return r


def load(path):
    return [json.loads(l) for l in open(path) if l.strip() and not l.startswith("#")]


def run_cases(cases, get, label):
    ok = bad = notes = 0
    for c in cases:
        got = get(c)
        diff = {k: (v, got.get(k)) for k, v in c["expect"].items() if got is None or got.get(k) != v}
        if not diff:
            ok += 1
        elif c.get("incidental"):
            notes += 1
            print(f"note  {c['id']} (incidental, {','.join(c['rules'])}): {diff}")
        else:
            bad += 1
            print(f"FAIL  {c['id']} ({','.join(c['rules'])}) args={c['args']}: expected/got {diff}")
    print(f"{label}: {ok} of {len(cases)} cases pass" + (f", {notes} incidental differ" if notes else "") + (f", {bad} FAIL" if bad else ""))
    return bad


def random_args(rng):
    kind = rng.choice(["http", "file"])
    n = lambda: str(rng.choice([0, 0, 1, 2, 3, 5, 7, 9, 10, 15, 19, 20, 21, 22, 25, 40, 100]))   # numbers around the file size
    form = rng.choice(["A-B", "A-B", "A-", "-S", "A", "A-B,C-D", "bad"])
    a, b = n(), n()
    arg = {"A-B": f"{a}-{b}", "A-": f"{a}-", "-S": f"-{b}", "A": a, "A-B,C-D": f"{a}-{b},{n()}-{n()}", "bad": rng.choice(["abc", "-", "x-1", "+1-2", "1.5-3"])}[form]
    args = ["-r", arg]
    extra = rng.choice([[], [], ["--range", n() + "-"], ["-H", "Range: bytes=4-6"], ["-r", n() + "-" + n()]])
    if kind == "file" and extra[:1] == ["-H"]:
        extra = []
    args = args + extra if rng.random() < 0.7 else extra + args
    size = rng.choice([20, 20, 0, 1, 7]) if kind == "file" else 20
    return {"id": "random", "rules": [], "kind": kind, "size": size, "args": args, "expect": {}}


def run_random(cmd, n, seed=1):
    rng = random.Random(seed)
    rec = Recorder()
    mismatch = skipped = 0
    for _ in range(n):
        c = random_args(rng)
        want = model_observed(c)
        if want is None or (c["kind"] == "file" and re.search(r"\d{19,}", " ".join(c["args"]))):
            skipped += 1
            continue
        got = observe(cmd, c, rec)
        if c["kind"] == "http":
            got = {k: got[k] for k in ("range_headers", "status", "stderr")}
            want = {k: want[k] for k in ("range_headers", "status", "stderr")}
        if got != want:
            mismatch += 1
            print(f"MISMATCH {c['kind']} size={c['size']} args={c['args']}\n   program: {got}\n   model:   {want}")
    print(f"random: {n - skipped} command lines compared, {mismatch} mismatches ({skipped} skipped as unspecified), seed {seed}")
    return mismatch


def coverage(cases):
    spec = open(os.path.join(HERE, "spec", "curl-range-spec.md"), encoding="utf-8").read()
    rows = re.findall(r"^\| (R\d+) \| (\w+) \| (.*?) \|", spec, re.M)
    by_rule = {}
    for c in cases:
        for r in c["rules"]:
            by_rule.setdefault(r, []).append(c["id"])
    for rid, status, _ in rows:
        ids = by_rule.get(rid, [])
        print(f"{rid:<4} {status:<12} {len(ids):>2} case(s) {' '.join(ids[:6])}{' ...' if len(ids) > 6 else ''}")
    unknown = sorted(set(by_rule) - {r[0] for r in rows})
    if unknown:
        print("cases cite rules that are not in the specification:", unknown)
    return 1 if unknown else 0


def main(argv):
    path = os.path.join(HERE, "cases", "curl-range.jsonl")
    impl = [os.path.realpath(DEFAULT_CURL)]
    mode, n, seed = "run", 0, 1
    it = iter(argv)
    for a in it:
        if a == "--impl":
            impl = shlex.split(next(it))
        elif a == "--model":
            mode = "model"
        elif a == "--coverage":
            mode = "coverage"
        elif a == "--random":
            mode, n = "random", int(next(it))
        elif a == "--seed":
            seed = int(next(it))
        elif a == "--record":
            mode = "record"
        else:
            path = a
    if mode == "random":
        return 1 if run_random(impl, n, seed) else 0
    cases = load(path)
    if mode == "coverage":
        return coverage(cases)
    if mode == "model":
        return 1 if run_cases(cases, model_observed, "model") else 0
    rec = Recorder()
    if mode == "record":
        for c in cases:
            c["expect"] = {k: v for k, v in observe(impl, c, rec).items() if k in (("range_headers", "range_position", "status", "stderr") if c["kind"] == "http" else ("stdout", "status", "stderr"))}
            print(json.dumps(c))
        return 0
    return 1 if run_cases(cases, lambda c: observe(impl, c, rec), "program") else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
