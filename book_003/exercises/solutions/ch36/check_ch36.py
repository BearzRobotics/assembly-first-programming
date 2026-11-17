#!/usr/bin/env python3
"""check_ch36.py - re-derives every answer of Chapter 36 (Project 6, a reusable systems component: ztimer).

Run from anywhere:  python3 -I book_003/exercises/solutions/ch36/check_ch36.py   (the chapter must be built: `make -C book_003/chapters/36-*`)
Every ```values block of an answer file is compared with what this script measures."""
import glob, os, re, shutil, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.abspath(glob.glob(os.path.join(HERE, "..", "..", "..", "chapters", "36-*"))[0])
LIB = os.path.join(CH, "lib", "zig-out")
bad = 0


def ok(cond, what):
    global bad
    print(("pass  " if cond else "FAIL  ") + what)
    if not cond:
        bad += 1


def values(name):
    t = open(os.path.join(HERE, name), encoding="utf-8").read()
    m = re.search(r"```values\n(.*?)```", t, re.S)
    return dict(l.split(" = ", 1) for l in m.group(1).strip().split("\n"))


def sh(cmd, **kw):
    return subprocess.run(cmd, capture_output=True, text=True, timeout=kw.pop("timeout", 300), **kw)


def accept(lib, include, *flags):
    p = sh([sys.executable, "-I", os.path.join(CH, "accept", "accept.py"), "--lib", lib, "--include", include, "--quiet", *flags])
    return p.returncode == 0, p.stdout


# --- the acceptance test: the reference library (shared and static), and each control library
good, out = accept(os.path.join(LIB, "lib"), os.path.join(LIB, "include"))
ok(good and "53 of 53" in out, f"the reference library is accepted, linked dynamically ({out.strip().splitlines()[-2]})")
good, out = accept(os.path.join(LIB, "lib"), os.path.join(LIB, "include"), "--static")
ok(good, "the reference library is accepted, linked statically")
for fault, needle in (("no_generation", "stale handle"), ("unstable_ties", "equal deadlines"), ("leak_on_cancel", "full set refuses"),
                      ("abi_break", "exports exactly the symbols"), ("require_out", "handle may be left out")):
    p = os.path.join(CH, "out", "faulty", fault)
    good, out = accept(os.path.join(p, "lib"), os.path.join(p, "include"))
    ok(not good and needle in out, f"control library {fault}: rejected (a failing check mentions {needle!r})")

# --- exercise 1
v = values("ex1-answer.md")
a = sh([os.path.join(CH, "out", "use_static")]).stdout
b = sh([os.path.join(CH, "out", "use_shared")]).stdout
ok(a == b and a.startswith("library ABI 1.0"), "ex1: the static and the shared program print the same")
d = sh(["readelf", "-d", os.path.join(CH, "out", "use_shared")]).stdout
ok(f"Shared library: [{v['shared_needed']}]" in d and f"[{v['runpath']}]" in d, "ex1: the shared program needs libztimer.so.1 and has the RUNPATH")
ok("ztimer" not in sh(["readelf", "-d", os.path.join(CH, "out", "use_static")]).stdout, "ex1: the static program does not mention the library")
z = sh([os.path.join(CH, "consumers", "zig", "zig-out", "bin", "use_zig")]).stdout
ok("cancel it again: error.Stale" in z and "retry-1 retry-2" in z, "ex1: the Zig program (a module dependency) runs")

# --- exercise 2
v = values("ex2-answer.md")
so = os.path.join(LIB, "lib", "libztimer.so")
syms = [l.split()[-1] for l in sh(["nm", "-D", "--defined-only", so]).stdout.strip().split("\n")]
ok(len(syms) == int(v["exported_count"]) and all(s.endswith("@@" + v["symbol_version"]) for s in syms), "ex2: nine symbols, all at ZTIMER_1.0")
ok(f"Library soname: [{v['soname']}]" in sh(["readelf", "-d", so]).stdout, "ex2: the soname is libztimer.so.1")
leak = sh(["nm", "-D", "--defined-only", os.path.join(CH, "out", "faulty", "abi_break", "lib", "libztimer.so")]).stdout
ok(v["leaked_symbol_in_abi_break"] in leak, "ex2: abi_break exports one more symbol")

