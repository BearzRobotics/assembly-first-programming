#!/usr/bin/env python3
"""accept.py: acceptance tests for the utility suite of Project 1. It runs ANY implementation that provides the four commands
zcat, zhead, zwc and zgrep with the interface of README section 31.2, and says which cases fail.

    python3 accept.py                    test ./zig-out/bin/{zcat,zhead,zwc,zgrep}
    python3 accept.py --bin DIR          test DIR/zcat, DIR/zhead, ...   (any language, any directory)
    python3 accept.py --only zgrep       one tool
    python3 accept.py --list             how many cases there are
    python3 accept.py --random N         N random cases per tool instead of the fixed ones (seeded: the same N, the same cases)

A case is: files created in a fresh directory, a command line, standard input. What the command must print (standard output
byte for byte, standard error text, exit status) is computed by model.py, the specification written as a program.
Commands run with LC_ALL=C and a time limit (20 s; ACCEPT_TIMEOUT changes it), so a utility that hangs fails instead of hanging the test."""
import argparse
import os
import random
import signal
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)                       # python3 -I does not put the script's directory on the path
import model  # noqa: E402
TIMEOUT = float(os.environ.get("ACCEPT_TIMEOUT", "20"))
TOOLS = ["zcat", "zhead", "zwc", "zgrep"]
LINES25 = b"".join(b"line %d\n" % i for i in range(1, 26))
TEXT = b"The quick brown fox\njumps over the lazy dog\n\nTHE END\nthe end\n"
NONL = b"one\ntwo\nthree"                         # no newline at the end of the last line
BLANKS = b"a\n\n\n\nb\n\nc\n\n\n"
ALLBYTES = bytes(range(256)) * 3
WSPACE = b"a b\tc\vd\fe\rf\ng  h\n"

FILES = {"a.txt": TEXT, "b.txt": NONL, "empty": b"", "lines": LINES25, "blanks": BLANKS, "bin": ALLBYTES, "ws": WSPACE,
         "-n": b"a file whose name looks like an option\n", "nonl2": b"x"}


def case(tool, args, stdin=b"", files=None, **kw):
    return dict(tool=tool, args=args, stdin=stdin, files=FILES if files is None else files, **kw)


def grep_stderr_mode(args):
    """GNU grep adds a line of its own help to a usage error, so for those only the first line is compared. With no
    pattern the text differs between implementations and only the exit status is compared."""
    if not args or args == ["-i"]:
        return False
    return "first" if args[0] in ("-j", "--bogus") else True


