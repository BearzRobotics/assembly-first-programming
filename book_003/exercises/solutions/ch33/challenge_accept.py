#!/usr/bin/env python3
"""The independent challenge: `imgtool stat IMAGE PATH`. The new cases are added to the chapter's acceptance suite;
challenge-stat.patch is applied to a COPY of the chapter (built in a temporary tree) and must pass the new cases and all 154 old
ones, while the unpatched reference must fail the new ones. The expected numbers come from the fixture builder's record of the
clusters it allocated (manifest.json), not from any reader. Usage: challenge_accept.py   (builds the patched tool)"""
import os
import shutil
import subprocess
import sys
import tempfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import CH, IMAGES, TOOL, fixtures  # noqa: E402

import accept  # noqa: E402
import model  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
manifest = model.load_manifest(IMAGES)
STAT = [("fat12.img", None), ("fat16.img", None), ("fat32.img", None), ("mbr.img", 1), ("gpt.img", 1)]


def stat_expect(image, part, path):
    info = manifest[image][str(part or 0)]
    tree = fixtures.TREES[image][part or 0]
    key = model.resolve(tree, path)
    if key is None:
        return b"", f"imgtool: {path}: no such file or directory\n", 1
    is_dir = key == "/" or tree[key] is None
    first, n, frags = info["chains"][key]
    size = 0 if is_dir else len(tree[key])
    return (f"type: {'directory' if is_dir else 'file'}\nsize: {size}\nfirst cluster: {first}\nclusters: {n}\nfragments: {frags}\n").encode(), "", 0


def stat_cases():
    c = []
    for image, part in STAT:
        paths = ["/", "/docs", "/README.TXT", "/empty.bin", "/docs/Long File Name.txt", "/docs/sub/deep file.dat", "/DOCS/readme.md", "/missing"]
        if image in ("fat32.img", "gpt.img"):
            paths += ["/big.bin", "/many"]
        c += [(image, part, p) for p in paths]
    return c


def run_stat(binary, image, part, path):
    out, err, status = stat_expect(image, part, path)
    args = (["-p", str(part)] if part else []) + ["stat", os.path.join(IMAGES, image), path]
    p = subprocess.run([binary] + args, capture_output=True, timeout=60, stdin=subprocess.DEVNULL)
    got_err = p.stderr.decode(errors="replace").replace(IMAGES + "/", "")
    return None if (p.stdout, got_err, p.returncode) == (out, err, status) else f"stat {image} p={part} {path}: expected {out!r} {err!r} {status}, got {p.stdout!r} {got_err!r} {p.returncode}"


def patched_binary(tmp):
    for d in ("10-files-and-filesystems", "11-storage-and-block-devices"):
        shutil.copytree(os.path.join(CH, "..", d, "src"), os.path.join(tmp, d, "src"))
    d = os.path.join(tmp, "33-project-filesystem-image-tool")
    os.makedirs(d)
    shutil.copytree(os.path.join(CH, "src"), os.path.join(d, "src"))
    shutil.copy(os.path.join(CH, "build.zig"), d)
    subprocess.run(["patch", "-p1", "-s", "-i", os.path.join(HERE, "challenge-stat.patch")], cwd=d, check=True)
    subprocess.run(["zig", "build"], cwd=d, check=True, capture_output=True, timeout=900)
    return os.path.join(d, "zig-out", "bin", "imgtool")


if __name__ == "__main__":
    bad = 0
    cs = stat_cases()
    fails = [r for r in (run_stat(TOOL, *c) for c in cs) if r]
    print(f"unpatched reference, {len(cs)} stat cases : {len(cs) - len(fails)} pass (every case must fail: stat does not exist yet)")
    bad += len(fails) != len(cs)
    with tempfile.TemporaryDirectory(prefix="imgchal.") as tmp:
        patched = patched_binary(tmp)
        fails = [r for r in (run_stat(patched, *c) for c in cs) if r]
        print(f"patched, {len(cs)} stat cases            : {len(cs) - len(fails)} pass")
        for f in fails[:3]:
            print("   ", f)
        bad += bool(fails)
        old = [accept.run_case(patched, a) for a in accept.cases()]
        print(f"patched, {len(old)} old cases             : {old.count(None)} pass")
        bad += any(old)
    sys.exit(1 if bad else 0)