# --- exercise 3 and 4: small C programs against the library
tmp = tempfile.mkdtemp(prefix="ch36_")
for n in ("ex3", "ex4"):
    p = sh(["gcc", "-I", os.path.join(LIB, "include"), os.path.join(HERE, n + ".c"), os.path.join(LIB, "lib", "libztimer.a"), "-o", os.path.join(tmp, n)])
    ok(p.returncode == 0, f"{n}.c compiles")
out3 = sh([os.path.join(tmp, "ex3")]).stdout
v = values("ex3-answer.md")
want = f"h1 = {v['h1']}\ncancel h1: ok\nh2 = {v['h2']}\ncancel h1 again: {v['cancel_h1_again']}\ncancel h2: {v['cancel_h2']}\n"
ok(out3 == want, "ex3: the stale handle is refused, the new timer is not cancelled by it")
v = values("ex4-answer.md")
out4 = sh([os.path.join(tmp, "ex4")], timeout=10).stdout
got = {int(m.group(1)): int(m.group(2)) for m in re.finditer(r"capacity (\d+): (\d+) bytes", out4)}
ok(got == {1: int(v["cap_1"]), 8: int(v["cap_8"]), 9: int(v["cap_9"]), 1000: int(v["cap_1000"])}, f"ex4: the memory sizes ({got})")
ok(got[9] - got[8] == int(v["per_timer"]) and got[1] - int(v["per_timer"]) == int(v["header"]), "ex4: 44 bytes per timer, a 48-byte header")

# --- exercise 5: the layout assertions
v = values("ex5-answer.md")
hdr = open(os.path.join(LIB, "include", "ztimer.h")).read()
layout = ('#include <stddef.h>\n#include "ztimer.h"\n_Static_assert(sizeof(ztimer_handle) == 8, "handle size");\n'
          '_Static_assert(offsetof(ztimer_handle, index) == 0 && offsetof(ztimer_handle, generation) == 4, "handle layout");\n'
          '_Static_assert(ZTIMER_ERR_FULL == -1 && ZTIMER_ERR_ARG == -2 && ZTIMER_ERR_STALE == -3 && ZTIMER_ERR_EMPTY == -4, "codes");\nint main(void) { return 0; }\n')


def compiles(header_text):
    d = tempfile.mkdtemp(dir=tmp)
    open(os.path.join(d, "ztimer.h"), "w").write(header_text)
    open(os.path.join(d, "layout.c"), "w").write(layout)
    return sh(["gcc", "-I", d, "-c", os.path.join(d, "layout.c"), "-o", os.path.join(d, "l.o")]).returncode == 0


ok(compiles(hdr) == (v["unchanged_header_compiles"] == "yes"), "ex5: the real header passes the layout assertions")
ok(compiles(hdr.replace("    uint32_t generation;\n", "    uint32_t generation;\n    uint32_t extra;\n")) == (v["handle_with_extra_field_compiles"] == "yes"), "ex5: a handle with an extra field does not")
ok(compiles(hdr.replace("ZTIMER_ERR_STALE = -3", "ZTIMER_ERR_STALE = -5")) == (v["changed_code_compiles"] == "yes"), "ex5: a changed error code does not")

# --- challenge: ztimer_reschedule
v = values("challenge-answer.md")
d = os.path.join(tmp, "chal")
os.makedirs(os.path.join(d, "lib"))
os.makedirs(os.path.join(d, "accept"))
for f in ("src", "include", "build.zig", "build.zig.zon", "ztimer.map", "ztimer.symbols"):
    s = os.path.join(CH, "lib", f)
    (shutil.copytree if os.path.isdir(s) else shutil.copy)(s, os.path.join(d, "lib", f))
for f in ("driver.c", "model.py", "accept.py"):
    shutil.copy(os.path.join(CH, "accept", f), os.path.join(d, "accept"))
