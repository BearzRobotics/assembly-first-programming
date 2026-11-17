"""fixtures.py: the disk images of Project 3, and the truth about what is in them. `python3 fixtures.py OUTDIR` builds them
(deterministic: the same bytes every time, so the acceptance tests' expectations are exact). The truth is data (TREES, TABLES) that
model.py turns into the output every tool must print; the images are built from the same data by fatput.py, dosfstools and e2fsprogs,
and check_ch33.py has `fsck.fat` and `sfdisk` confirm them, so the tests do not rest on the reference reader's opinion."""
import json
import os
import struct
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import fatput


def blob(seed, n):
    """n deterministic bytes (a small xorshift generator: the content of a file is not its name)."""
    x, out = seed * 2654435761 % 2**32 or 1, bytearray()
    while len(out) < n:
        x ^= (x << 13) & 0xFFFFFFFF
        x ^= x >> 17
        x ^= (x << 5) & 0xFFFFFFFF
        out += struct.pack("<I", x)
    return bytes(out[:n])


def many(prefix, count, ext):
    return {f"/many/{prefix} {i:03d}.{ext}": blob(1000 + i, 10 + i * 3) for i in range(count)}


# image -> partition key (0 = the image is the file system) -> {"/path": bytes (a file) | None (a directory)}
SMALL = {
    "/README.TXT": b"The small image.\nTwo lines.\n",
    "/docs": None,
    "/docs/Long File Name.txt": blob(1, 1500),
    "/docs/readme.md": b"# readme\n\nlower case needs a long name entry.\n",
    "/docs/UPPER.TXT": blob(2, 700),
    "/docs/a.b.c.txt": blob(3, 33),
    "/docs/no_ext": blob(4, 5),
    "/docs/café crème.txt": "unicode names are UTF-16 on disk\n".encode(),
    "/empty.bin": b"",
    "/docs/sub": None,
    "/docs/sub/deep file.dat": blob(5, 4000),
}
FAT32_TREE = dict(SMALL)
FAT32_TREE.update({"/many": None, "/big.bin": blob(77, 150_000)})
FAT32_TREE.update(many("file number", 60, "dat"))

TREES = {
    "fat12.img": {0: SMALL},
    "fat16.img": {0: SMALL},
    "fat32.img": {0: FAT32_TREE},
    "mbr.img": {1: SMALL},                 # partition 1 is FAT16; partition 2 is ext2 (no tree: identify only)
    "gpt.img": {1: FAT32_TREE},            # partition 1 is FAT32; partition 2 is ext2
}
FRAGMENT = {"/big.bin", "/docs/Long File Name.txt"}          # stored in scattered clusters
DELETED = {"/docs/old notes.txt": b"this file was deleted\n"}   # its directory entries are marked 0xE5: it must not show up

MBR_SCRIPT = "label: dos\nlabel-id: 0x5ec0de01\nunit: sectors\nstart=2048, size=65536, type=e, bootable\nstart=67584, size=8192, type=83\n"
GPT_SCRIPT = ("label: gpt\nlabel-id: 6D1C0A7E-0F4B-4A5C-9D3E-1B2A3C4D5E6F\nunit: sectors\n"
              "start=2048, size=81920, type=EBD0A0A2-B9E5-4433-87C0-68B6B72699C7, uuid=11111111-2222-3333-4444-555555555555, name=\"DATA\"\n"
              "start=86016, size=8192, type=0FC63DAF-8483-4772-8E79-3D69D8477DE4, uuid=66666666-7777-8888-9999-AAAAAAAAAAAA, name=\"linux root\"\n")
TABLES = {
    "mbr.img": {"scheme": "mbr", "sectors": 100000, "parts": [(1, 2048, 65536, "0x0e"), (2, 67584, 8192, "0x83")]},
    "gpt.img": {"scheme": "gpt", "sectors": 100000, "parts": [
        (1, 2048, 81920, "EBD0A0A2-B9E5-4433-87C0-68B6B72699C7", "DATA"),
        (2, 86016, 8192, "0FC63DAF-8483-4772-8E79-3D69D8477DE4", "linux root")]},
}


def run(*cmd, **kw):
    return subprocess.run(cmd, check=True, capture_output=True, text=True, **kw)


