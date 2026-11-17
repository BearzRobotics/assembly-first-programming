#!/usr/bin/env python3
"""examples.py - compile and run the Zig examples in the documentation, so that they cannot rot.

    python3 -I examples.py [--module NAME=PATH] FILE.md...

Every fenced block that follows the line `<!-- example: NAME -->` is written to out/examples/NAME.zig with
`const MODULE = @import("MODULE");` in front and run with `zig test` against the module's source file (default: tally = src/tally.zig). A block must contain a `test` block
(that is how it checks itself). Exit status 1 if any example fails to compile or its tests fail."""
import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
OUT = os.path.join(ROOT, "out", "examples")


def blocks(path):
    text = open(path, encoding="utf-8").read()
    for m in re.finditer(r"<!-- example: (\w+) -->\n```zig\n(.*?)\n```", text, re.S):
        yield m.group(1), m.group(2)


def main(files, module="tally", path=None):
    path = path or f"{ROOT}/src/tally.zig"
    os.makedirs(OUT, exist_ok=True)
    n = bad = 0
    for f in files:
        for name, code in blocks(f):
            n += 1
            src = os.path.join(OUT, name + ".zig")
            open(src, "w", encoding="utf-8").write('const std = @import("std");\nconst ' + module + ' = @import("' + module + '");\n\n' + code + "\n")
            p = subprocess.run(["zig", "test", "--dep", module, f"-Mroot={src}", f"-M{module}={path}",
                                "--cache-dir", os.path.join(ROOT, ".zig-cache")], capture_output=True, text=True, timeout=900)
            if p.returncode:
                bad += 1
                print(f"{f}: example {name} FAILED\n{p.stderr[-600:]}")
            else:
                print(f"{f}: example {name} ok")
    print(f"examples: {n} compiled and run, {bad} failed")
    return 1 if bad or n == 0 else 0


if __name__ == "__main__":
    a = sys.argv[1:]
    if a and a[0] == "--module":
        name, _, path = a[1].partition("=")
        sys.exit(main(a[2:], name, os.path.abspath(path)))
    sys.exit(main(a))