def fixed_cases():
    c = []
    for a in [[], ["a.txt"], ["a.txt", "b.txt"], ["-n", "a.txt"], ["-s", "blanks"], ["-ns", "blanks"], ["-n", "b.txt", "a.txt"],
              ["-n", "a.txt", "-", "b.txt"], ["--number", "--squeeze-blank", "blanks"], ["bin"], ["-n", "empty", "a.txt"],
              ["a.txt", "nofile", "b.txt"], ["-n", "nofile"], ["-s", "-n", "blanks", "blanks"], ["--", "-n"], ["-x"],
              ["--bogus"], ["--number=3"], ["nonl2", "nonl2", "-n"], ["lines"]]:
        c.append(case("zcat", a, stdin=b"from stdin\n\n\nmore\n"))
    c.append(case("zcat", ["--help"], prefix=True))
    for a in [[], ["a.txt"], ["-n", "3", "lines"], ["-n3", "lines"], ["--lines=2", "lines"], ["--lines", "4", "lines"],
              ["-c", "5", "a.txt"], ["-c0", "a.txt"], ["-n", "0", "a.txt"], ["-n", "100", "a.txt"], ["-c", "1000", "a.txt"],
              ["a.txt", "b.txt"], ["-q", "a.txt", "b.txt"], ["-v", "a.txt"], ["-n", "2", "a.txt", "nofile", "b.txt"],
              ["-n", "1", "-", "a.txt"], ["-v", "-"], ["-n", "x", "a.txt"], ["-n"], ["-x"],
              ["--lines"], ["-qv", "a.txt", "b.txt"], ["-vq", "a.txt", "b.txt"], ["-n", "2", "-c", "3", "a.txt"],
              ["-c", "3", "-n", "2", "a.txt"], ["-n", "1", "nonl2", "b.txt"], ["--", "-n"], ["empty"], ["-c", "4", "bin"]]:
        c.append(case("zhead", a, stdin=b"s1\ns2\ns3\ns4\n"))
    c.append(case("zhead", ["--help"], prefix=True))
    # it must stop reading: `yes` never ends
    c.append(case("zhead", [], shell="yes | {bin}/zhead -n 3", expect=(b"y\ny\ny\n", "", 0)))
    c.append(case("zhead", [], shell="yes | {bin}/zhead -c 5", expect=(b"y\ny\ny", "", 0)))
    for a in [[], ["a.txt"], ["-l", "a.txt"], ["-w", "a.txt"], ["-c", "a.txt"], ["-lw", "a.txt"], ["-cl", "a.txt"],
              ["-l", "-w", "-c", "a.txt"], ["a.txt", "b.txt"], ["-l", "a.txt", "b.txt", "empty"], ["-", "a.txt"],
              ["empty"], ["ws"], ["-lc", "bin"], ["b.txt"], ["a.txt", "nofile", "b.txt"], ["nofile"], ["--lines", "--words", "a.txt"],
              ["--bytes", "ws"], ["-x"], ["--lines=1"], ["--", "-n"], ["nonl2"]]:
        c.append(case("zwc", a, stdin=b"two words\nand more words here\n"))
    c.append(case("zwc", ["--help"], prefix=True))
    for a in [["the", "a.txt"], ["The", "a.txt"], ["-i", "THE", "a.txt"], ["-v", "the", "a.txt"], ["-n", "the", "a.txt"],
              ["-c", "the", "a.txt"], ["-ci", "the", "a.txt"], ["-cv", "the", "a.txt"], ["-nv", "o", "a.txt"],
              ["nomatch", "a.txt"], ["-c", "nomatch", "a.txt"], ["-v", "", "a.txt"], ["", "a.txt"], ["e", "a.txt", "b.txt"],
              ["-c", "e", "a.txt", "b.txt", "empty"], ["-n", "o", "a.txt", "b.txt"], ["three", "b.txt"], ["-n", "three", "b.txt"],
              ["x", "a.txt", "nofile"], ["x", "nofile"], ["fox"], ["-i", "FOX"], ["-n", "e", "-", "a.txt"],
              ["--", "-n", "-n"], ["-in", "END", "a.txt"], ["--ignore-case", "--line-number", "end", "a.txt"],
              ["--count", "--invert-match", "e", "a.txt"], ["the quick", "a.txt"], ["-n", "", "blanks"],
              ["-i", "Q", "a.txt", "b.txt"], ["-c", "-i", "THE", "a.txt", "-"], ["-j", "a"], ["--bogus", "a"], ["-i"], []]:
        c.append(case("zgrep", a, stdin=b"the stdin line\nsecond The\n",
                      check_stderr=grep_stderr_mode(a)))
    c.append(case("zgrep", ["--help"], prefix=True))
    return c


def random_cases(n, seed=2024):
    rnd = random.Random(seed)
    pieces = [b"the", b"The", b"fox", b" ", b"  ", b"\t", b"\n", b"\n", b"\n\n", b"abc", b"END", b"x", b"\v", b"\f", b"\r"]
    out = []
    for _ in range(n):
        files = {}
        for name in ("f1", "f2", "f3"):
            files[name] = b"".join(rnd.choice(pieces) for _ in range(rnd.randint(0, 30)))
        stdin = b"".join(rnd.choice(pieces) for _ in range(rnd.randint(0, 12)))
        ops = [rnd.choice(["f1", "f2", "f3", "-", "missing"]) for _ in range(rnd.choice([0, 1, 1, 2, 3]))]
        tool = rnd.choice(TOOLS)
        opts = {"zcat": ["-n", "-s"], "zwc": ["-l", "-w", "-c"], "zgrep": ["-i", "-v", "-n", "-c"], "zhead": ["-q", "-v"]}[tool]
        args = [o for o in opts if rnd.random() < 0.4]
        if tool == "zhead":
            args += [rnd.choice(["-n", "-c"]), str(rnd.randint(0, 12))]
        if tool == "zgrep":
            args.append(rnd.choice(["the", "The", "", "x", "fox", "ab", "\n"[:0] or "E", " "]))
        if tool == "zhead":                       # GNU head gives a second `-` the input it did not consume: not specified
            ops = [o for i, o in enumerate(ops) if o != "-" or "-" not in ops[:i]]
        if tool == "zgrep" and "-v" in args and args[-1] == "":   # GNU grep -v '' stops before opening any file: not specified
            args[-1] = "x"
        out.append(case(tool, args + ops, stdin=stdin, files=files))
    return out