p = sh(["patch", "-p0", "-s", "-i", os.path.join(HERE, "challenge.patch")], cwd=d)
ok(p.returncode == 0, "challenge: the patch applies")
p = sh(["zig", "build"], cwd=os.path.join(d, "lib"), timeout=900)
ok(p.returncode == 0, "challenge: the patched library builds")
if p.returncode == 0:
    r = sh([sys.executable, "-I", os.path.join(d, "accept", "accept.py"), "--lib", os.path.join(d, "lib", "zig-out", "lib"), "--include", os.path.join(d, "lib", "zig-out", "include"), "--quiet"])
    ok(r.returncode == 0 and f"{v['checks']} of {v['checks']}" in r.stdout, f"challenge: the patched library is accepted ({r.stdout.strip().splitlines()[-2]})")
    nm = sh(["nm", "-D", "--defined-only", os.path.join(d, "lib", "zig-out", "lib", "libztimer.so")]).stdout
    ok(f"ztimer_reschedule@@{v['reschedule_version']}" in nm and nm.count("@@ZTIMER_1.0") == 9, "challenge: ztimer_reschedule is at ZTIMER_1.1, the other nine at ZTIMER_1.0")
    ok(os.path.exists(os.path.join(d, "lib", "zig-out", "lib", v["shared_file"])), "challenge: the shared library file is libztimer.so.1.1.0, the soname is still libztimer.so.1")
    env = dict(os.environ, LD_LIBRARY_PATH=os.path.join(d, "lib", "zig-out", "lib"))
    old = subprocess.run([os.path.join(CH, "out", "use_shared")], capture_output=True, text=True, env=env)
    ok(old.returncode == 0 and old.stdout.startswith("library ABI " + v["abi_version"]) and old.stdout.split("\n", 1)[1] == a.split("\n", 1)[1],
       "challenge: the program built against 1.0 runs unchanged against the 1.1 library (it reports ABI 1.1)")

# --- documentation exercise: the fingerprint
v = values("doc-answer.md")


def ask(name, fingerprint):
    d = tempfile.mkdtemp(dir=tmp)
    shutil.copytree(os.path.join(CH, "lib", "src"), os.path.join(d, "src"))
    shutil.copytree(os.path.join(CH, "lib", "include"), os.path.join(d, "include"))
    for f in ("build.zig", "ztimer.map"):
        shutil.copy(os.path.join(CH, "lib", f), d)
    z = open(os.path.join(CH, "lib", "build.zig.zon")).read()
    z = re.sub(r"\.name = \.\w+", f".name = .{name}", z)
    z = re.sub(r"\.fingerprint = 0x[0-9a-f]+", f".fingerprint = {fingerprint}", z)
    open(os.path.join(d, "build.zig.zon"), "w").write(z)
    return sh(["zig", "build"], cwd=d)


import zlib
committed = re.search(r"\.fingerprint = (0x[0-9a-f]+)", open(os.path.join(CH, "lib", "build.zig.zon")).read()).group(1)
crc = zlib.crc32(b"ztimer")
ok(int(committed, 16) >> 32 == crc, f"doc: the upper 32 bits of the committed fingerprint are the CRC-32 of the name ({crc:#010x})")
r1, r2 = ask("ztimer", "0x0"), ask("ztimer", "0x0")
m1 = re.search(r"use this value: (0x[0-9a-f]+)", r1.stderr)
m2 = re.search(r"use this value: (0x[0-9a-f]+)", r2.stderr)
ok(v["error_text"] in r1.stderr and m1 and int(m1.group(1), 16) >> 32 == crc, "doc: 0x0 is refused; the suggestion's upper half is the CRC-32 of the name")
ok(m1 and m2 and m1.group(1) != m2.group(1) and int(m1.group(1), 16) >> 32 == int(m2.group(1), 16) >> 32, "doc: two suggestions differ in the random lower half only")
ok(ask("ztimer", committed).returncode == 0, "doc: the committed fingerprint is accepted for its name")
ok("invalid fingerprint" in ask("ztimerx", committed).stderr, "doc: and refused for another name")
src = os.path.expanduser("~/.zvm/0.17.1/lib/compiler/Maker/Package.zig")
tpl = os.path.expanduser("~/.zvm/0.17.1/lib/init/build.zig.zon")
if os.path.exists(src) and os.path.exists(tpl):
    ok("Crc32.hash(name) == n.checksum" in open(src).read(), "doc: the toolchain's source checks the CRC-32 of the name")
    t = open(tpl).read()
    ok("*never changes*" in t and "security and trust implications" in t, "doc: the zig init template says what the exercise quotes")
else:
    print("skip  doc: the zig installation is not at ~/.zvm/0.17.1")

shutil.rmtree(tmp, ignore_errors=True)
print("FAILED" if bad else "pass")
sys.exit(1 if bad else 0)
