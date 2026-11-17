#!/usr/bin/env python3
"""tfs_read.py: a second reader for TFS1 images, written from the layout table of section 10.7 only (it shares no code with
src/tfs.zig). `tfs_read.py IMAGE tree` prints the tree like `tfs tree`; `cat PATH` writes a file; `blocks PATH` lists its blocks.
If the two readers ever disagree about an image, one of them (or the table) is wrong."""
import struct, sys, zlib

BS = 1024

class Image:
    def __init__(self, path):
        self.data = open(path, "rb").read()
        sb = self.data[:BS]
        if sb[:4] != b"TFS1":
            raise SystemExit("not a TFS1 image")
        if zlib.crc32(sb[:60]) != struct.unpack_from("<I", sb, 60)[0]:
            raise SystemExit("superblock checksum does not match")
        (self.version, self.block_size, self.total, self.inodes, self.ibm, self.bbm, self.itab, self.dstart,
         self.free_blocks, self.free_inodes, self.root, self.mtime) = struct.unpack_from("<HHIIIIIIIIII", sb, 4)

    def inode(self, n):
        off = self.itab * BS + (n - 1) * 64
        mode, links, size, mtime = struct.unpack_from("<HHII", self.data, off)
        direct = struct.unpack_from("<12I", self.data, off + 12)
        (indirect,) = struct.unpack_from("<I", self.data, off + 60)
        return dict(mode=mode, links=links, size=size, mtime=mtime, direct=list(direct), indirect=indirect)

    def blocks(self, ino):
        i = self.inode(ino)
        n = (i["size"] + BS - 1) // BS
        out = []
        for k in range(n):
            if k < 12:
                out.append(i["direct"][k])
            else:
                out.append(struct.unpack_from("<I", self.data, i["indirect"] * BS + 4 * (k - 12))[0])
        return out

    def content(self, ino):
        i = self.inode(ino)
        buf = b"".join(b"\0" * BS if b == 0 else self.data[b * BS:(b + 1) * BS] for b in self.blocks(ino))
        return buf[: i["size"]]

    def entries(self, ino):
        raw = self.content(ino)
        for off in range(0, len(raw), 32):
            n = struct.unpack_from("<I", raw, off)[0]
            if n:
                yield raw[off + 4: off + 32].split(b"\0")[0].decode(), n

    def walk(self, ino=None, depth=1, out=None):
        ino = ino or self.root
        out = [] if out is None else out
        for name, n in sorted(self.entries(ino)):
            i = self.inode(n)
            if i["mode"] & 0o170000 == 0o040000:
                out.append("  " * depth + name + "/")
                self.walk(n, depth + 1, out)
            else:
                out.append("  " * depth + f"{name} ({i['size']} bytes)")
        return out

    def lookup(self, path):
        ino = self.root
        for part in [p for p in path.split("/") if p]:
            ino = dict(self.entries(ino))[part]
        return ino

if __name__ == "__main__":
    img = Image(sys.argv[1])
    cmd = sys.argv[2]
    if cmd == "tree":
        print("/")
        print("\n".join(img.walk()))
    elif cmd == "cat":
        sys.stdout.buffer.write(img.content(img.lookup(sys.argv[3])))
    elif cmd == "blocks":
        print(" ".join(map(str, img.blocks(img.lookup(sys.argv[3])))))
