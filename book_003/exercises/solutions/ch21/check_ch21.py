#!/usr/bin/env python3
"""check_ch21.py - re-derive every answer of the Chapter 21 exercises (solutions are in this directory).
Needs the chapter built (`make -C book_003/chapters/21-command-line-utilities`), strace, and GNU coreutils; builds the exercise
variants of zu in temporary copies of the chapter (a few minutes: Zig compiles each one)."""
import os, re, shutil, signal, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
CH = os.path.normpath(os.path.join(HERE, "..", "..", "..", "chapters", "21-command-line-utilities"))
ZU = os.path.join(CH, "zig-out", "bin", "zu")
sys.path.insert(0, CH)
import difftest  # fixtures()

fails = 0


def check(ok, what):
    global fails
    print(("pass  " if ok else "FAIL  ") + what)
    if not ok:
        fails += 1


def run(cmd, cwd, stdin=b"", env=None):
    e = {"LC_ALL": "C", "PATH": os.environ["PATH"]}
    e.update(env or {})
    p = subprocess.run(cmd, input=stdin, capture_output=True, cwd=cwd, env=e, timeout=120)
    return p.stdout, p.returncode, p.stderr


def build_variant(replace):
    d = tempfile.mkdtemp(prefix="ch21var.")
    shutil.copytree(CH, d, dirs_exist_ok=True, ignore=shutil.ignore_patterns("zig-out", ".zig-cache", "out", "*.pyc", "__pycache__"))
    for name, path in replace.items():
        shutil.copy(path, os.path.join(d, name))
    p = subprocess.run(["zig", "build"], cwd=d, capture_output=True, text=True, timeout=1500)
    if p.returncode != 0:
        print(p.stderr[-2000:])
        return None, d
    return os.path.join(d, "zig-out", "bin", "zu"), d


work = tempfile.mkdtemp(prefix="ch21chk.")
difftest.fixtures(work)

# ---- ex1: head stops reading, cat reads to the end (strace) ----------------------------------------------------------------------
big = os.path.join(work, "big1.txt")
with open(big, "w") as f:
    for i in range(200000):
        f.write(f"line {i}\n")
size = os.path.getsize(big)


def reads(cmd):
    log = os.path.join(work, "strace.log")
    subprocess.run(["strace", "-f", "-e", "trace=read", "-o", log] + cmd, cwd=work, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, env={"LC_ALL": "C", "PATH": os.environ["PATH"]})
    n = []
    for l in open(log):
        m = re.match(r"\d+\s+read\(3, .*\)\s+= (\d+)", l)
        if m:
            n.append(int(m.group(1)))
    return n


