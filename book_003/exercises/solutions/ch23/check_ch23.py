#!/usr/bin/env python3
"""check_ch23.py - re-derive the Chapter 23 solutions (run `make` in book_003/chapters/23-system-libraries-apis-and-abis first)."""
import os
import re
import shutil
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.normpath(os.path.join(HERE, "..", "..", "..", "chapters", "23-system-libraries-apis-and-abis"))
os.chdir(CH)
bad = 0
TMP = tempfile.mkdtemp(prefix="ch23-")


def check(ok, what):
    global bad
    print(("pass  " if ok else "FAIL  ") + what)
    bad += not ok


def run(*cmd, env=None, cwd=None, inp=None):
    r = subprocess.run(cmd, capture_output=True, text=True, timeout=600, env=env, cwd=cwd, input=inp)
    return r.returncode, r.stdout + r.stderr


def lib_env(libdir):
    return dict(os.environ, LD_LIBRARY_PATH=libdir)


def exports(path):
    _, o = run("nm", "-D", "--defined-only", path)
    return sorted(l.split()[2].split("@")[0] for l in o.splitlines() if l.strip())


def sol(name):
    return os.path.join(HERE, name)


# ex1: the audit
leaky = exports("zig-out/leak_nomap/libtab.so.1.1.0")
hidden = exports("zig-out/leak_map/libtab.so.1.1.0")
header = open("include/v1_1/tab.h").read()
extra = [s for s in leaky if s not in header]
check(extra == ["tab_debug_dump"], "ex1: without the version script exactly one exported symbol is missing from tab.h: tab_debug_dump")
check("tab_debug_dump" not in hidden and len(hidden) == 10, "ex1: with the version script it is hidden and the ten names of the header remain")
check(re.search(r"local:\s*\*;", open("maps/tab-1.1.map").read()) is not None, "ex1: the hiding is the `local: *;` line of maps/tab-1.1.map")

# ex2: word count
subprocess.run(["gcc", "-O1", "-Wall", "-Iinclude/v1_0", "-o", f"{TMP}/wc", sol("ex2-wordcount.c"), "-Lzig-out/v1_0", "-ltab"], check=True)
text = "the quick brown fox jumps over the lazy dog the end\nthe fox\n"
rc, out = run(f"{TMP}/wc", env=lib_env("zig-out/v1_0"), inp=text)
counts = {}
for w in text.split():
    counts[w] = counts.get(w, 0) + 1
check(rc == 0 and out.splitlines() == [f"{w} {n}" for w, n in counts.items()], "ex2: wordcount prints every word with its count, in first-seen order")
_, uniq = run("sh", "-c", "tr ' ' '\\n' | sed '/^$/d' | sort | uniq -c | awk '{print $2, $1}' | sort", inp=text.replace("\n", " "))
check(sorted(out.splitlines()) == sorted(uniq.splitlines()), "ex2: the result agrees with sort | uniq -c")

# ex3: the borrowed pointer
subprocess.run(["gcc", "-g", "-fsanitize=address", "-Iinclude/v1_0", "-o", f"{TMP}/bug", sol("ex3-borrowed.c"), "-Lzig-out/v1_0", "-ltab"], check=True)
rc, out = run(f"{TMP}/bug", env=dict(lib_env("zig-out/v1_0"), ASAN_OPTIONS="detect_leaks=0"))
check(rc != 0 and "heap-use-after-free" in out, "ex3: AddressSanitizer reports heap-use-after-free for the stale pointer")
subprocess.run(["gcc", "-g", "-fsanitize=address", "-Iinclude/v1_0", "-o", f"{TMP}/fix", sol("ex3-fixed.c"), "-Lzig-out/v1_0", "-ltab"], check=True)
rc, out = run(f"{TMP}/fix", env=dict(lib_env("zig-out/v1_0"), ASAN_OPTIONS="detect_leaks=0"))
check(rc == 0 and out.strip() == "second-value", "ex3: the fixed program prints second-value and is clean")

