#!/usr/bin/env python3
"""check_ch09.py - re-derive the Chapter 9 solutions (run `make` in book_003/chapters/09-dynamic-linking-and-runtime first)."""
import os
import re
import shutil
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.join(HERE, "..", "..", "..", "chapters", "09-dynamic-linking-and-runtime")
os.chdir(CH)
bad = 0


def check(ok, what):
    global bad
    print(("pass  " if ok else "FAIL  ") + what)
    bad += not ok


def run(*cmd, env=None, cwd=None):
    r = subprocess.run(cmd, capture_output=True, text=True, timeout=600, env=env, cwd=cwd)
    return r.returncode, r.stdout + r.stderr


def envp(**kw):
    return dict(os.environ, **kw)


# ex1
_, lib = run("readelf", "-d", "zig-out/v1/libgreet.so.1.0.0")
_, host = run("readelf", "-d", "zig-out/bin/host")
check("NEEDED" not in lib and "SONAME" in lib and "libgreet.so.1" in lib and "INIT_ARRAY" in lib and "FINI_ARRAY" in lib, "ex1: libgreet has a SONAME, init and fini arrays and no NEEDED")
check("[libgreet.so.1]" in host and "$ORIGIN/../v1" in host and "(FLAGS)" not in host, "ex1: host needs libgreet.so.1, has a RUNPATH and no FLAGS entry")
_, nm = run("nm", "-D", "zig-out/v1/libgreet.so.1.0.0")
check(not re.search(r"^\s+U ", nm, re.M), "ex1: the library has no undefined symbol")

# ex2
_, rel = run("readelf", "-rW", "zig-out/bin/host")
got = [(l.split()[2], l.split()[4]) for l in rel.splitlines() if re.search(r"greet|getpid", l) and "R_X86_64" in l]
check(sorted(got) == sorted([("R_X86_64_GLOB_DAT", "greet_calls"), ("R_X86_64_JUMP_SLOT", "getpid@GLIBC_2.2.5"), ("R_X86_64_JUMP_SLOT", "greet"), ("R_X86_64_JUMP_SLOT", "greet_version")]),
      "ex2: GLOB_DAT for the variable, JUMP_SLOT for the functions")

# ex3
_, lazy = run("./zig-out/bin/gotwalk", "__errno_location", "greet", "greet_version")
blocks = lazy.split("after")
check(blocks[0].count("not resolved yet") == 3, "ex3: three stubs at the start")
check("greet_version  slot -> resolved" in blocks[1] and "greet          slot -> inside" in blocks[1].split("calling greet():")[0], "ex3: only greet_version is resolved after the first call")
check(lazy.rstrip().split("after the second call:")[1].count("resolved, in libgreet") == 2 and "__errno_location slot -> inside" in lazy.rstrip().split("after the second call:")[1], "ex3: greet too after the second call, __errno_location never")
_, eager = run("./zig-out/bin/gotwalk", "__errno_location", "greet", "greet_version", env=envp(LD_BIND_NOW="1"))
check(eager.split("calling")[0].count("resolved,") == 3, "ex3: with LD_BIND_NOW=1 all three are resolved at the start of main")
_, ls = run("readelf", "-d", "/usr/bin/ls")
check("BIND_NOW" in ls, "ex3: /usr/bin/ls carries FLAGS BIND_NOW")

# ex4
if shutil.which("patchelf"):
    with tempfile.TemporaryDirectory() as t:
        for d in ("bin", "v1", "lie"):
            os.mkdir(os.path.join(t, d))
        shutil.copy("zig-out/bin/host", os.path.join(t, "bin/host"))
        shutil.copy("zig-out/v1/libgreet.so.1.0.0", os.path.join(t, "v1/libgreet.so.1"))
        shutil.copy("zig-out/v2/libgreet.so.2.0.0", os.path.join(t, "lie/libgreet.so.1"))
        h = os.path.join(t, "bin/host")
        _, out = run(h, env=envp(LD_LIBRARY_PATH=os.path.join(t, "lie")))
        check("interface version is 2" in out and "flags 0xaaaaaaaa" in out, "ex4: with RUNPATH, LD_LIBRARY_PATH wins (the interface-2 library is loaded)")
        _, dbg = run(h, env=envp(LD_LIBRARY_PATH=os.path.join(t, "lie"), LD_DEBUG="libs"))
        first = [l for l in dbg.splitlines() if "trying file=" in l and "libgreet" in l]
        check(first and "/lie/libgreet.so.1" in first[0], "ex4: LD_DEBUG=libs: the first file tried is in the LD_LIBRARY_PATH directory")
        run("patchelf", "--force-rpath", "--set-rpath", "$ORIGIN/../v1", h)
        _, d = run("readelf", "-d", h)
        check("(RPATH)" in d and "(RUNPATH)" not in d, "ex4: patchelf turned the RUNPATH into an RPATH")
        _, out = run(h, env=envp(LD_LIBRARY_PATH=os.path.join(t, "lie")))
        check("interface version is 1" in out and "flags" not in out, "ex4: with RPATH, the program's own directory wins over LD_LIBRARY_PATH")
