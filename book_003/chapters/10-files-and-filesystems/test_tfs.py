#!/usr/bin/env python3
"""test_tfs.py: the tests of the TFS1 tool that are not a random sequence: damage (fsck must notice each kind), a full image
(NoSpace must leave the image consistent), and reproducibility (two builds with fixed times are byte-identical)."""
import hashlib, os, subprocess, sys

T = "./zig-out/bin/tfs"
fails = 0

def tfs(*a):
    p = subprocess.run([T, *a], capture_output=True)
    return p.returncode, p.stdout.decode(), p.stderr.decode()

def check(name, ok, detail=""):
    global fails
    print(("pass  " if ok else "FAIL  ") + name + ("" if ok else "  " + detail))
    fails += 0 if ok else 1

def sha(path): return hashlib.sha256(open(path, "rb").read()).hexdigest()

subprocess.run(["./demo_tfs.sh"], check=True)
first = sha("out/demo.img")
subprocess.run(["./demo_tfs.sh"], check=True)
check("two builds with fixed times are identical", first == sha("out/demo.img"))
rc, out, _ = tfs("fsck", "out/demo.img")
check("the demo image is clean", rc == 0 and "clean" in out, out)

# a second implementation (Python, from the layout table) reads the same bytes
ref = subprocess.run([sys.executable, "tfs_read.py", "out/demo.img", "tree"], capture_output=True).stdout.decode()
check("the independent reader prints the same tree", ref == tfs("tree", "out/demo.img")[1])
big = subprocess.run([sys.executable, "tfs_read.py", "out/demo.img", "cat", "/big.bin"], capture_output=True).stdout
check("the independent reader returns the 40000 bytes of big.bin", big == open("out/big.bin", "rb").read())

expected = {
    "inode-bitmap": "in use but free in the inode bitmap",
    "block-bitmap": "marked in use but no inode owns it",
    "link-count": "link count 3, but 1 directory entries",
    "free-count": "free_blocks is",
    "metadata-block": "outside the data area",
    "shared-block": "claimed by inode",
}
for kind, text in expected.items():
    subprocess.run(["cp", "out/demo.img", "out/damaged.img"], check=True)
    subprocess.run([sys.executable, "corrupt.py", "out/damaged.img", kind], check=True)
    rc, out, _ = tfs("fsck", "out/damaged.img")
    check(f"fsck finds damage: {kind}", rc == 1 and text in out, out)
subprocess.run(["cp", "out/demo.img", "out/damaged.img"], check=True)
subprocess.run([sys.executable, "corrupt.py", "out/damaged.img", "super-crc"], check=True)
rc, _, err = tfs("fsck", "out/damaged.img")
check("a damaged superblock is refused before anything else is read", rc == 2 and "BadSuperblock" in err, err)

# a full image: the refusal must change nothing
tfs("mkfs", "--time", "1", "out/small.img", "40", "16")
open("out/chunk.bin", "wb").write(b"z" * 5000)
n = 0
while True:
    rc, _, err = tfs("put", "--time", "2", "out/small.img", "out/chunk.bin", f"/f{n}")
    if rc != 0: break
    n += 1
check("filling a 40-block image stops with NoSpace", "NoSpace" in err, err)
before = sha("out/small.img")
rc, _, err = tfs("put", "--time", "3", "out/small.img", "out/chunk.bin", "/one-more")
check("a refused put leaves the image byte-identical", rc != 0 and sha("out/small.img") == before)
rc, out, _ = tfs("fsck", "out/small.img")
check("the full image is still clean", rc == 0, out)
tfs("rm", "--time", "4", "out/small.img", "/f0")
rc, _, err = tfs("put", "--time", "5", "out/small.img", "out/chunk.bin", "/again")
check("after removing a file the space can be used again", rc == 0, err)
rc, out, _ = tfs("fsck", "out/small.img")
check("and the image is clean", rc == 0, out)
rc, _, err = tfs("put", "out/small.img", "out/chunk.bin", "/" + "n" * 28)
check("a 28-byte name is refused", "NameTooLong" in err)
rc, out, _ = tfs("fsck", "out/small.img")
check("the refusal allocated nothing (no leak)", rc == 0, out)
sys.exit(1 if fails else 0)
