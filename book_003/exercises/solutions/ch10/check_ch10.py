#!/usr/bin/env python3
"""check_ch10.py: re-derive the answers of Chapter 10's exercises from the chapter's own programs and images.
Run `make` in book_003/chapters/10-files-and-filesystems first (it builds the tools and the fixtures)."""
import hashlib, os, shutil, struct, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.normpath(os.path.join(HERE, "../../../chapters/10-files-and-filesystems"))
fails = 0

def run(*a, cwd=None):
    p = subprocess.run(a, capture_output=True, text=True, cwd=cwd)
    return p.returncode, p.stdout, p.stderr

def check(name, ok, detail=""):
    global fails
    print(("pass  " if ok else "FAIL  ") + name + ("" if ok else "\n    " + str(detail)[:500]))
    fails += 0 if ok else 1

subprocess.run(["zig", "build"], cwd=HERE, check=True)
BIN = os.path.join(HERE, "zig-out/bin/")
TFS = os.path.join(CH, "zig-out/bin/tfs")
os.chdir(CH)

# ex1
rc, out, _ = run(BIN + "ex1_overwrite", "out/ex1.tmp")
check("ex1: without O_APPEND the second writer overwrites (BBAA), with it each write goes to the end (AAAABB)",
      out.splitlines() == ["without O_APPEND: BBAA", "with O_APPEND   : AAAABB"], out)

# ex2: compared with stat(1)
for p, want in [("out/tree/README", "regular file 644 2 12"), ("out/tree/link", "symbolic link 777 1 6"), ("out/tree/secret", "regular file 600 1 2")]:
    rc, out, _ = run(BIN + "ex2_zstat", p)
    rc2, st, _ = run("stat", "-c", "%F %a %h %s", p)
    check(f"ex2: zstat {p} says what stat(1) says", out.strip() == st.strip() == want, (out, st))
rc, out, _ = run(BIN + "ex2_zstat", "out/tree/notes")
check("ex2: a directory is reported as a directory with mode 755", out.startswith("directory 755 "), out)

# ex3
rc, out, _ = run(BIN + "ex3_zdu", "out/tree")
sizes = {}
for dp, dn, fn in os.walk("out/tree"):
    for f in fn:
        p = os.path.join(dp, f)
        if not os.path.islink(p):
            st = os.lstat(p); sizes[(st.st_dev, st.st_ino)] = st.st_size
check("ex3: zdu counts the hard-linked file once (46 bytes in 6 files)", out.strip() == f"{sum(sizes.values())} bytes in {len(sizes)} files" == "46 bytes in 6 files", out)

# ex4: the numbers of ex4-answer.md, from the bytes
img = open("out/demo.img", "rb").read()
def inode(n):
    off = 3 * 1024 + (n - 1) * 64
    mode, links, size, mtime = struct.unpack_from("<HHII", img, off)
    return dict(mode=mode, size=size, direct=struct.unpack_from("<12I", img, off + 12), indirect=struct.unpack_from("<I", img, off + 60)[0])
def entries(n):
    raw = b"".join(img[b * 1024:(b + 1) * 1024] for b in inode(n)["direct"] if b)[: inode(n)["size"]]
    return {raw[o + 4:o + 32].split(b"\0")[0].decode(): struct.unpack_from("<I", raw, o)[0] for o in range(0, len(raw), 32) if struct.unpack_from("<I", raw, o)[0]}
root = entries(1)
check("ex4: /notes is inode 2, /README inode 3, /big.bin inode 5", (root["notes"], root["README"], root["big.bin"]) == (2, 3, 5), root)
check("ex4: /notes/b.txt is inode 4, size 12", entries(2)["b.txt"] == 4 and inode(4)["size"] == 12)
b = inode(4)["direct"][0]
check("ex4: its data block holds 'bravo bravo'", img[b * 1024:b * 1024 + 12] == b"bravo bravo\n", b)
big = inode(5)
check("ex4: /big.bin has 12 direct blocks and an indirect block with 28 more", big["size"] == 40000 and all(big["direct"]) and big["indirect"] != 0 and
      sum(1 for k in range(256) if struct.unpack_from("<I", img, big["indirect"] * 1024 + 4 * k)[0]) == 28)
rc, ref, _ = run("python3", "tfs_read.py", "out/demo.img", "blocks", "/notes/b.txt")
check("ex4: tfs_read.py gives the same block for /notes/b.txt", ref.split() == [str(b)], ref)

# ex5: limits
run(TFS, "mkfs", "--time", "1", "out/lim.img", "600", "16")
for size, want in [(274432, 0), (274433, 2)]:
    open("out/lim.bin", "wb").write(b"q" * size)
    rc, _, err = run(TFS, "put", "--time", "2", "out/lim.img", "out/lim.bin", "/f")
    check(f"ex5: a {size}-byte file {'fits' if want == 0 else 'is refused (FileTooBig)'}", rc == want and ("FileTooBig" in err or want == 0), err)
check("ex5: (12 direct + 256 indirect) x 1024 = 274432", (12 + 256) * 1024 == 274432)

# ex6: lose a directory entry by hand, let fsck find the leak
shutil.copy("out/demo.img", "out/lost.img")
data = bytearray(open("out/lost.img", "rb").read())
root_block = struct.unpack_from("<I", data, 3 * 1024 + 12)[0]
for off in range(0, 1024, 32):
    if data[root_block * 1024 + off + 4:root_block * 1024 + off + 10] == b"README":
        data[root_block * 1024 + off:root_block * 1024 + off + 32] = bytes(32)
open("out/lost.img", "wb").write(data)
rc, out, _ = run(TFS, "fsck", "out/lost.img")
check("ex6: after the entry of /README is zeroed, fsck reports inode 3 and its block as leaked", rc == 1 and "inode 3: marked in use but no directory entry reaches it" in out and "no inode owns it (leaked)" in out, out)

# challenge: cp inside the image
shutil.copy("out/demo.img", "out/cp.img")
rc, _, err = run(BIN + "challenge_cp", "out/cp.img", "/notes/b.txt", "/notes/b2.txt")
rc2, out, _ = run(TFS, "get", "out/cp.img", "/notes/b2.txt")
rc3, fsck, _ = run(TFS, "fsck", "out/cp.img")
check("challenge: the copy exists with the same bytes and the image is clean", rc == 0 and out == "bravo bravo\n" and rc3 == 0, (err, out, fsck))
before = hashlib.sha256(open("out/cp.img", "rb").read()).hexdigest()
rc, _, err = run(BIN + "challenge_cp", "out/cp.img", "/notes/b.txt", "/nodir/x")
check("challenge: a refused copy changes nothing", rc == 1 and "NotFound" in err and hashlib.sha256(open("out/cp.img", "rb").read()).hexdigest() == before, err)

# doc: O_EXCL and a dangling symbolic link
os.makedirs("out/doc", exist_ok=True)
if os.path.lexists("out/doc/dangling"): os.unlink("out/doc/dangling")
os.symlink("nowhere", "out/doc/dangling")
try:
    os.open("out/doc/dangling", os.O_CREAT | os.O_EXCL | os.O_WRONLY, 0o600); got = "created"
except FileExistsError:
    got = "EEXIST"
check("doc: O_CREAT|O_EXCL on a dangling symbolic link fails with EEXIST", got == "EEXIST", got)
sys.exit(1 if fails else 0)
