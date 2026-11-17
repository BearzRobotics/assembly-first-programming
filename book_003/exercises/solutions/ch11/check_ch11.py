#!/usr/bin/env python3
"""check_ch11.py: re-derive the answers of Chapter 11's exercises. Run `make` in book_003/chapters/11-storage-and-block-devices first."""
import os, re, shutil, struct, subprocess, sys, zlib

HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.normpath(os.path.join(HERE, "../../../chapters/11-storage-and-block-devices"))
fails = 0

def run(*a):
    p = subprocess.run(a, capture_output=True, text=True)
    return p.returncode, p.stdout, p.stderr

def check(name, ok, detail=""):
    global fails
    print(("pass  " if ok else "FAIL  ") + name + ("" if ok else "\n    " + str(detail)[:500]))
    fails += 0 if ok else 1

subprocess.run(["zig", "build"], cwd=HERE, check=True)
BIN = os.path.join(HERE, "zig-out/bin/")
os.chdir(CH)
D = "./zig-out/bin/disktool"
img = open("out/gpt.img", "rb").read()

# ex1
sec = 512
rc, out, _ = run(D, "inspect", "out/gpt.img")
m = re.search(r"^\s*2\s+Linux filesystem\s+(\d+)\s+(\d+)\s+(\d+)", out, re.M)
first, last, kib = map(int, m.groups())
run(D, "extract", "out/gpt.img", "2", "out/ex1.part")
check("ex1: partition 2 starts at LBA 18432 = byte 9437184 = 0x900000 and has 45056 sectors", (first, first * sec, hex(first * sec), last - first + 1) == (18432, 9437184, "0x900000", 45056))
check("ex1: dd-style slicing and `disktool extract` give the same bytes", img[first * sec:(last + 1) * sec] == open("out/ex1.part", "rb").read())

# ex2
e = img[446:462]
check("ex2: the protective MBR entry is 00 00 02 00 ee 14 10 04 01 00 00 00 ff ff 00 00", e.hex(" ") == "00 00 02 00 ee 14 10 04 01 00 00 00 ff ff 00 00", e.hex(" "))
check("ex2: type ee, first LBA 1, 65535 sectors, signature 55 aa", (e[4], struct.unpack_from("<II", e, 8), img[510:512]) == (0xee, (1, 65535), b"\x55\xaa"))

# ex3
h1 = img[512:512 + 92]
my, alt, fu, lu = struct.unpack_from("<QQQQ", h1, 24)
total = len(img) // sec
bk = img[(total - 1) * sec:(total - 1) * sec + 92]
bmy, balt, _, _ = struct.unpack_from("<QQQQ", bk, 24)
(barr,) = struct.unpack_from("<Q", bk, 72)
check("ex3: backup header at LBA 65535, array at 65503, last usable 65502, first usable 34", (alt, barr, lu, fu, bmy, balt) == (total - 1, total - 33, total - 34, 34, total - 1, 1) and total == 65536, (alt, barr, lu, fu))
check("ex3: the two copies of the entry array are identical", img[2 * sec:34 * sec] == img[barr * sec:(barr + 32) * sec])

# ex4
rc, out, _ = run("sgdisk", "-p", "out/gpt.img")
check("ex4: sgdisk says partitions will be aligned on 2048-sector boundaries, and ours start at multiples of 2048", "aligned on 2048-sector boundaries" in out and first % 2048 == 0)

# ex5
esp = open("out/esp.fat", "rb").read()
bps, spc, res, nfat, rootent, tot16, _, fat16 = struct.unpack_from("<HBHBHHBH", esp, 11)
tot = tot16 or struct.unpack_from("<I", esp, 32)[0]
root_sectors = (rootent * 32 + bps - 1) // bps
clusters = (tot - res - nfat * fat16 - root_sectors) // spc
rc, out, _ = run("fsck.fat", "-v", "-n", "out/esp.fat")
check("ex5: the cluster count I compute is the one fsck.fat prints", f"{clusters} data clusters" in out, (clusters, out))
check("ex5: 4085 <= clusters < 65525 means FAT16", 4085 <= clusters < 65525 and esp[54:62] == b"FAT16   ")
d = bytearray(esp); d[54:62] = b"FAT32   "; open("out/fat32label.fat", "wb").write(d)
rc, out, _ = run("fsck.fat", "-v", "-n", "out/fat32label.fat")
check("ex5: with the label overwritten by FAT32 the file system is still FAT16 (16 bit entries)", "16 bit entries" in out, out)

# ex6
rc, out, _ = run(BIN + "ex6_counts", "out/gpt.img")
check("ex6: 2048 requests of 512 bytes, 16 requests of 128 KiB", out.splitlines() == ["1 MiB in 512-byte requests: 2048 requests", "1 MiB in 128 KiB requests: 16 requests"], out)

# challenge
def fb(path):
    rc, out, err = run(BIN + "challenge_fallback", path)
    return rc, out
rc, out = fb("out/gpt.img")
check("challenge: an undamaged image uses the primary copy", out.startswith("using the primary copy: 2 partitions"), out)
d = bytearray(img); d[512 + 20] ^= 0xff; open("out/fb1.img", "wb").write(d)
rc, out = fb("out/fb1.img")
check("challenge: a damaged primary header (CRC) falls back to the backup", out.startswith("using the backup copy: 2 partitions"), out)
d = bytearray(img); d[2 * sec + 40] ^= 1; open("out/fb2.img", "wb").write(d)
rc, out = fb("out/fb2.img")
check("challenge: a damaged primary entry array falls back to the backup", out.startswith("using the backup copy: 2 partitions"), out)
d = bytearray(img); d[512 + 20] ^= 0xff; d[(total - 1) * sec + 20] ^= 0xff; open("out/fb3.img", "wb").write(d)
rc, out = fb("out/fb3.img")
check("challenge: when both are damaged it says so and fails", rc == 1 and "both copies are damaged" in out, out)

# doc
rc, lsblk, _ = run("lsblk", "-b", "-dn", "-o", "NAME,SIZE")
ok = True; bad = []
for l in lsblk.splitlines():
    name, size = l.split()
    sectors = int(open(f"/sys/block/{name}/size").read())
    lbs = int(open(f"/sys/block/{name}/queue/logical_block_size").read())
    if sectors * 512 != int(size) or lbs not in (512, 4096): bad.append((name, sectors, size, lbs))
check("doc: for every block device, /sys/block/X/size x 512 equals lsblk's size and the logical block size is 512 or 4096", not bad, bad[:3])
sys.exit(1 if fails else 0)
