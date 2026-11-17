#!/usr/bin/env python3
"""fuzz_tfs.py [SEQUENCES]: random sequences of mkdir/put/rm/get against the `tfs` tool and a model (a dict). After every
sequence: the tree must equal the model's, every file must read back identical, fsck must be clean, and the independent
reader tfs_read.py must show the same tree. `--broken` runs the same checks against a model with a deliberate error: the
fuzzer must then report a difference (a test that cannot fail proves nothing)."""
import os, random, subprocess, sys, hashlib

TFS = "./zig-out/bin/tfs"
IMG = "out/fuzz.img"
NAMES = ["a", "b", "c", "dd", "readme", "x" * 27, "y" * 28, "", "n.txt"]

def run(*args, check=False):
    p = subprocess.run([TFS, *args], capture_output=True)
    return p.returncode, p.stdout, p.stderr.decode().strip()

class Model:
    def __init__(self, broken=False):
        self.tree = {"/": None}          # path -> None (directory) or bytes
        self.broken = broken
    def resolve(self, par):
        # the walk of Image.lookup: a file in the middle of the path is NotDir, a missing name is NotFound
        cur = "/"
        for part in [x for x in par.split("/") if x]:
            if self.tree[cur] is not None: return "NotDir"
            nxt = (cur.rstrip("/") + "/" + part)
            if nxt not in self.tree: return "NotFound"
            cur = nxt
        return None
    def norm(self, p): return p.rstrip("/") or "/"
    def parent(self, p): return p.rsplit("/", 1)[0] or "/"
    def name(self, p): return p.rsplit("/", 1)[1]
    def put(self, p, data):
        p = self.norm(p)
        n = self.name(p) if p != "/" else ""
        if p != "/" and p.rsplit("/", 1)[0] == "": pass
        if n == "" or len(n) > 27: return "NameTooLong"
        par = self.parent(p)
        r = self.resolve(par)
        if r: return r
        if self.tree[par] is not None: return "NotDir"
        if p in self.tree and self.tree[p] is None: return "IsDir"
        self.tree[p] = data
    def mkdir(self, p):
        p = self.norm(p)
        n = self.name(p) if p != "/" else ""
        
        if n == "" or len(n) > 27: return "NameTooLong"
        par = self.parent(p)
        r = self.resolve(par)
        if r: return r
        if self.tree[par] is not None: return "NotDir"
        if p in self.tree: return "Exists"
        self.tree[p] = None
    def rm(self, p):
        p = self.norm(p)
        if p == "/": return "NotFound"
        par = self.parent(p)
        r = self.resolve(par)
        if r: return r
        if self.tree[par] is not None: return "NotDir"
        if p not in self.tree: return "NotFound"
        if self.tree[p] is None and any(q != p and q.startswith(p + "/") for q in self.tree): return "NotEmpty"
        if self.broken and self.tree[p] is not None and len(self.tree[p]) > 12 * 1024:
            return None                   # the deliberate error: pretend a big file cannot be removed
        del self.tree[p]

def tree_lines(model):
    out = ["/"]
    def walk(d, depth):
        kids = sorted(p for p in model.tree if p != "/" and model.parent(p) == d)
        for p in kids:
            n = model.name(p)
            if model.tree[p] is None:
                out.append("  " * depth + n + "/"); walk(p, depth + 1)
            else:
                out.append("  " * depth + f"{n} ({len(model.tree[p])} bytes)")
    walk("/", 1)
    return out

def one(seq, broken):
    rnd = random.Random(seq)
    m = Model(broken)
    run("mkfs", "--time", "1", IMG, "2048", "256")
    paths = ["/"]
    for step in range(40):
        op = rnd.choice(["put", "put", "mkdir", "rm", "get"])
        base = rnd.choice(paths + ["/nodir"])
        p = (base.rstrip("/") + "/" + rnd.choice(NAMES))
        if op == "put":
            size = rnd.choice([0, 1, 100, 1023, 1024, 1025, 5000, 12 * 1024, 12 * 1024 + 1, 40000])
            data = bytes(rnd.randrange(256) for _ in range(min(size, 64))) * (size // 64 + 1)
            data = data[:size]
            open("out/fuzz.in", "wb").write(data)
            want = m.put(p, data)
            rc, _, err = run("put", "--time", "2", IMG, "out/fuzz.in", p)
        elif op == "mkdir":
            want = m.mkdir(p); rc, _, err = run("mkdir", "--time", "2", IMG, p)
        elif op == "rm":
            want = m.rm(p); rc, _, err = run("rm", "--time", "2", IMG, p)
        else:
            rc, out, err = run("get", IMG, p)
            if p in m.tree and m.tree[p] is not None:
                if rc != 0 or out != m.tree[p]: return f"seq {seq} step {step}: get {p} differs"
            continue
        got = None if rc == 0 else err.split(": ")[-1]
        if got != want:
            return f"seq {seq} step {step}: {op} {p}: tool says {got}, model says {want}"
        if want is None:
            paths = [q for q in m.tree if m.tree[q] is None]
    rc, out, _ = run("tree", IMG)
    if out.decode().splitlines() != tree_lines(m): return f"seq {seq}: tree differs"
    rc, out, _ = run("fsck", IMG)
    if rc != 0: return f"seq {seq}: fsck says {out.decode().strip()}"
    ref = subprocess.run([sys.executable, "tfs_read.py", IMG, "tree"], capture_output=True).stdout.decode().splitlines()
    if ref != tree_lines(m): return f"seq {seq}: the independent reader sees a different tree"
    for p, data in m.tree.items():
        if data is not None:
            rc, out, _ = run("get", IMG, p)
            if out != data: return f"seq {seq}: {p} reads back differently"
    return None

if __name__ == "__main__":
    n = int(sys.argv[1]) if len(sys.argv) > 1 and sys.argv[1].isdigit() else 60
    broken = "--broken" in sys.argv
    os.makedirs("out", exist_ok=True)
    for seq in range(n):
        msg = one(seq, broken)
        if msg:
            print("DIFFERENCE" if broken else "FAIL", msg)
            sys.exit(1)
    print(f"{n} random sequences: tool, model and independent reader agree")
