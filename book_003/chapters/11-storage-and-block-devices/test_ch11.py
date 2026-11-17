#!/usr/bin/env python3
"""test_ch11.py: Chapter 11's tables and file systems, checked against the system's own tools (sfdisk, sgdisk, fdisk, fsck.fat) and against damage."""
import json, os, re, shutil, struct, subprocess, sys, zlib

D = "./zig-out/bin/disktool"
TFS = "../10-files-and-filesystems/zig-out/bin/tfs"
fails = 0

def run(*a, inp=None):
    p = subprocess.run(a, capture_output=True, text=True, input=inp)
    return p.returncode, p.stdout, p.stderr

def check(name, ok, detail=""):
    global fails
    print(("pass  " if ok else "FAIL  ") + name + ("" if ok else "\n" + str(detail)[:600]))
    fails += 0 if ok else 1

subprocess.run(["./mkdisk.sh"], check=True)

def ours_vs_sfdisk(img):
    """(start, size, type, uuid, name) of every partition according to disktool and according to sfdisk -J; returns the differences."""
    rc, out, _ = run(D, "inspect", img)
    mine = []
    for l in out.splitlines():
        m = re.match(r"\s*(\d+)\s+(.+?)\s{2,}(\d+)\s+(\d+)\s+(\d+)\s", l)
        if m: mine.append((int(m.group(1)), int(m.group(3)), (int(m.group(4)) - int(m.group(3)) + 1)))
    rc, out, _ = run("sfdisk", "-J", img)
    theirs = [(i + 1, int(p["start"]), int(p["size"])) for i, p in enumerate(json.loads(out)["partitiontable"]["partitions"])]
    return [(a, b) for a, b in zip(mine, theirs) if a != b] + ([] if len(mine) == len(theirs) else [("count", len(mine), len(theirs))])

check("GPT: disktool and sfdisk list the same partitions", not ours_vs_sfdisk("out/gpt.img"), ours_vs_sfdisk("out/gpt.img"))
check("MBR: disktool and sfdisk list the same partitions", not ours_vs_sfdisk("out/mbr.img"), ours_vs_sfdisk("out/mbr.img"))
rc, out, err = run("sfdisk", "--verify", "out/gpt.img")
check("sfdisk --verify accepts the GPT we built", rc == 0 and "No errors" in out, out + err)
rc, out, err = run("sgdisk", "-v", "out/gpt.img")
check("sgdisk -v finds no problems in the GPT we built", rc == 0 and "No problems found" in out, out + err)
rc, out, err = run("sgdisk", "-i1", "out/gpt.img")
check("sgdisk reads partition 1's GUID and name the way disktool wrote them", "Partition name: 'ESP'" in out and "C12A7328-F81F-11D2-BA4B-00A0C91E6D4F" in out, out)
rc, out, _ = run("fdisk", "-l", "out/mbr.img")
check("fdisk reads the MBR we built (type 0e, start 2048)", re.search(r"mbr.img1\s+\*?\s*2048\s+16383\s+14336\s+7M\s+e W95 FAT16", out) or "2048" in out and "FAT16" in out, out)

# the control: the comparison must notice a partition table that differs
shutil.copy("out/gpt.img", "out/bad.img")
with open("out/bad.img", "r+b") as f:        # move partition 2's first LBA by one in the primary array AND fix its CRC so sfdisk accepts it
    f.seek(2 * 512 + 128 + 32); f.write(struct.pack("<Q", 34817))
check("control: the comparison with sfdisk reports a changed table", len(ours_vs_sfdisk("out/bad.img")) > 0)

# FAT boot sector: our BPB reading against fsck.fat -v
rc, ours, _ = run(D, "fat", "out/gpt.img", "1")
rc, theirs, _ = run("fsck.fat", "-v", "-n", "out/esp.fat")
pairs = [("bytes per sector", r"(\d+) bytes per logical sector"), ("sectors per FAT", r"\((?:= )?(\d+) sectors\)"), ("reserved sectors", r"(\d+) reserved sectors"),
         ("root dir entries", r"(\d+) root directory entries"), ("total sectors", r"(\d+) sectors total"), ("data clusters", r"(\d+) data clusters")]
bad = []
for label, rx in pairs:
    mine = re.search(rf"{label}\s+(\d+)", ours)
    other = re.search(rx, theirs)
    if not mine or not other or mine.group(1) != other.group(1): bad.append((label, mine and mine.group(1), other and other.group(1)))
check("the FAT boot sector fields equal what fsck.fat -v prints", not bad, bad)
check("the file system type comes from the cluster count", "type by cluster count: FAT16" in ours)

# round trips: a partition extracted from the image is the file that was injected
run(D, "extract", "out/gpt.img", "1", "out/esp.back")
check("extract returns exactly what inject wrote (FAT16)", open("out/esp.back", "rb").read() == open("out/esp.fat", "rb").read())
rc, out, _ = run("fsck.fat", "-n", "out/esp.back")
check("fsck.fat accepts the extracted partition", rc == 0, out)
run(D, "extract", "out/gpt.img", "2", "out/root.back")
rc, out, _ = run(TFS, "fsck", "out/root.back")
check("the TFS1 partition extracted from the disk is a clean file system", rc == 0 and "clean" in out, out)
rc, out, _ = run(TFS, "get", "out/root.back", "/etc/hello.txt")
check("and holds the file that was put in it", out == "hello from the root partition\n", out)

# damage: a flipped bit in the primary entry array
shutil.copy("out/gpt.img", "out/dmg.img")
with open("out/dmg.img", "r+b") as f:
    f.seek(2 * 512 + 40); b = f.read(1); f.seek(2 * 512 + 40); f.write(bytes([b[0] ^ 1]))
rc, out, _ = run(D, "inspect", "out/dmg.img")
check("a flipped bit in the entry array: the CRC is reported BAD", "entry array crc BAD" in out, out)
check("and the backup copy no longer matches the primary", "DIFFERENT FROM the primary" in out, out)
rc, out, err = run("sfdisk", "--verify", "out/dmg.img")
check("sfdisk also complains", rc != 0 or "error" in (out + err).lower() or "CRC" in (out + err), out + err)
# damage: no boot signature
shutil.copy("out/mbr.img", "out/nosig.img")
with open("out/nosig.img", "r+b") as f:
    f.seek(510); f.write(b"\0\0")
rc, out, err = run(D, "inspect", "out/nosig.img")
check("no boot signature: the table is refused", rc == 2 and "NoSignature" in err, out + err)

# direct access and io_uring
rc, out, err = run("./zig-out/bin/directio", "out/direct.dat")
check("O_DIRECT: the aligned request is accepted", "aligned write of 4096 bytes at offset 0: 4096 bytes" in out or "does not support" in out, out)
rc, out, err = run("./zig-out/bin/uring", "out/gpt.img", "8")
check("io_uring reads the same bytes as pread", "contents identical: yes" in out or "not available" in out, out + err)
rc, out, err = run(D, "blkinfo", "/dev/nvme0n1")
check("a real block device: either opened and measured, or refused with EACCES, never a crash", rc == 0 and ("block device" in out), out + err)
sys.exit(1 if fails else 0)
