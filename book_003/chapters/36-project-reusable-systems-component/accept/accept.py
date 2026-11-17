#!/usr/bin/env python3
"""accept.py - the acceptance test of Project 6.  It builds the C driver against ANY library that has the interface of ztimer.h,
runs it on fixed and random command scripts, and compares every output line with the model of the specification (model.py).
It also checks the library's ABI: the exported symbol list, the soname and version, the layout of the handle.

    python3 accept.py --lib DIR_WITH_LIBZTIMER --include DIR_WITH_ZTIMER_H [--static|--shared] [--quiet]

DIR has libztimer.a and libztimer.so.  The reference library is lib/zig-out; a control library is built with -Dfault=NAME."""
import argparse, os, random, re, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from model import Model

ap = argparse.ArgumentParser()
ap.add_argument("--lib", required=True)
ap.add_argument("--include", required=True)
ap.add_argument("--static", action="store_true")
ap.add_argument("--quiet", action="store_true")
args = ap.parse_args()
results = []


def check(name, ok, detail=""):
    results.append(ok)
    if not args.quiet or not ok:
        print(("pass  " if ok else "FAIL  ") + name + ("" if ok else "   " + detail))


def sh(cmd, **kw):
    return subprocess.run(cmd, capture_output=True, text=True, **kw)


tmp = tempfile.mkdtemp(prefix="ztimer_accept_")
driver = os.path.join(tmp, "driver")
libdir = os.path.abspath(args.lib)
if args.static:
    cc = ["gcc", "-O1", "-Wall", "-Werror", "-I", args.include, os.path.join(HERE, "driver.c"), os.path.join(libdir, "libztimer.a"), "-o", driver]
else:
    cc = ["gcc", "-O1", "-Wall", "-Werror", "-I", args.include, os.path.join(HERE, "driver.c"), "-L", libdir, "-lztimer", f"-Wl,-rpath,{libdir}", "-o", driver]
p = sh(cc)
check("the driver compiles and links against the header and the library", p.returncode == 0, p.stderr[-300:])
if p.returncode != 0:
    print("FAILED")
    sys.exit(1)


def feed(script):
    p = sh([driver], input="\n".join(script) + "\n", timeout=60)
    return p.stdout.rstrip("\n").split("\n"), p.returncode


def compare(name, script):
    out, rc = feed(script)
    m = Model()
    want = [m.run(l) for l in script]
    for i, (a, b) in enumerate(zip(out, want)):
        if a != b:
            check(name, False, f"line {i + 1}: after {script[i]!r} the library said {a!r}, the model says {b!r}")
            return
    check(name, rc == 0 and len(out) == len(want), f"{len(out)} lines of output, expected {len(want)}, status {rc}")


compare("order: earliest first", ["init 8", "add 30 1", "add 10 2", "add 20 3", "drain 100", "count"])
compare("order: equal deadlines come out in the order they were added", ["init 8", "add 10 1", "add 10 2", "add 10 3", "add 10 4", "drain 10"])
compare("a timer that is not due stays", ["init 2", "add 50 1", "pop 49", "next", "pop 50", "next"])
compare("a full set refuses; cancelling makes room", ["init 2", "add 1 1", "add 2 2", "add 3 3", "cancel 0", "add 3 3", "count"])
compare("a stale handle is refused, also when the slot was reused", ["init 1", "add 1 1", "cancel 0", "cancel 0", "add 2 2", "cancel 0", "cancel 1", "add 3 3", "pop 9", "cancel 2"])
compare("capacity 1 over and over", ["init 1"] + ["add 5 7", "pop 5"] * 50 + ["count"])
compare("the handle may be left out of add", ["init 2", "addn 5 1", "add 6 2", "addn 7 3", "cancel 0", "addn 7 3", "drain 9"])
compare("an empty set", ["init 4", "next", "pop 0", "drain 0", "count"])
for seed in range(1, 41):
    rnd = random.Random(seed)
    script = [f"init {rnd.choice([1, 2, 3, 5, 8, 20])}"]
    added = 0
    for _ in range(400):
        k = rnd.random()
        if k < 0.40:
            script.append(f"add {rnd.randrange(0, 30)} {rnd.randrange(1, 1000)}")
            added += 1
        elif k < 0.45:
            script.append(f"addn {rnd.randrange(0, 30)} {rnd.randrange(1, 1000)}")
        elif k < 0.62 and added:
            script.append(f"cancel {rnd.randrange(added)}")        # may already be gone: the model knows
        elif k < 0.8:
            script.append(f"pop {rnd.randrange(0, 30)}")
        elif k < 0.9:
            script.append(f"drain {rnd.randrange(0, 30)}")
        else:
            script.append(rnd.choice(["next", "count"]))
    # a handle number refers to a *successful* add: keep the commands valid by replaying and dropping impossible cancels
    m = Model()
    good = []
    for l in script:
        if l.startswith("cancel") and int(l.split()[1]) >= len(m.handles):
            continue
        m.run(l)
        good.append(l)
    compare(f"random script, seed {seed}", good)


# the ABI
so = os.path.join(libdir, "libztimer.so")
if os.path.exists(so) and not args.static:
    syms = sorted(l.split()[-1].split("@")[0] for l in sh(["nm", "-D", "--defined-only", so]).stdout.strip().split("\n") if l)
    want = open(os.path.join(HERE, "..", "lib", "ztimer.symbols")).read().split()
    check("the shared library exports exactly the symbols of ztimer.symbols", syms == want, f"exported {syms}, listed {want}")
    d = sh(["readelf", "-d", so]).stdout
    check("the soname is libztimer.so.1", "Library soname: [libztimer.so.1]" in d, d[:200])
    v = sh(["readelf", "-V", so]).stdout
    check("the symbols carry the version ZTIMER_1.0", "ZTIMER_1.0" in v, v[:200])
else:
    print("skip  ABI checks (no shared library given, or --static)")
c = os.path.join(tmp, "layout.c")
open(c, "w").write('#include <stddef.h>\n#include "ztimer.h"\n'
                   '_Static_assert(sizeof(ztimer_handle) == 8, "handle size");\n'
                   '_Static_assert(_Alignof(ztimer_handle) == 4, "handle alignment");\n'
                   '_Static_assert(offsetof(ztimer_handle, index) == 0 && offsetof(ztimer_handle, generation) == 4, "handle layout");\n'
                   '_Static_assert(ZTIMER_ERR_FULL == -1 && ZTIMER_ERR_ARG == -2 && ZTIMER_ERR_STALE == -3 && ZTIMER_ERR_EMPTY == -4, "codes");\n'
                   'int main(void) { return 0; }\n')
p = sh(["gcc", "-I", args.include, "-c", c, "-o", os.path.join(tmp, "layout.o")])
check("the header's layout and codes are those of ABI 1 (static assertions)", p.returncode == 0, p.stderr[-300:])

failed = results.count(False)
print(f"{len(results) - failed} of {len(results)} checks pass")
print("FAILED" if failed else "ACCEPTED")
sys.exit(1 if failed else 0)