# ex4: the 4 x 4 table
REVS = [("v1_0", "tab_del"), ("v1_1", "tab_del"), ("v1_2", "tab_del"), ("v2_0", "tab_remove")]
REFERENCE = "stats: entries 1, bytes 8, guard 0x1111111111111111"
EXPECTED = {
    "v1_0": ["ok", "ok", "wrong", "refused"],
    "v1_1": ["ok", "ok", "wrong", "refused"],
    "v1_2": ["wrong", "wrong", "ok", "refused"],
    "v2_0": ["refused", "refused", "refused", "ok"],
}
table = {}
for built, delname in REVS:
    exe = f"{TMP}/pairs_{built}"
    subprocess.run(["gcc", "-O1", "-Iinclude/" + built, f"-DTAB_DEL={delname}", "-o", exe, sol("ex4-pairs.c"), "-Lzig-out/" + built, "-ltab"], check=True)
    row = []
    for ran, _ in REVS:
        rc, out = run(exe, env=lib_env("zig-out/" + ran))
        if rc != 0 and ("error while loading" in out or "not found" in out):
            row.append("refused")
        else:
            row.append("ok" if REFERENCE in out else "wrong")
    table[built] = row
check(table == EXPECTED, "ex4: the 4 x 4 table (built against / run with) is " + str(table))
rc, out = run("python3", "abicheck.py", "v1_0", "v1_1")
check(rc == 0 and "compatible" in out, "ex4: abicheck: 1.0 -> 1.1 compatible")
rc, out = run("python3", "abicheck.py", "v1_1", "v1_2")
check(rc == 1 and "soname is still libtab.so.1" in out, "ex4: abicheck: 1.1 -> 1.2 is a break nothing announces (exit 1)")
rc, out = run("python3", "abicheck.py", "v1_2", "v2_0")
check(rc == 0 and "announced by the soname change" in out, "ex4: abicheck: 1.2 -> 2.0 is a break announced by the soname (exit 0)")

# ex5: the mixed structure
obj = f"{TMP}/ex5.o"
subprocess.run(["zig", "build-obj", "-O", "ReleaseSmall", "-target", "x86_64-linux-gnu", sol("ex5-callconv.zig"), f"-femit-bin={obj}"], check=True, capture_output=True)
_, dis = run("./dis.sh", obj, "make_mixed")
check("lea    rax,[rdi+0x1]" in dis and "addsd  xmm0,xmm0" in dis, "ex5: the integer half is returned in rax, the double half in xmm0")
check("rdx" not in dis, "ex5: rdx is not used (the eightbytes are classified INTEGER and SSE, not INTEGER and INTEGER)")

# ex6: ctypes
_, o11 = run("python3", sol("ex6-ctypes.py"), "zig-out/v1_1/libtab.so.1")
_, o12 = run("python3", sol("ex6-ctypes.py"), "zig-out/v1_2/libtab.so.1")
check("Stats32: entries 1, bytes 8, guard intact" in o11, "ex6: 32-bit fields against 1.1: correct")
check("Stats64: entries 34359738369, bytes 0, guard intact" in o11, "ex6: 64-bit fields against 1.1: misread (the two 32-bit counters are read as one number), nothing corrupted")
check("Stats32: entries 1, bytes 0, guard 0x8" in o12, "ex6: 32-bit fields against 1.2: wrong bytes AND the guard is overwritten")
check("Stats64: entries 1, bytes 8, guard intact" in o12, "ex6: 64-bit fields against 1.2: correct")

