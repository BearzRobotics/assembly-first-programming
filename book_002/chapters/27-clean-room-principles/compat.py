#!/usr/bin/env python3
"""compat.py [--edge] CANDIDATE... - the compatibility test of Chapter 27.

A candidate is a C file (compiled with gcc -O1) or a Python file. For each scenario the candidate and the real writer
(../23-reverse-engineering-binary-file-formats/out/zpkw) are run in separate scratch directories; the archive bytes, the standard
error text, and the exit status must be the same. This is a *behaviour* test: it cannot tell a clean implementation from a copied one
(that is the point of the chapter).
--edge adds six scenarios with ZPK_MTIME values the chapter never observed.
Exit status: 0 if every candidate passes every scenario."""
import os
import shutil
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
CH23 = os.path.join(HERE, "..", "23-reverse-engineering-binary-file-formats")
REAL = os.path.join(CH23, "out", "zpkw")
INPUTS = os.path.join(CH23, "out", "inputs")
OUT = os.path.join(HERE, "out", "cand")

# (name, arguments, environment additions); file names are relative to the scratch directory, where the inputs are copied
SCENARIOS = [
    ("v1 one file", ["a.zpk", "tiny.txt"], {}),
    ("v2 one file", ["-2", "a.zpk", "tiny.txt"], {}),
    ("v2 with ZPK_MTIME", ["-2", "a.zpk", "notes.txt"], {"ZPK_MTIME": "1234567890"}),
    ("run-length chosen", ["a.zpk", "runs.dat"], {}),
    ("three files, v2", ["-2", "a.zpk", "notes.txt", "tiny.txt", "runs.dat"], {}),
    ("empty file", ["-2", "a.zpk", "empty.txt"], {}),
    ("binary file", ["a.zpk", "mixed.bin"], {}),
    ("path with directories", ["a.zpk", "sub/dir/tiny.txt"], {}),
    ("no arguments", [], {}),
    ("only the output name", ["a.zpk"], {}),
    ("missing input", ["a.zpk", "nope.txt"], {}),
    ("name of 255 bytes", ["a.zpk", "n" * 255], {}),
]

# scenarios for ZPK_MTIME values the chapter never observed (added with --edge)
EDGE = [(f"ZPK_MTIME={v!r}", ["-2", "a.zpk", "tiny.txt"], {"ZPK_MTIME": v}) for v in ("", "abc", "12abc", "4294967296", "-1", " 7")]


def build(path):
    os.makedirs(OUT, exist_ok=True)
    stem = os.path.splitext(os.path.basename(path))[0]
    if path.endswith(".py"):
        return [sys.executable, "-I", os.path.abspath(path)]
    exe = os.path.join(OUT, stem)
    subprocess.run(["gcc", "-O1", "-w", "-o", exe, path], check=True)
    return [exe]


def run(cmd, args, env_add):
    work = tempfile.mkdtemp(prefix="compat-")
    try:
        for f in os.listdir(INPUTS):
            shutil.copy(os.path.join(INPUTS, f), work)
        os.makedirs(os.path.join(work, "sub", "dir"))
        shutil.copy(os.path.join(INPUTS, "tiny.txt"), os.path.join(work, "sub", "dir", "tiny.txt"))
        shutil.copy(os.path.join(INPUTS, "tiny.txt"), os.path.join(work, "n" * 255))
        env = dict(os.environ, **env_add)
        p = subprocess.run(cmd + args, cwd=work, env=env, capture_output=True, text=True, timeout=60)
        arch = open(os.path.join(work, "a.zpk"), "rb").read() if os.path.exists(os.path.join(work, "a.zpk")) else None
        err = p.stderr.replace(cmd[-1], "PROG")
        return arch, err, p.returncode
    finally:
        shutil.rmtree(work)


def main(argv):
    scenarios = SCENARIOS + (EDGE if "--edge" in argv else [])
    cands = [a for a in argv if not a.startswith("--")]
    bad = 0
    for c in cands:
        cmd = build(c)
        ok = 0
        for name, args, env in scenarios:
            want = run([REAL], args, env)
            got = run(cmd, args, env)
            # a program's own path is not behaviour: the real writer's name is replaced the same way
            if want == got:
                ok += 1
            else:
                bad += 1
                print(f"  FAIL {os.path.basename(c)}: {name}: expected {want[1:]} got {got[1:]}"
                      f"{'' if want[0] == got[0] else ' (archive bytes differ)'}")
        print(f"{os.path.basename(c):<16} {ok}/{len(scenarios)} scenarios identical to zpkw")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
