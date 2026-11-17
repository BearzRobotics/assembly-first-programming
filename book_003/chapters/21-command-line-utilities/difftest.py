#!/usr/bin/env python3
"""difftest.py - differential test: run every case through GNU coreutils and through zu and compare standard output, exit
status and (for the cases that say so) standard error, byte for byte. LC_ALL=C throughout.

  difftest.py [--zu PATH] [--tool NAME ...] [--random N] [--seed S] [--expect-fail] [-v]

--expect-fail inverts the verdict: it passes only if some case differs (used on the deliberately broken build, §21.12).
A case is (tool, args, stdin, check_stderr). Files named in args come from the fixtures below (a fresh directory per case)."""
import argparse, os, random, subprocess, sys, tempfile, shutil

HERE = os.path.dirname(os.path.abspath(__file__))
ZU = os.path.join(HERE, "zig-out", "bin", "zu")


def fixtures(d):
    w = lambda name, data: open(os.path.join(d, name), "wb").write(data)
    w("a.txt", b"alpha\nbeta\ngamma\ndelta\nepsilon\nzeta\neta\ntheta\niota\nkappa\nlambda\nmu\n")
    w("nonl.txt", b"one\ntwo\nthree")
    w("empty.txt", b"")
    w("words.txt", b"the quick brown fox\njumps over the lazy dog\nThe Quick Brown Fox\n  indented line\ttabbed\n\nlast")
    w("nums.txt", b"10\n9\n-3\n2.5\n007\n  8\nabc\n1e3\n-0\n0\n2.50\n+4\n.5\n")
    w("csv.txt", b"id,name,score\n1,ann,90\n2,bob,85\n3,cy,\n4,dee,70,x\nnodelim\n,leading\n")
    w("tabs.txt", b"a\tb\tc\nd\te\n\tf\tg\nno tabs here\n")
    w("blank.txt", b"a\n\n\nb\n\n")
    w("dup.txt", b"a\na\nb\nB\nb\nc\nc\nc\n")
    w("bin.dat", bytes(range(256)) + b"\n" + bytes(range(255, -1, -1)))
    w("utf8.txt", "héllo wörld\nnaïve\n日本語\n".encode())
    w("long.txt", (b"x" * 100000) + b"\nshort\n" + (b"y" * 70000))
    r = random.Random(7)
    words = ["red", "green", "blue", "Red", "GREEN", "10", "9", "100", "b", "a", "B", "A", "x y", "z"]
    w("big.txt", b"".join((" ".join(r.choice(words) for _ in range(r.randint(1, 6))) + "\n").encode() for _ in range(20000)))
    w("sorted.txt", b"a\nb\nc\n")
    w("unsorted.txt", b"a\nc\nb\n")
    w("fields.txt", b"b 2 x\na 10 y\nc 1 z\na 2 w\nB 3 v\n")
    w("kv.txt", b"b:2:x\na:10:y\nc:1:z\na:2:w\n")
    os.mkdir(os.path.join(d, "dir"))


def run(cmd, stdin, d):
    env = {"LC_ALL": "C", "PATH": os.environ["PATH"]}
    p = subprocess.run(cmd, input=stdin, capture_output=True, cwd=d, env=env, timeout=60)
    return p.stdout, p.returncode, p.stderr