def make_fat(path, kind, blocks_1k, spc, label, tree):
    if os.path.exists(path):
        os.remove(path)                                  # mkfs.fat -C will not overwrite
    run("mkfs.fat", "-C", "-F", str(kind), "-i", "11223344", "-n", label, "-s", str(spc), "--invariant", path, str(blocks_1k))
    img = bytearray(open(path, "rb").read())
    full = dict(tree)
    full.update(DELETED)
    f = fatput.populate(img, full, fragment=FRAGMENT, deleted=set(DELETED), label=label)
    open(path, "wb").write(img)
    def runs(chain):
        return sum(1 for i, c in enumerate(chain) if i == 0 or c != chain[i - 1] + 1)
    f.chains["/"] = f.dirs["/"] or []                      # the FAT12/16 root has no clusters of its own
    chains = {p: [c[0] if c else 0, len(c), runs(c)] for p, c in f.chains.items()}      # first cluster, clusters, fragments
    return {"kind": f"FAT{f.kind}", "label": label, "bps": f.bps, "spc": f.spc, "reserved": f.reserved, "fats": f.nfats,
            "fatsz": f.fatsz, "clusters": f.clusters, "chains": chains}


def make_ext2(path, mib, label):
    run("mke2fs", "-q", "-F", "-t", "ext2", "-b", "1024", "-L", label, "-U", "12345678-1234-1234-1234-123456789abc", "-E",
        "hash_seed=12345678-1234-1234-1234-123456789abc", path, str(mib * 1024))
    return {"kind": "ext2/3/4", "label": label, "block": 1024, "blocks": mib * 1024}


def build_disk(path, script, sectors, parts):
    with open(path, "wb") as f:
        f.truncate(sectors * 512)
    subprocess.run(["sfdisk", "--no-reread", "--no-tell-kernel", "-q", path], input=script, check=True, capture_output=True, text=True)
    with open(path, "r+b") as f:
        for start, data_path in parts:
            f.seek(start * 512)
            f.write(open(data_path, "rb").read())


def build_all(out):
    os.makedirs(out, exist_ok=True)
    info = {}
    info["fat12.img"] = {0: make_fat(f"{out}/fat12.img", 12, 1440, 1, "FLOPPY", TREES["fat12.img"][0])}
    info["fat16.img"] = {0: make_fat(f"{out}/fat16.img", 16, 32768, 4, "DATA16", TREES["fat16.img"][0])}
    info["fat32.img"] = {0: make_fat(f"{out}/fat32.img", 32, 40960, 1, "DATA32", TREES["fat32.img"][0])}
    p16 = make_fat(f"{out}/p1.tmp", 16, 32768, 4, "DISK1", SMALL)
    e1 = make_ext2(f"{out}/p2.tmp", 4, "extvol")
    build_disk(f"{out}/mbr.img", MBR_SCRIPT, 100000, [(2048, f"{out}/p1.tmp"), (67584, f"{out}/p2.tmp")])
    info["mbr.img"] = {1: p16, 2: e1}
    g32 = make_fat(f"{out}/p3.tmp", 32, 40960, 1, "DISK3", FAT32_TREE)
    build_disk(f"{out}/gpt.img", GPT_SCRIPT, 100000, [(2048, f"{out}/p3.tmp"), (86016, f"{out}/p2.tmp")])
    info["gpt.img"] = {1: g32, 2: e1}
    for t in ("p1.tmp", "p2.tmp", "p3.tmp"):
        os.remove(f"{out}/{t}")
    with open(f"{out}/blank.img", "wb") as f:
        f.truncate(1 << 20)
    with open(f"{out}/noise.img", "wb") as f:
        f.write(blob(99, 1 << 16))
    info["blank.img"] = {0: {"kind": "empty"}}
    info["noise.img"] = {0: {"kind": "unknown"}}
    with open(f"{out}/manifest.json", "w") as f:
        json.dump({k: {str(p): v for p, v in d.items()} for k, d in info.items()}, f, indent=1, sort_keys=True)
    return info


if __name__ == "__main__":
    build_all(sys.argv[1] if len(sys.argv) > 1 else "out/images")
    print("images built")
