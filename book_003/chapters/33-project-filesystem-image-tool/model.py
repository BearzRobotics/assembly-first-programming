"""model.py: the specification of imgtool (README section 33.2) as a program: given the command line, what must it print?
It computes the answer from the TRUTH about the fixtures (fixtures.py: what was put into each image, and manifest.json: what the
independent builders say about it), never by reading an image: it is an oracle for any implementation of the interface."""
import json
import os

import fixtures

HERE = os.path.dirname(os.path.abspath(__file__))


class Usage(Exception):
    pass


def load_manifest(imgdir):
    with open(os.path.join(imgdir, "manifest.json")) as f:
        return json.load(f)


def children(tree, path):
    """(name, is_dir, size) of the entries directly inside directory `path` of a tree {"/a/b": bytes | None}."""
    prefix = "" if path == "/" else path
    out = {}
    for p, data in tree.items():
        if not p.startswith(prefix + "/"):
            continue
        rest = p[len(prefix) + 1:]
        if "/" in rest:
            continue
        out[rest] = (data is None, 0 if data is None else len(data))
    return sorted(out.items(), key=lambda kv: kv[0].encode())


def resolve(tree, path):
    """The key of `path` in the tree, matching ASCII-case-insensitively as FAT does; "/" is the root."""
    parts = [c for c in path.split("/") if c]
    cur = ""
    for c in parts:
        hit = None
        for name, _ in children(tree, cur or "/"):
            if name.encode().lower() == c.encode().lower() and all(ord(x) < 128 or True for x in name):
                hit = name
                break
        if hit is None:
            return None
        cur = cur + "/" + hit
    return cur or "/"


def run(args, imgdir):
    """Returns (stdout bytes, stderr str, status, files) where files = {dest: bytes} for `extract`."""
    manifest = load_manifest(imgdir)
    part, rest = None, list(args)
    if rest[:1] in (["-p"], ["--part"]):
        if len(rest) < 2 or not rest[1].isdigit():
            raise Usage
        part, rest = int(rest[1]), rest[2:]
    if not rest:
        raise Usage
    cmd, rest = rest[0], rest[1:]
    need = {"parts": (1, 1), "identify": (1, 1), "ls": (1, 2), "tree": (1, 2), "cat": (2, 2), "extract": (3, 3)}
    if cmd not in need or not need[cmd][0] <= len(rest) <= need[cmd][1]:
        raise Usage
    image = rest[0]
    if not os.path.exists(os.path.join(imgdir, image)):
        return b"", f"imgtool: {image}: No such file or directory\n", 1, {}
    name = os.path.basename(image)
    table = fixtures.TABLES.get(name)
    if cmd == "parts":
        if part is not None:
            raise Usage
        if not table:
            return b"scheme: none\n", "", 0, {}
        out = f"scheme: {table['scheme']}\n"
        for p in table["parts"]:
            out += f"{p[0]:>2} start={p[1]} sectors={p[2]} type={p[3]}" + (f" name={p[4]}" if table["scheme"] == "gpt" else "") + "\n"
        return out.encode(), "", 0, {}
    # which file system?
    if part is not None:
        if not table or not 1 <= part <= len(table["parts"]):
            return b"", f"imgtool: {image}: no partition {part}\n", 1, {}
        info = manifest[name][str(part)]
        tree = fixtures.TREES.get(name, {}).get(part)
    elif table:
        info, tree = {"kind": "unknown"}, None              # the first sector of a partitioned disk is not a file system
    else:
        info, tree = manifest[name]["0"], fixtures.TREES.get(name, {}).get(0)
    kind = info["kind"]
    if cmd == "identify":
        if kind in ("empty", "unknown"):
            return f"filesystem: {kind}\n".encode(), "", 1, {}
        if kind.startswith("FAT"):
            out = (f"filesystem: {kind}\nlabel: {info['label']}\nbytes per sector: {info['bps']}\nsectors per cluster: {info['spc']}\n"
                   f"reserved sectors: {info['reserved']}\nfats: {info['fats']}\nsectors per fat: {info['fatsz']}\n"
                   f"data clusters: {info['clusters']}\n")
        else:
            out = f"filesystem: {kind}\nlabel: {info['label']}\nblock size: {info['block']}\nblocks: {info['blocks']}\n"
        return out.encode(), "", 0, {}
    if not kind.startswith("FAT"):
        return b"", f"imgtool: {image}: not a FAT file system\n", 1, {}
    path = rest[1] if len(rest) > 1 else "/"
    key = resolve(tree, path)
    if key is None:
        return b"", f"imgtool: {path}: no such file or directory\n", 1, {}
    is_dir = key == "/" or tree[key] is None
    if cmd in ("ls", "tree"):
        if not is_dir:
            return b"", f"imgtool: {path}: not a directory\n", 1, {}
        if cmd == "ls":
            out = "".join(f"{'d' if d else '-'} {size:>10} {n}\n" for n, (d, size) in children(tree, key))
            return out.encode(), "", 0, {}
        lines = ["/" if key == "/" else key.rsplit("/", 1)[1] + "/"]

        def walk(d, depth):
            for n, (isd, _) in children(tree, d):
                lines.append("  " * depth + n + ("/" if isd else ""))
                if isd:
                    walk((d if d != "/" else "") + "/" + n, depth + 1)
        walk(key, 1)
        return ("\n".join(lines) + "\n").encode(), "", 0, {}
    if is_dir:
        return b"", f"imgtool: {path}: is a directory\n", 1, {}
    data = tree[key]
    if cmd == "cat":
        return data, "", 0, {}
    return b"", "", 0, {rest[2]: data}
