#!/usr/bin/env python3
"""apidiff.py - compare the public interface of two versions of the library and say which version bump the change needs.

    python3 -I apidiff.py OLD_DIR NEW_DIR        (each holds tally.zig and capi.zig; src/ or versions/vX.Y.Z/)

Three views are compared:
  1. the Zig API: the signature of every `pub` declaration of tally.zig (what a Zig user compiles against) and the fields of its
     public structs, with their defaults;
  2. the C structures: the field lists of the `extern struct`s of capi.zig (what a C user's compiled code depends on: a size or an
     offset that changes breaks old binaries without any compile error);
  3. the exported symbols of libtally.so, built from capi.zig, as `nm -D` reports them.
A removed or changed item needs a MAJOR bump; an added one needs a MINOR bump; no difference at all needs PATCH. The tool then reads the
`version` constant of both sides and says whether the bump that was made is enough. It reads source text, not syntax: renaming a
parameter shows as a change (it is one, for callers who pass it by name in other languages' wrappers)."""
import os
import re
import subprocess
import sys

RANK = {"patch": 0, "minor": 1, "major": 2}


def read(d, name):
    return open(os.path.join(d, name), encoding="utf-8").read()


def zig_api(text):
    """{'fn isSpace': '(c: u8) bool', 'const Counts.lines': 'u64 = 0', ...} for the pub items of tally.zig."""
    items, lines, stack = {}, text.split("\n"), []
    for i, line in enumerate(lines):
        while stack and re.match(r"^" + stack[-1][0] + r"\}", line):
            stack.pop()
        m = re.match(r"^(\s*)pub\s+fn\s+(\w+)\s*(\(.*?)\s*\{\s*$", line)
        if m:
            owner = ".".join(n for _, n in stack)
            items[f"fn {owner + '.' if owner else ''}{m.group(2)}"] = m.group(3)
            continue
        m = re.match(r"^(\s*)pub\s+const\s+(\w+)\s*=\s*(?:extern\s+|packed\s+)?(struct|union|enum)\b.*\{\s*$", line)
        if m:
            stack.append((m.group(1), m.group(2)))
            items[f"type {'.'.join(n for _, n in stack)}"] = m.group(3)
            continue
        m = re.match(r"^(\s*)pub\s+const\s+(\w+)(?::\s*\S+)?\s*=\s*(.*);\s*$", line)
        if m:
            items[f"const {m.group(2)}"] = m.group(3) if m.group(3).startswith('"') is False else "string"
            continue
        m = re.match(r"^(\s+)(\w+):\s*([^,=]+?)(?:\s*=\s*([^,]+))?,\s*$", line)
        if m and stack and len(m.group(1)) == len(stack[-1][0]) + 4:
            owner = ".".join(n for _, n in stack)
            items[f"field {owner}.{m.group(2)}"] = m.group(3) + (f" = {m.group(4)}" if m.group(4) else "")
        m = re.match(r"^(\s*)pub\s+const\s+(\w+)\s*=\s*enum\s*\{\s*(.*?)\s*\}\s*;", line)
        if m:
            items[f"values {m.group(2)}"] = m.group(3)
    return items


def c_structs(text):
    """{'TallyCounts': ['lines:u64', ...]} for the extern structs of capi.zig."""
    out = {}
    for m in re.finditer(r"pub const (\w+) = extern struct \{(.*?)\n\};", text, re.S):
        out[m.group(1)] = re.findall(r"^\s+(\w+):\s*(\w+),", m.group(2), re.M)
    return {k: [f"{a}:{b}" for a, b in v] for k, v in out.items()}


def symbols(d, tmp):
    so = os.path.join(tmp, "lib" + os.path.basename(os.path.normpath(d)) + ".so")
    p = subprocess.run(["zig", "build-lib", "-dynamic", "-OReleaseSmall", f"-femit-bin={so}", "--cache-dir", os.path.join(tmp, "cache"),
                        os.path.join(d, "capi.zig")], capture_output=True, text=True, timeout=900)
    if p.returncode:
        sys.exit("zig build-lib failed:\n" + p.stderr[-800:])
    nm = subprocess.run(["nm", "-D", "--defined-only", so], capture_output=True, text=True).stdout
    return sorted(l.split()[-1] for l in nm.splitlines() if l.split()[-1].startswith("tally_"))


def version(d):
    return re.search(r'pub const version = "(\d+)\.(\d+)\.(\d+)"', read(d, "tally.zig")).groups()


def diff(old, new, label):
    need, notes = "patch", []
    for k in sorted(set(old) | set(new)):
        if k not in new:
            notes.append(f"  REMOVED  {label} {k}")
            need = "major"
        elif k not in old:
            notes.append(f"  added    {label} {k}")
            need = max(need, "minor", key=RANK.get)
        elif old[k] != new[k]:
            notes.append(f"  CHANGED  {label} {k}: {old[k]}  ->  {new[k]}")
            need = "major"
    return need, notes


def main(a, b):
    tmp = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "out", "apidiff")
    os.makedirs(tmp, exist_ok=True)
    need, report = "patch", []
    for label, f in (("zig", lambda d: zig_api(read(d, "tally.zig"))),
                     ("c-struct", lambda d: {k: ",".join(v) for k, v in c_structs(read(d, "capi.zig")).items()}),
                     ("symbol", lambda d: {s: "exported" for s in symbols(d, tmp)})):
        n, notes = diff(f(a), f(b), label)
        report += notes
        need = max(need, n, key=RANK.get)
    va, vb = version(a), version(b)
    made = "major" if va[0] != vb[0] else "minor" if va[1] != vb[1] else "patch" if va[2] != vb[2] else "none"
    print(f"{a} ({'.'.join(va)})  ->  {b} ({'.'.join(vb)})")
    print("\n".join(report) or "  (no difference in the public interface)")
    print(f"needed bump: {need}; bump made: {made}")
    ok = made != "none" and RANK[made] >= RANK[need] if need != "patch" or made != "none" else True
    print("verdict: " + ("ok" if ok else f"VERSION TOO LOW: this change needs a {need} release"))
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1], sys.argv[2]))