def cases():
    out = []
    A = lambda tool, args, stdin=b"", err=True: out.append((tool, args, stdin, err))
    files = ["a.txt", "nonl.txt", "empty.txt", "words.txt", "blank.txt", "tabs.txt"]
    # cat
    for o in [[], ["-n"], ["-b"], ["-s"], ["-E"], ["-T"], ["-A"], ["-ns"], ["-bs"], ["-nE"], ["-sET"], ["--number"], ["--squeeze-blank"]]:
        for f in [["a.txt"], ["nonl.txt", "a.txt"], ["blank.txt"], ["tabs.txt", "nonl.txt", "blank.txt"], ["empty.txt", "a.txt"]]:
            A("cat", o + f)
    A("cat", [], b"from stdin\nno newline")
    A("cat", ["-n", "-"], b"x\n\ny\n")
    A("cat", ["a.txt", "-", "nonl.txt"], b"IN\n")
    A("cat", ["nosuch", "a.txt"]); A("cat", ["dir"]); A("cat", ["-x"]); A("cat", ["--bogus"])
    A("cat", ["bin.dat"]); A("cat", ["long.txt"]); A("cat", ["-n", "big.txt"])
    # head
    for n in ["0", "1", "3", "12", "100"]:
        for f in [["a.txt"], ["nonl.txt"], ["empty.txt"]]:
            A("head", ["-n", n] + f); A("head", ["-c", n] + f)
    for n in ["-1", "-3", "-12", "-100", "-0", "+2"]:
        A("head", ["-n", n, "a.txt"]); A("head", ["-n", n, "nonl.txt"]); A("head", ["-c", n, "a.txt"])
    A("head", ["-3", "a.txt"]); A("head", ["-n3", "a.txt"]); A("head", ["--lines=2", "a.txt"]); A("head", ["--bytes", "7", "a.txt"])
    A("head", ["a.txt", "nonl.txt"]); A("head", ["-q", "a.txt", "nonl.txt"]); A("head", ["-v", "a.txt"]); A("head", ["-n", "1", "a.txt", "nosuch", "nonl.txt"])
    A("head", ["-n", "2"], b"s1\ns2\ns3\n"); A("head", ["-n", "2", "-", "a.txt"], b"s1\ns2\ns3\n")
    A("head", ["-n", "abc", "a.txt"]); A("head", ["-c", "x", "a.txt"]); A("head", ["-n"]); A("head", ["-Q"]); A("head", ["long.txt", "-n", "1"])
    A("head", ["-n", "5", "big.txt"]); A("head", ["-n", "-19990", "big.txt"]); A("head", ["-c", "100000", "long.txt"]); A("head", ["-c", "-100", "long.txt"])
    # tail
    for n in ["0", "1", "3", "12", "100"]:
        for f in [["a.txt"], ["nonl.txt"], ["empty.txt"]]:
            A("tail", ["-n", n] + f); A("tail", ["-c", n] + f)
    for n in ["+1", "+3", "+12", "+13", "+100", "+0"]:
        A("tail", ["-n", n, "a.txt"]); A("tail", ["-n", n, "nonl.txt"]); A("tail", ["-c", n, "a.txt"])
    A("tail", ["-3", "a.txt"]); A("tail", ["-n3", "a.txt"]); A("tail", ["--lines=2", "a.txt"])
    A("tail", ["a.txt", "nonl.txt"]); A("tail", ["-q", "a.txt", "nonl.txt"]); A("tail", ["-v", "a.txt"]); A("tail", ["-n", "1", "a.txt", "nosuch"])
    A("tail", ["-n", "2"], b"s1\ns2\ns3\n"); A("tail", ["-n", "x", "a.txt"]); A("tail", ["-n", "5", "big.txt"]); A("tail", ["-c", "100", "long.txt"]); A("tail", ["-n", "+19995", "big.txt"])
    # wc
    for o in [[], ["-l"], ["-w"], ["-c"], ["-m"], ["-L"], ["-lw"], ["-lc"], ["-wc"], ["-lwcL"], ["-cm"]]:
        for f in [["a.txt"], ["nonl.txt"], ["empty.txt"], ["words.txt"], ["a.txt", "nonl.txt"], ["tabs.txt", "bin.dat", "empty.txt"], ["utf8.txt"], ["big.txt"], ["long.txt"]]:
            A("wc", o + f)
    A("wc", [], b"one two\nthree\n"); A("wc", ["-l"], b"x\ny\nz"); A("wc", ["-lw", "-", "a.txt"], b"p q\n"); A("wc", ["-l", "nosuch", "a.txt"]); A("wc", ["dir"]); A("wc", ["-c", "dir", "a.txt"])
    A("wc", ["-q"]); A("wc", ["a.txt", "a.txt"]); A("wc", ["bin.dat"]); A("wc", ["-L", "tabs.txt", "words.txt"])
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--zu", default=ZU)
    ap.add_argument("--tool", action="append", nargs="+")
    ap.add_argument("--random", type=int, default=0)
    ap.add_argument("--seed", type=int, default=1)
    ap.add_argument("--expect-fail", action="store_true")
    ap.add_argument("-v", action="store_true")
    a = ap.parse_args()
    a.zu = os.path.abspath(a.zu)
    allcases = cases()
    try:
        import cases_more
        allcases += cases_more.cases()
        if a.random:
            allcases += cases_more.random_cases(random.Random(a.seed), a.random)
    except ImportError:
        pass
    if a.tool:
        tools = sum(a.tool, []); allcases = [c for c in allcases if c[0] in tools]
    d = tempfile.mkdtemp(prefix="difftest.")
    pristine = tempfile.mkdtemp(prefix="difftest-fx.")
    fixtures(pristine)
    fresh = lambda: (shutil.rmtree(d, ignore_errors=True), shutil.copytree(pristine, d, symlinks=True))
    fails, n = 0, 0
    try:
        for tool, args, stdin, err in allcases:
            n += 1
            fresh()
            g = run([tool] + args, stdin, d)
            fresh()
            z = run([a.zu, tool] + args, stdin, d)
            ok = g[0] == z[0] and g[1] == z[1] and (not err or g[2] == z[2])
            if not ok:
                fails += 1
                if a.v or fails <= 8 or a.expect_fail is False:
                    print(f"DIFF  {tool} {' '.join(args)}  (stdin {len(stdin)} bytes)")
                    if g[1] != z[1]: print(f"   status gnu={g[1]} zu={z[1]}")
                    if g[0] != z[0]: print(f"   stdout gnu={g[0][:200]!r}\n          zu ={z[0][:200]!r}")
                    if err and g[2] != z[2]: print(f"   stderr gnu={g[2][:200]!r}\n          zu ={z[2][:200]!r}")
    finally:
        shutil.rmtree(d, ignore_errors=True)
        shutil.rmtree(pristine, ignore_errors=True)
    if a.expect_fail:
        print(f"{n} cases, {fails} differ: " + ("the broken build was caught" if fails else "NOT CAUGHT"))
        return 0 if fails else 1
    print(f"{n} cases, {fails} differ")
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main())
