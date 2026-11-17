"""fatput.py: put files and directories into a FAT12/16/32 image that mkfs.fat has made. The test fixtures of Project 3 are built
with it, and dosfstools' `fsck.fat -n` is the judge that the result is a valid file system (check_ch33.py runs it on every image).
It is a WRITER, written for the tests, deliberately independent of the Zig reader it tests: it shares no code and no table with it.

What it can do: long names (VFAT: UTF-16 entries with checksum), the 8.3 alias with a numeric tail (`LONGFI~1.TXT`), directories that
grow over several clusters, files in scattered clusters (`fragment=True`), a volume label, entries marked deleted, FAT12's packed
12-bit entries, the FAT32 root directory in a cluster chain and the FSInfo sector. What it does not do: free space reuse after
deleting, the NT lowercase flags, anything but 512-byte sectors, surrogate pairs in names."""
import struct

ATTR_DIR, ATTR_LABEL, ATTR_LFN = 0x10, 0x08, 0x0F
DATE = ((2026 - 1980) << 9) | (3 << 5) | 14          # 2026-03-14 ...
TIME = (15 << 11) | (9 << 5) | (26 // 2)             # ... 15:09:26 (every entry gets the same stamp: the images are reproducible)
SHORT_OK = set(b"ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789!#$%&'()-@^_`{}~")


class Fat:
    def __init__(self, img: bytearray):
        self.img = img
        b = img
        self.bps, self.spc = struct.unpack_from("<HB", b, 11)
        self.reserved, self.nfats, self.root_entries, total16, _media, fatsz16 = struct.unpack_from("<HBHHBH", b, 14)
        total32, fatsz32, _, _, self.root_cluster, self.fsinfo, self.backup = struct.unpack_from("<IIHHIHH", b, 32)
        self.total = total16 or total32
        self.fatsz = fatsz16 or fatsz32
        assert self.bps == 512, "only 512-byte sectors"
        self.root_sectors = (self.root_entries * 32 + self.bps - 1) // self.bps
        self.data_start = self.reserved + self.nfats * self.fatsz + self.root_sectors
        self.clusters = (self.total - self.data_start) // self.spc
        self.kind = 12 if self.clusters < 4085 else 16 if self.clusters < 65525 else 32
        self.fat_off = self.reserved * 512
        n = self.clusters + 2
        self.fat = [self.get_entry(i) for i in range(n)]
        self.csize = self.spc * 512
        self.last_alloc = 1
        self.dirs = {}                       # path -> list of clusters (None for the FAT12/16 root)
        self.chains = {}                     # path -> the clusters of every file and directory put in (for the tests)

    # ---- the table ----
    def get_entry(self, i):
        o = self.fat_off
        if self.kind == 12:
            v = struct.unpack_from("<H", self.img, o + i * 3 // 2)[0]
            return (v >> 4) if i & 1 else (v & 0xFFF)
        if self.kind == 16:
            return struct.unpack_from("<H", self.img, o + 2 * i)[0]
        return struct.unpack_from("<I", self.img, o + 4 * i)[0] & 0x0FFFFFFF

    def flush_fat(self):
        for copy in range(self.nfats):
            o = self.fat_off + copy * self.fatsz * 512
            if self.kind == 12:
                for i, v in enumerate(self.fat):
                    p = o + i * 3 // 2
                    cur = struct.unpack_from("<H", self.img, p)[0]
                    cur = ((cur & 0x000F) | (v << 4)) if i & 1 else ((cur & 0xF000) | v)
                    struct.pack_into("<H", self.img, p, cur)
            elif self.kind == 16:
                for i, v in enumerate(self.fat):
                    struct.pack_into("<H", self.img, o + 2 * i, v)
            else:
                for i, v in enumerate(self.fat):
                    old = struct.unpack_from("<I", self.img, o + 4 * i)[0]
                    struct.pack_into("<I", self.img, o + 4 * i, (old & 0xF0000000) | v)
        if self.kind == 32 and self.fsinfo:
            for sec in {self.fsinfo, (self.backup + self.fsinfo) if self.backup else None}:
                if sec is None:
                    continue
                free = sum(1 for v in self.fat[2:] if v == 0)
                struct.pack_into("<II", self.img, sec * 512 + 488, free, min(self.last_alloc + 1, self.clusters + 1))

    @property
    def eoc(self):
        return {12: 0xFFF, 16: 0xFFFF, 32: 0x0FFFFFFF}[self.kind]

    def alloc(self, n, fragment=False):
        """n free clusters (first fit; with fragment=True every second free cluster, so the chain is scattered), chained."""
        got, c, step = [], 2, 2 if fragment else 1
        while len(got) < n:
            while c < len(self.fat) and self.fat[c] != 0:
                c += 1
            assert c < len(self.fat), "image full"
            got.append(c)
            self.fat[c] = self.eoc            # reserve now so the next search skips it
            c += step
        for a, b in zip(got, got[1:]):
            self.fat[a] = b
        self.last_alloc = max(self.last_alloc, got[-1] if got else 0)
        return got

    def coff(self, c):
        return (self.data_start + (c - 2) * self.spc) * 512

    def write_chain(self, chain, data):
        for i, c in enumerate(chain):
            piece = data[i * self.csize:(i + 1) * self.csize]
            self.img[self.coff(c):self.coff(c) + self.csize] = piece.ljust(self.csize, b"\0")

    def read_chain(self, chain):
        return b"".join(bytes(self.img[self.coff(c):self.coff(c) + self.csize]) for c in chain)

    # ---- directories ----
    def _dir_bytes(self, path):
        chain = self.dirs.get(path)
        if chain is None:                    # the FAT12/16 root: a fixed area before the data
            o = (self.reserved + self.nfats * self.fatsz) * 512
            return o, self.root_entries * 32
        return None, len(chain) * self.csize

    def _slots(self, path):
        """The directory's bytes (a bytearray copy) and a function that stores them back."""
        chain = self.dirs.get(path)
        if chain is None and path != "/":
            raise KeyError(path)
        if path == "/" and self.kind != 32:
            o = (self.reserved + self.nfats * self.fatsz) * 512
            n = self.root_entries * 32
            return bytearray(self.img[o:o + n]), lambda b: self.img.__setitem__(slice(o, o + n), b)
        chain = self.dirs["/"] if path == "/" else chain
        return bytearray(self.read_chain(chain)), lambda b: self.write_chain(chain, bytes(b))

    def _add_entries(self, path, entries):
        buf, store = self._slots(path)
        need = len(entries)
        i = 0
        while i + need <= len(buf) // 32:
            if all(buf[(i + k) * 32] in (0x00,) for k in range(need)) and all(buf[j] == 0 for j in range(i * 32, len(buf))):
                break
            i += 1
        else:                                 # no room: grow the directory by one cluster (FAT32 and subdirectories only)
            chain = self.dirs["/"] if path == "/" else self.dirs[path]
            if path == "/" and self.kind != 32:
                raise RuntimeError("FAT12/16 root directory is full")
            new = self.alloc(1)[0]
            self.fat[chain[-1]] = new
            chain.append(new)
            self.write_chain([new], b"")
            buf, store = self._slots(path)
            return self._add_entries(path, entries)
        for k, e in enumerate(entries):
            buf[(i + k) * 32:(i + k + 1) * 32] = e
        store(buf)
        return i

    @staticmethod
    def _short_ok(name):
        base, dot, ext = name.partition(".")
        return (name == name.upper() and 1 <= len(base) <= 8 and len(ext) <= 3 and "." not in ext and
                all(c in SHORT_OK for c in (base + ext).encode("ascii", "replace")) and name.isascii())

    def _alias(self, path, name):
        existing = set()
        buf, _ = self._slots(path)
        for i in range(0, len(buf), 32):
            if buf[i] and buf[i] != 0xE5 and buf[i + 11] != ATTR_LFN:
                existing.add(bytes(buf[i:i + 11]))
        stem, dot, ext = name.upper().rpartition(".") if "." in name else (name.upper(), "", "")
        clean = lambda s: "".join(c for c in s if c.isascii() and ord(c) in SHORT_OK)
        stem, ext = clean(stem), clean(ext)[:3]
        for n in range(1, 1000):
            tail = f"~{n}"
            raw = (stem[:8 - len(tail)] + tail).ljust(8) + ext.ljust(3)
            if raw.encode("ascii") not in existing:
                return raw.encode("ascii")
        raise RuntimeError("no alias")

    @staticmethod
    def _checksum(short):
        s = 0
        for c in short:
            s = ((s >> 1) | ((s & 1) << 7)) + c & 0xFF
        return s

    def _entry(self, short, attr, cluster, size):
        return struct.pack("<11sBBBHHHHHHHI", short, attr, 0, 0, TIME, DATE, DATE, cluster >> 16, TIME, DATE, cluster & 0xFFFF, size)

    def _lfn(self, name, short):
        units = list(name.encode("utf-16-le"))
        chars = [units[i] | (units[i + 1] << 8) for i in range(0, len(units), 2)]
        chars += [0] if len(chars) % 13 else []
        chars += [0xFFFF] * (-len(chars) % 13)
        parts = [chars[i:i + 13] for i in range(0, len(chars), 13)]
        ck = self._checksum(short)
        out = []
        for idx in range(len(parts), 0, -1):
            c = parts[idx - 1]
            order = idx | (0x40 if idx == len(parts) else 0)
            out.append(struct.pack("<B5HBBB6HH2H", order, *c[0:5], ATTR_LFN, 0, ck, *c[5:11], 0, *c[11:13]))
        return out

    def _add(self, path, name, attr, cluster, size, deleted=False):
        if self._short_ok(name):
            short, lfn = name.upper().partition(".")[0].ljust(8).encode() + name.partition(".")[2].ljust(3).encode(), []
        else:
            short = self._alias(path, name)
            lfn = self._lfn(name, short)
        entries = lfn + [self._entry(short, attr, cluster, size)]
        if deleted:
            entries = [bytes([0xE5]) + e[1:] for e in entries]
        self._add_entries(path, entries)

    @staticmethod
    def _split(p):
        parent, _, name = p.rstrip("/").rpartition("/")
        return (parent or "/"), name

    def mkdir(self, path):
        parent, name = self._split(path)
        c = self.alloc(1)[0]
        pc = 0 if parent == "/" else self.dirs[parent][0]
        self.write_chain([c], self._entry(b".          ", ATTR_DIR, c, 0) + self._entry(b"..         ", ATTR_DIR, pc, 0))
        self.dirs[path] = [c]
        self.chains[path] = self.dirs[path]                    # the same list: the directory may grow later
        self._add(parent, name, ATTR_DIR, c, 0)

    def put(self, path, data, fragment=False, deleted=False):
        parent, name = self._split(path)
        chain = self.alloc(-(-len(data) // self.csize), fragment) if data else []
        self.write_chain(chain, data)
        if deleted:
            for c in chain:                  # a real deletion frees the file's clusters in the FAT; the data stays where it was
                self.fat[c] = 0
        else:
            self.chains[path] = chain
        self._add(parent, name, 0, chain[0] if chain else 0, len(data), deleted)

    def set_label(self, label):
        self._add("/", label.upper().ljust(11), ATTR_LABEL, 0, 0) if False else None
        buf, store = self._slots("/")
        e = self._entry(label.upper().ljust(11).encode(), ATTR_LABEL, 0, 0)
        self._add_entries("/", [e])

    def finish(self):
        self.flush_fat()


def populate(img: bytearray, tree: dict, fragment=(), deleted=(), label=None):
    """tree: {"/path": bytes | None}; None means a directory. Parents must come first."""
    f = Fat(img)
    f.dirs["/"] = ([f.root_cluster] if f.kind == 32 else None)
    if f.kind == 32:
        f.dirs["/"] = chain_of(f, f.root_cluster)
    for path, data in tree.items():
        if data is None:
            f.mkdir(path)
        else:
            f.put(path, data, fragment=path in fragment, deleted=path in deleted)
    if label:
        f.set_label(label)
    f.finish()
    return f


def chain_of(f, c):
    out = []
    while 2 <= c < 0x0FFFFFF8 and c not in out:
        out.append(c)
        c = f.fat[c]
    return out