h = reads([ZU, "head", "-n", "3", "big1.txt"])
check(h == [65536], f"ex1: head -n 3 makes one read of 65536 bytes on a {size}-byte file: {h}")
c = reads([ZU, "cat", "big1.txt"])
expect = -(-size // 65536) + 1
check(len(c) == expect and c[-1] == 0, f"ex1: cat reads the whole file: {expect} reads (ceil({size}/65536) data reads and the 0-byte end-of-file read)")
t = reads([ZU, "tail", "-n", "3", "big1.txt"])
check(len(t) == expect, f"ex1: tail -n 3 must read it all too ({len(t)} reads)")

# ---- ex2: exit statuses, GNU and zu ------------------------------------------------------------------------------------------------
table = [
    (["cat", "nosuch"], 1), (["cat", "-x"], 1), (["grep", "zzz", "a.txt"], 1), (["grep", "alpha", "a.txt"], 0), (["grep", "alpha", "nosuch"], 2),
    (["grep", "["], 2), (["sort", "-c", "unsorted.txt"], 1), (["sort", "-c", "sorted.txt"], 0), (["sort", "-x"], 2), (["head", "-n", "x", "a.txt"], 1),
    (["wc", "nosuch", "a.txt"], 1), (["true"], 0), (["false"], 1), (["seq", "1", "0", "3"], 1), (["basename"], 1),
]
ok = True
for cmd, st in table:
    g = run(cmd, work, b"x\n")
    z = run([ZU] + cmd, work, b"x\n")
    if g[1] != st or z[1] != st:
        ok = False
        print("   ", cmd, "gnu", g[1], "zu", z[1], "expected", st)
check(ok, "ex2: the exit-status table (0 success, 1 failure, 2 usage error or trouble in grep/sort) is the same for GNU and zu")
ans = open(os.path.join(HERE, "ex2-answer.md")).read()
check(all(f"`{' '.join(c)}` | {st}" in ans for c, st in table), "ex2: ex2-answer.md lists all of them")

# ---- ex3: cat -v -------------------------------------------------------------------------------------------------------------------
zv, d3 = build_variant({"src/cat.zig": os.path.join(HERE, "ex3", "cat.zig")})
if zv:
    ok = True
    for args in (["-v"], ["-vT"], ["-A"], ["-vE"], ["-vn"], ["-vs"]):
        for f in ("bin.dat", "utf8.txt", "tabs.txt", "words.txt", "blank.txt"):
            g = run(["cat"] + args + [f], work)
            z = run([zv, "cat"] + args + [f], work)
            if g[:2] != z[:2]:
                ok = False
                print("   cat", args, f)
    check(ok, "ex3: cat -v, -vT, -A, -vE, -vn, -vs on five files match GNU cat byte for byte")
    shutil.rmtree(d3, ignore_errors=True)
else:
    check(False, "ex3: the solution builds")

# ---- ex4: locale caution (wc -m) --------------------------------------------------------------------------------------------------
ok = True
for env in ({"LC_ALL": "C"}, {"LC_ALL": "C.UTF-8"}):
    g = run(["wc", "-m", "-c", "utf8.txt"], work, env=env)
    z = run([ZU, "wc", "-m", "-c", "utf8.txt"], work, env=env)
    if g[0] != z[0]:
        ok = False
        print("   ", env, g[0], z[0])
check(ok, "ex4: wc -m -c utf8.txt agrees with GNU under LC_ALL=C (bytes) and LC_ALL=C.UTF-8 (characters)")
cm = run([ZU, "wc", "-m", "-c", "utf8.txt"], work, env={"LC_ALL": "C.UTF-8"})[0].split()
cb = run([ZU, "wc", "-m", "-c", "utf8.txt"], work, env={"LC_ALL": "C"})[0].split()
check(cm[0] == b"22" and cm[1] == b"31" and cb[0] == b"31", f"ex4: utf8.txt is 31 bytes and 22 characters (zu: {cm[:2]} in C.UTF-8, {cb[:2]} in C)")

# ---- ex5: SIGPIPE ------------------------------------------------------------------------------------------------------------------
zs, d5 = build_variant({"src/zu.zig": os.path.join(HERE, "ex5", "zu.zig")})


def pipe_death(exe):
    p = subprocess.Popen([exe, "cat", "/dev/zero"], stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    p.stdout.read(1)
    p.stdout.close()
    err = p.stderr.read()
    return p.wait(), err


if zs:
    rc, err = pipe_death(ZU)
    check(rc == -signal.SIGPIPE and err == b"", f"ex5: with the default SIGPIPE action `zu cat /dev/zero | head -c 1` ends cat by the signal (status {rc}), silently")
    rc2, err2 = pipe_death(zs)
    check(rc2 == 1 and b"cat: write error: Broken pipe" in err2, f"ex5: without it cat sees EPIPE: status {rc2}, message {err2.strip().decode()!r}")
    shutil.rmtree(d5, ignore_errors=True)
else:
    check(False, "ex5: the variant builds")

# ---- challenge: nl ------------------------------------------------------------------------------------------------------------------
zu_src = open(os.path.join(CH, "src", "zu.zig")).read().replace('    .{ "wc", @import("wc.zig") },', '    .{ "wc", @import("wc.zig") },\n    .{ "nl", @import("nl.zig") },')
tmpzu = os.path.join(work, "zu_nl.zig")
open(tmpzu, "w").write(zu_src)
zn, dn = build_variant({"src/nl.zig": os.path.join(HERE, "challenge", "nl.zig"), "src/zu.zig": tmpzu})
if zn:
    ok = True
    n = 0
    opts = [[], ["-b", "a"], ["-ba"], ["-bn"], ["-bt"], ["-n", "ln"], ["-n", "rz"], ["-nrz", "-w", "3"], ["-ba", "-nln", "-w4", "-s:"], ["-v5", "-i2", "-ba"], ["-w", "10"], ["-s", "  "], ["-i", "-1", "-v", "10"], ["-ba", "-s", "-->"]]
    for o in opts:
        for f in ("a.txt", "nonl.txt", "blank.txt", "empty.txt", "words.txt", "tabs.txt"):
            g = run(["nl"] + o + [f], work)
            z = run([zn, "nl"] + o + [f], work)
            n += 1
            if g[:2] != z[:2]:
                ok = False
                print("   nl", o, f, g[0][:60], z[0][:60])
    g = run(["nl", "a.txt", "nonl.txt"], work); z = run([zn, "nl", "a.txt", "nonl.txt"], work); n += 1
    ok = ok and g[:2] == z[:2]
    g = run(["nl"], work, b"x\n\ny"); z = run([zn, "nl"], work, b"x\n\ny"); n += 1
    ok = ok and g[:2] == z[:2]
    for bad in (["-b", "x"], ["-n", "zz"], ["-w", "q"], ["nosuch"]):
        g = run(["nl"] + bad, work); z = run([zn, "nl"] + bad, work); n += 1
        ok = ok and g[1] == z[1]
    check(ok, f"challenge: zu nl matches GNU nl on {n} invocations (numbering styles, formats, widths, separators, start and increment)")
    shutil.rmtree(dn, ignore_errors=True)
else:
    check(False, "challenge: nl builds")

# ---- doc: wc -L and tabs ------------------------------------------------------------------------------------------------------------
g = run(["wc", "-L"], work, b"a\tb\n\tx\n12345678\tz\n")[0].split()
z = run([ZU, "wc", "-L"], work, b"a\tb\n\tx\n12345678\tz\n")[0].split()
check(g == z == [b"17"], f"doc: wc -L counts a tab as advancing to the next multiple of 8 (longest line 17: '12345678' then a tab to column 16, then z): {g}")
check("multiple of 8" in open(os.path.join(HERE, "doc-answer.md")).read(), "doc: doc-answer.md quotes the rule")

shutil.rmtree(work, ignore_errors=True)
print("pass" if not fails else f"{fails} FAILED")
sys.exit(1 if fails else 0)
