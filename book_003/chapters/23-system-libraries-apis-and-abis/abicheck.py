#!/usr/bin/env python3
"""abicheck.py OLD NEW - compare two revisions of libtab.  A revision is a name such as v1_1 (library in zig-out/v1_1, header in include/v1_1)
or LIBDIR:INCDIR (any directory holding libtab.so.M.m.p, and any directory holding tab.h).

What it compares (section 23.10):  the soname; the exported symbols with their version nodes; the layout of the public structures as
each header describes it (compiled with gcc and printed by consumer/abi_layout.c).
Verdict:  compatible (exit 0), a break the soname announces (exit 0), a break nothing announces (exit 1)."""
import glob
import os
import re
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))


def run(*cmd):
    p = subprocess.run(cmd, capture_output=True, text=True, timeout=120)
    if p.returncode != 0:
        sys.exit(f"{' '.join(cmd)}: {p.stderr.strip()}")
    return p.stdout


def describe(rev):
    libdir, incdir = rev.split(":") if ":" in rev else (os.path.join(HERE, "zig-out", rev), os.path.join(HERE, "include", rev))
    libs = glob.glob(os.path.join(libdir, "libtab.so.*.*.*"))
    if len(libs) != 1:
        sys.exit(f"no library in {libdir} (run make)")
    soname = re.search(r"\(SONAME\)\s+Library soname: \[(.+?)\]", run("readelf", "-d", libs[0])).group(1)
    syms = {}
    for line in run("nm", "-D", "--defined-only", "--with-symbol-versions", libs[0]).splitlines():
        m = re.match(r"\S+ [TtDdBbRrWwVv] (\S+?)@@?(\S+)$", line)
        if m:
            syms[m.group(1)] = m.group(2)
    inc = incdir
    flags = ["-DWITH_MAX"] if "max_entries" in open(os.path.join(inc, "tab.h")).read() else []
    with tempfile.TemporaryDirectory() as d:
        exe = os.path.join(d, "layout")
        run("gcc", "-I" + inc, *flags, "-o", exe, os.path.join(HERE, "consumer", "abi_layout.c"))
        layout = dict(l.rsplit(" ", 1) for l in run(exe).splitlines())
    return soname, syms, layout


old_rev, new_rev = sys.argv[1:3]
so_old, sy_old, la_old = describe(old_rev)
so_new, sy_new, la_new = describe(new_rev)
breaks = []
for name in sorted(sy_old):
    if name not in sy_new:
        breaks.append(f"symbol removed: {name}")
    elif sy_old[name] != sy_new[name]:
        breaks.append(f"symbol {name} moved from version {sy_old[name]} to {sy_new[name]}")
EXTENSIBLE = {"tab_options"}      # a structure that starts with `size`: the library reads only as much as the caller says it knows
for key in sorted(la_old):
    if key not in la_new:
        breaks.append(f"layout item gone: {key}")
    elif la_old[key] != la_new[key]:
        if key.endswith(".size") and key[:-5] in EXTENSIBLE and int(la_new[key]) > int(la_old[key]):
            continue                                                  # it grew at the end: that is what the size field is for
        breaks.append(f"layout changed: {key} {la_old[key]} -> {la_new[key]}")
added = sorted(set(sy_new) - set(sy_old))
print(f"{old_rev} ({so_old}) -> {new_rev} ({so_new})")
for b in breaks:
    print("  BREAK:", b)
for a in added:
    print(f"  added: {a} ({sy_new[a]})")
for key in sorted(set(la_new) - set(la_old)):
    print(f"  added layout item: {key} {la_new[key]}")
if not breaks:
    print("  verdict: compatible" + (" (new symbols: bump the minor version)" if added else ""))
elif so_old != so_new:
    print(f"  verdict: incompatible, announced by the soname change {so_old} -> {so_new}")
else:
    print(f"  verdict: INCOMPATIBLE and the soname is still {so_new}: nothing warns the consumers")
    sys.exit(1)