else:
    print("skip  ex4: patchelf is not installed")

# ex5
with tempfile.TemporaryDirectory() as t:
    so = os.path.join(t, "libcount.so")
    rc, msg = run("zig", "build-lib", "-dynamic", "-lc", "-femit-bin=" + so, os.path.join(HERE, "ex5-count.zig"), cwd=t)
    check(rc == 0, "ex5: libcount.so builds")
    if rc == 0:
        _, out = run("./zig-out/bin/host", env=envp(LD_PRELOAD=so))
        check("count: greet() was called 1 time(s)" in out, "ex5: host goes through the counter once")
        _, out = run("./zig-out/bin/loadhost", "zig-out/v2/libgreet.so.2", env=envp(LD_PRELOAD=so))
        check("count: greet() was called 0 time(s)" in out and "hello, dlopen" in out, "ex5: loadhost is not counted: dlsym on a handle searches that library, not the global scope")

# challenge
with tempfile.TemporaryDirectory() as t:
    exe = os.path.join(t, "deps")
    rc, msg = run("zig", "build-exe", os.path.join(HERE, "challenge-deps.zig"), "-femit-bin=" + exe, cwd=t)
    check(rc == 0, "challenge: deps builds")
    if rc == 0:
        for prog in ("zig-out/bin/host", "out/moved/bin/host", "/usr/bin/ls"):
            _, mine = run(exe, prog)
            _, ldd = run("ldd", prog)
            want = {}
            for l in ldd.splitlines():
                m = re.match(r"\s*(\S+) => (\S+) \(", l)
                if m:
                    want[m.group(1)] = os.path.realpath(m.group(2))
                m2 = re.match(r"\s*(/\S+) \(0x", l)
                if m2:
                    want[os.path.basename(m2.group(1))] = os.path.realpath(m2.group(1))
                m3 = re.match(r"\s*(\S+) => not found", l)
                if m3:
                    want[m3.group(1)] = "not found"
            have = {}
            for l in mine.splitlines():
                m = re.match(r"(\S+) => (.*)", l)
                if m:
                    have[m.group(1)] = os.path.realpath(m.group(2)) if m.group(2) != "not found" else "not found"
            # ldd prints the whole dependency tree, deps only the direct dependencies: every direct dependency must agree
            check(bool(have) and all(want.get(k) == v for k, v in have.items()), f"challenge: deps agrees with ldd on {prog} ({len(have)} direct libraries)")

# doc
_, helptext = run("env", "LD_DEBUG=help", "./zig-out/bin/host")
check(all(w in helptext for w in ("libs", "bindings", "statistics")), "doc: LD_DEBUG=help lists libs, bindings and statistics")
with tempfile.TemporaryDirectory() as t:
    exe = os.path.join(t, "gotwalk_now")
    lib = os.path.abspath("zig-out/v1/libgreet.so.1.0.0")
    rc, msg = run("zig", "build-exe", os.path.abspath("src/gotwalk.zig"), "-lc", lib, "-z", "now", "-rpath", os.path.abspath("zig-out/v1"), "-femit-bin=" + exe, cwd=t)
    check(rc == 0, "doc: gotwalk links with -z now")
    if rc == 0:
        _, out = run(exe, "greet", "greet_version", "getpid")
        _, d = run("readelf", "-d", exe)
        check(out.split("calling")[0].count("resolved,") == 3 and "BIND_NOW" in d, "doc: linked with -z now, every slot is resolved at the start of main and FLAGS has BIND_NOW")

print("ch09: %d failed" % bad if bad else "ch09: all checks passed")
sys.exit(1 if bad else 0)
