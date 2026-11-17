#!/usr/bin/env python3
"""accept.py: acceptance tests for Project 3, a disk-image tool. They run ANY implementation of the interface of README section 33.2:

    TOOL [-p N] parts|identify|ls|tree|cat|extract IMAGE [ARGS]

    python3 accept.py                       build the images (out/images) if needed, test ./zig-out/bin/imgtool
    python3 accept.py --tool PATH           test another implementation (any language)
    python3 accept.py --only WORD           only the cases whose command line contains WORD     --list   count the cases
    python3 accept.py -q                    print only failures and the summary

The images are made by fixtures.py (the same bytes every time); what the tool must print comes from model.py, which knows what was put
into the images, so no implementation is the standard of another. Output is compared byte for byte; error messages are the
specification's; `extract` is judged by the bytes of the file it writes."""
import argparse
import os
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import fixtures  # noqa: E402
import model  # noqa: E402

IMAGES = os.path.join(HERE, "out", "images")
TIMEOUT = float(os.environ.get("ACCEPT_TIMEOUT", "60"))


def cases():
    c = []
    for img in ("fat12.img", "fat16.img", "fat32.img", "mbr.img", "gpt.img", "blank.img", "noise.img"):
        c.append(["parts", img])
    for img, p in (("fat12.img", None), ("fat16.img", None), ("fat32.img", None), ("mbr.img", 1), ("mbr.img", 2), ("gpt.img", 1),
                   ("gpt.img", 2), ("mbr.img", None), ("blank.img", None), ("noise.img", None)):
        c.append((["-p", str(p)] if p else []) + ["identify", img])
    for img, p in (("fat12.img", None), ("fat16.img", None), ("fat32.img", None), ("mbr.img", 1), ("gpt.img", 1)):
        pre = ["-p", str(p)] if p else []
        for cmd in ("ls", "tree"):
            c.append(pre + [cmd, img])
        c.append(pre + ["ls", img, "/docs"])
        c.append(pre + ["ls", img, "docs/sub"])
        c.append(pre + ["ls", img, "/DOCS/SUB/"])                      # FAT names match without regard to case
        c.append(pre + ["tree", img, "/docs"])
        for f in ("/README.TXT", "/readme.txt", "/docs/Long File Name.txt", "/docs/readme.md", "/docs/UPPER.TXT", "/docs/a.b.c.txt",
                  "/docs/no_ext", "/docs/café crème.txt", "/empty.bin", "/docs/sub/deep file.dat"):
            c.append(pre + ["cat", img, f])
        c.append(pre + ["extract", img, "/docs/Long File Name.txt", "out.bin"])
        c.append(pre + ["ls", img, "/docs/old notes.txt"])                # deleted: not there
        c.append(pre + ["cat", img, "/nonexistent"])
        c.append(pre + ["cat", img, "/docs"])
        c.append(pre + ["ls", img, "/README.TXT"])
        c.append(pre + ["cat", img, "/docs/missing/x"])
    for img, p in (("fat32.img", None), ("gpt.img", 1)):
        pre = ["-p", str(p)] if p else []
        c.append(pre + ["ls", img, "/many"])                            # a directory of several clusters
        c.append(pre + ["cat", img, "/big.bin"])                        # 150,000 bytes in scattered clusters
        c.append(pre + ["cat", img, "/many/file number 059.dat"])
        c.append(pre + ["extract", img, "/big.bin", "big.out"])
    c += [["ls", "mbr.img"], ["ls", "noise.img"], ["cat", "blank.img", "/x"], ["-p", "2", "ls", "mbr.img"], ["-p", "2", "ls", "gpt.img"],
          ["-p", "3", "ls", "mbr.img"], ["-p", "1", "ls", "fat16.img"], ["-p", "0", "ls", "mbr.img"], ["ls", "nofile.img"],
          ["identify", "nofile.img"], ["parts", "nofile.img"], ["-p", "1", "identify", "mbr.img"]]
    c += [["bogus", "fat16.img"], ["ls"], ["cat", "fat16.img"], ["extract", "fat16.img", "/README.TXT"], ["-p"], ["-p", "x", "ls", "fat16.img"], []]
    return c


def run_case(binary, args):
    try:
        out, err, status, files = model.run(args, IMAGES)
        usage = False
    except model.Usage:
        usage = True
    with tempfile.TemporaryDirectory(prefix="imgaccept.") as tmp:
        # the tool runs next to the images (names are given relative to them) and writes its `extract` output into a scratch directory
        cmd = [binary] + [os.path.join(IMAGES, a) if a.endswith(".img") else a for a in args]
        wd = tmp
        try:
            p = subprocess.run(cmd, cwd=wd, capture_output=True, timeout=TIMEOUT, stdin=subprocess.DEVNULL)
        except subprocess.TimeoutExpired:
            return f"timed out after {TIMEOUT:.0f} s"
        if usage:
            return None if p.returncode == 2 and not p.stdout else f"a usage error must exit 2 with nothing on standard output; got status {p.returncode}"
        problems = []
        got_err = p.stderr.decode(errors="replace").replace(IMAGES + "/", "")
        if p.stdout != out:
            problems.append("standard output differs\n      expected " + repr(out[:240]) + "\n      got      " + repr(p.stdout[:240]))
        if got_err != err:
            problems.append(f"standard error differs\n      expected {err!r}\n      got      {got_err!r}")
        if p.returncode != status:
            problems.append(f"exit status {p.returncode}, expected {status}")
        for dest, data in files.items():
            try:
                got = open(os.path.join(tmp, dest), "rb").read()
            except FileNotFoundError:
                problems.append(f"extract did not create {dest}")
                continue
            if got != data:
                problems.append(f"{dest}: {len(got)} bytes written, expected {len(data)}" + ("" if len(got) != len(data) else " (same size, different content)"))
        return "; ".join(problems) if problems else None


def describe(args):
    return "imgtool " + " ".join(a if a and " " not in a else repr(a) for a in args)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--tool", default=os.path.join(HERE, "zig-out", "bin", "imgtool"))
    ap.add_argument("--only")
    ap.add_argument("--list", action="store_true")
    ap.add_argument("-q", "--quiet", action="store_true")
    a = ap.parse_args()
    cs = [c for c in cases() if not a.only or a.only in " ".join(c)]
    if a.list:
        print(f"{len(cs)} cases")
        return 0
    if not os.path.exists(os.path.join(IMAGES, "manifest.json")):
        fixtures.build_all(IMAGES)
    binary = os.path.abspath(a.tool)
    failed = 0
    for i, c in enumerate(cs, 1):
        r = run_case(binary, c)
        if r:
            failed += 1
            print(f"FAIL {i:3d}  {describe(c)}\n      {r}")
        elif not a.quiet:
            print(f"pass {i:3d}  {describe(c)}")
    print(f"{len(cs) - failed} of {len(cs)} cases pass")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