def run_case(binary, c):
    expected = c.get("expect") or model.run(c["tool"], c["args"], c["stdin"], c["files"])
    with tempfile.TemporaryDirectory() as d:
        for name, data in c["files"].items():
            with open(os.path.join(d, name), "wb") as f:
                f.write(data)
        env = dict(os.environ, LC_ALL="C", LANG="C")
        cmd = c["shell"].format(bin=binary) if c.get("shell") else [os.path.join(binary, c["tool"])] + c["args"]
        proc = subprocess.Popen(cmd, shell=bool(c.get("shell")), cwd=d, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                                stderr=subprocess.PIPE, env=env, start_new_session=True)   # own process group: a hang is killed whole
        try:
            so, se = proc.communicate(c["stdin"], timeout=TIMEOUT)
        except subprocess.TimeoutExpired:
            os.killpg(proc.pid, signal.SIGKILL)
            proc.communicate()
            return f"timed out after {TIMEOUT} s (does it read all of its input before it stops?)"
        except OSError as e:
            return f"cannot run: {e}"
        p = subprocess.CompletedProcess(cmd, proc.returncode, so, se)
    out, err, status = expected
    problems = []
    if c.get("prefix"):
        if not p.stdout.startswith(out):
            problems.append(f"standard output must start with {out!r}, got {p.stdout[:60]!r}")
    elif p.stdout != out:
        problems.append(f"standard output differs\n      expected {out[:200]!r}\n      got      {p.stdout[:200]!r}")
    got = p.stderr.decode(errors="replace")
    mode = c.get("check_stderr", True)
    if mode == "first":                      # a usage error: the first line is the contract, the rest is each tool's own help hint
        got, err = got.split("\n")[0], err.split("\n")[0]
    if mode and not c.get("prefix") and got != err:
        problems.append(f"standard error differs\n      expected {err!r}\n      got      {got!r}")
    if p.returncode != status:
        problems.append(f"exit status {p.returncode}, expected {status}")
    return "; ".join(problems) if problems else None


def describe(c):
    if c.get("shell"):
        return c["shell"].format(bin="BIN")
    return " ".join([c["tool"]] + [repr(a) if " " in a or not a else a for a in c["args"]])


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--bin", default=os.path.join(HERE, "zig-out", "bin"))
    ap.add_argument("--only", choices=TOOLS)
    ap.add_argument("--list", action="store_true")
    ap.add_argument("--random", type=int, metavar="N")
    ap.add_argument("-q", "--quiet", action="store_true", help="print only failures and the summary")
    a = ap.parse_args()
    cases = random_cases(a.random * len(TOOLS)) if a.random else fixed_cases()
    if a.only:
        cases = [c for c in cases if c["tool"] == a.only]
    if a.list:
        print(f"{len(cases)} cases")
        return 0
    binary = os.path.abspath(a.bin)
    failed = 0
    for i, c in enumerate(cases, 1):
        r = run_case(binary, c)
        if r:
            failed += 1
            print(f"FAIL {i:3d}  {describe(c)}\n      {r}")
        elif not a.quiet:
            print(f"pass {i:3d}  {describe(c)}")
    print(f"{len(cases) - failed} of {len(cases)} cases pass")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
