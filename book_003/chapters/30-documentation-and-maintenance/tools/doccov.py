#!/usr/bin/env python3
"""doccov.py - documentation coverage of Zig sources: every public declaration (and every field of a public struct) needs a `///`
doc comment directly above it.

    python3 -I doccov.py [--min PERCENT] FILE.zig...

Prints one line per file and, for every missing comment, `FILE:LINE name`. Exit status 1 when the coverage is below --min
(default 100). It reads lines, not syntax: it understands `pub fn|const|var`, `export fn`, and the fields of a
`pub const X = struct/extern struct/union {` (a field is a line `name: type...,` one level inside). Enum members written on the
line of the `enum {` are not checked (document the enum itself). A deliberately simple tool: its limits are in docs/maintenance.md."""
import re
import sys

DECL = re.compile(r"^(\s*)(pub\s+(?:inline\s+|noinline\s+)?(?:fn|const|var)|export\s+fn)\s+(\w+)")
CONTAINER = re.compile(r"^(\s*)pub\s+const\s+(\w+)\s*=\s*(?:extern\s+|packed\s+)?(struct|union)\b.*\{\s*$")
FIELD = re.compile(r"^(\s+)(\w+)\s*:\s*[^=;]+(?:=[^;]+)?,\s*(?://.*)?$")


def check(path):
    lines = open(path, encoding="utf-8").read().split("\n")
    items, missing = 0, []
    containers = []                      # indentation of the `pub const X = struct {` lines we are inside
    for i, line in enumerate(lines):
        if line.startswith("//!") or not line.strip():
            continue
        while containers and re.match(r"^" + containers[-1] + r"\}", line):
            containers.pop()
        name = None
        m = DECL.match(line)
        if m:
            name = m.group(3)
        elif containers and (f := FIELD.match(line)) and len(f.group(1)) == len(containers[-1]) + 4:
            name = f.group(2)
        if name:
            items += 1
            j = i - 1
            while j >= 0 and lines[j].lstrip().startswith("@"):      # attributes between comment and declaration
                j -= 1
            if not (j >= 0 and lines[j].lstrip().startswith("///")):
                missing.append(f"{path}:{i + 1} {name}")
        c = CONTAINER.match(line)
        if c:
            containers.append(c.group(1))
    return items, missing


def main(argv):
    minimum = 100.0
    if argv and argv[0] == "--min":
        minimum, argv = float(argv[1]), argv[2:]
    bad = False
    for path in argv:
        items, missing = check(path)
        pct = 100.0 if items == 0 else 100.0 * (items - len(missing)) / items
        print(f"{path}: {items} items, {items - len(missing)} documented ({pct:.0f}%)")
        for m in missing:
            print("  missing:", m)
        bad |= pct < minimum
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
