#!/usr/bin/env python3
"""Print NAME VALUE for constants (macros or enum members) from the system headers (Ubuntu libc6-dev, linux-libc-dev).
usage: hdrconst.py [-x|-o] HEADER.h... NAME...     -x hexadecimal, -o octal (default decimal)"""
import os, subprocess, sys, tempfile
args = sys.argv[1:]
fmt = "%lld"
if args and args[0] in ("-x", "-o"):
    fmt = {"-x": "%#llx", "-o": "%#llo"}[args.pop(0)]
inc = [a for a in args if a.endswith(".h")]
names = [a for a in args if a not in inc]
src = "#define _GNU_SOURCE\n" + "".join(f"#include <{i}>\n" for i in inc) + "#include <stdio.h>\nint main(void){\n"
src += "".join(f'printf("{n} {fmt}\\n", (long long){n});\n' for n in names) + "return 0;}\n"
with tempfile.TemporaryDirectory() as d:
    c, exe = os.path.join(d, "c.c"), os.path.join(d, "c")
    open(c, "w").write(src)
    subprocess.run(["gcc", "-w", "-o", exe, c], check=True)
    sys.stdout.write(subprocess.run([exe], capture_output=True, text=True, check=True).stdout)