# challenge: release 1.3 (the patch is applied to a COPY of src/tab.zig)
c13 = f"{TMP}/c13"
os.makedirs(c13)
shutil.copy("src/tab.zig", f"{c13}/tab.zig")
rc, out = run("patch", "-s", f"{c13}/tab.zig", sol("challenge-1.3.patch"))
check(rc == 0, "challenge: the patch applies to src/tab.zig")
open(f"{c13}/opts.zig", "w").write("pub const rev: u32 = 13;\npub const leak: bool = false;\n")
rc, out = run("zig", "build-lib", "-dynamic", "-OReleaseSmall", "-lc", "-fsoname=libtab.so.1", "--version-script", sol("challenge/tab-1.3.map"),
              "--dep", "options", f"-Mroot={c13}/tab.zig", f"-Moptions={c13}/opts.zig", "--name", "tab", f"-femit-bin={c13}/libtab.so.1.3.0")
check(rc == 0 and os.path.exists(f"{c13}/libtab.so.1.3.0"), "challenge: libtab 1.3 builds")
os.symlink("libtab.so.1.3.0", f"{c13}/libtab.so.1")
os.symlink("libtab.so.1.3.0", f"{c13}/libtab.so")
rc, out = run("python3", "abicheck.py", "v1_1", f"{c13}:{sol('challenge/include')}")
check(rc == 0 and "added: tab_clear (TAB_1.3)" in out and "verdict: compatible" in out, "challenge: abicheck says 1.1 -> 1.3 is compatible and lists tab_clear")
rc, out = run("out/demo", env=lib_env(c13))
check(rc == 0 and out.startswith("libtab 1.3.0"), "challenge: the 1.0 program out/demo runs against 1.3")
subprocess.run(["gcc", "-O1", "-I" + sol("challenge/include"), "-o", f"{TMP}/c13demo", sol("challenge-consumer.c"), f"-L{c13}", "-ltab"], check=True)
rc, out = run(f"{TMP}/c13demo", env=lib_env(c13))
check(rc == 0 and out.splitlines() == ["libtab 1.3.0: 2 entries", "after tab_clear: 0 entries", "after one more put: 1 entries"], "challenge: tab_clear empties the table and the table keeps working")
rc, out = run(f"{TMP}/c13demo", env=lib_env("zig-out/v1_1"))
check(rc != 0 and "version `TAB_1.3' not found" in out, "challenge: against 1.1 the loader refuses the new program and names TAB_1.3")

# documentation exercise: what `} TAB_1.0;` becomes
_, v = run("readelf", "-V", "zig-out/v1_1/libtab.so.1.1.0")
defs = v[v.index("Version definition"):v.index("Version needs")]
check(re.search(r"Cnt: 1\s+Name: TAB_1.1", defs) and "Parent" not in defs, "doc: Zig's linker (lld) writes no parent entry for TAB_1.1 (Cnt: 1)")
opts = f"{TMP}/opts11.zig"
open(opts, "w").write("pub const rev: u32 = 11;\npub const leak: bool = false;\n")
rc, _ = run("zig", "build-obj", "-OReleaseSmall", "-fPIC", "-lc", "--dep", "options", "-Mroot=src/tab.zig", f"-Moptions={opts}", f"-femit-bin={TMP}/tab11.o")
rc2, _ = run("ld", "-shared", "-o", f"{TMP}/libtab_gnu.so.1.1.0", "-soname", "libtab.so.1", "--version-script", "maps/tab-1.1.map", f"{TMP}/tab11.o")
_, g = run("readelf", "-V", f"{TMP}/libtab_gnu.so.1.1.0")
gdefs = g[g.index("Version definition"):].split("Version needs")[0]
check(rc == 0 and rc2 == 0 and re.search(r"Cnt: 2\s+Name: TAB_1.1", gdefs) and "Parent 1: TAB_1.0" in gdefs, "doc: GNU ld writes `Cnt: 2` and `Parent 1: TAB_1.0` for TAB_1.1: the dependency is the node's parent")
for f in ("ex1-answer.md", "ex4-answer.md", "ex5-answer.md", "ex6-answer.md", "challenge-notes.md", "doc-answers.md"):
    check(os.path.exists(sol(f)), "exists: " + f)

shutil.rmtree(TMP, ignore_errors=True)
print("FAILED" if bad else "all pass")
sys.exit(1 if bad else 0)
