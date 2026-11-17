#!/usr/bin/env python3
"""accept.py - the acceptance test of Project 4.  It runs ANY loader that has the interface of section 34.2 against the corpus that
mkcases.py built, and reports every check that fails.  The reference loader passes; so must yours.

    python3 accept.py LOADER CORPUS            e.g.  python3 accept.py zig-out/bin/rload out/corpus
    python3 accept.py LOADER CORPUS --quiet    only the verdict
    python3 accept.py LOADER CORPUS --only N   run the checks whose name starts with N (a section: run, restrict, refuse, explain, usage)

The checks: programs that must run (and what they must print and exit with), programs that must be stopped (a forbidden system
call, a forbidden write, the CPU-time limit, the address-space limit), files that must be refused, each with its reason code, the
`--explain` mode, and the command-line errors."""
import json, os, re, signal, subprocess, sys, time

LOADER, CORPUS = os.path.abspath(sys.argv[1]), os.path.abspath(sys.argv[2])
QUIET = "--quiet" in sys.argv
ONLY = sys.argv[sys.argv.index("--only") + 1] if "--only" in sys.argv else ""
results = []


def run(args, timeout=20):
    """Run the loader in its own process group, so that a guest that never ends can be killed too. Returns (status, stdout, stderr, seconds)."""
    t = time.time()
    p = subprocess.Popen([LOADER] + args, stdout=subprocess.PIPE, stderr=subprocess.PIPE, start_new_session=True)
    try:
        out, err = p.communicate(timeout=timeout)
        status = p.returncode
    except subprocess.TimeoutExpired:
        os.killpg(p.pid, signal.SIGKILL)
        out, err = p.communicate()
        status = "timeout"
    finally:
        try:
            os.killpg(p.pid, signal.SIGKILL)       # whatever is left of the guest
        except ProcessLookupError:
            pass
    return status, out.decode(errors="replace"), err.decode(errors="replace"), time.time() - t


def check(name, ok, detail=""):
    if ONLY and not name.startswith(ONLY):
        return
    results.append((name, ok, detail))
    if not QUIET or not ok:
        print(("pass  " if ok else "FAIL  ") + name + ("" if ok else "   " + detail))


good = lambda n: os.path.join(CORPUS, "good", n)
bad = lambda n: os.path.join(CORPUS, "bad", n)

# ---- programs that must run
RUN = [
    ("hello", ["hello"], 0, "hello from the guest\n"),
    ("hello-pie", ["hello_pie"], 0, "hello from the guest\n"),
    ("relocations", ["pie_rel_pie"], 0, "relocated: alpha\nbeta\ngamma\npointer table ok\n"),
    ("exit-status", ["exit7"], 7, ""),
    ("data-and-bss", ["bss"], 0, "data and bss ok\n"),
]
for name, a, code, out in RUN:
    st, so, se, _ = run([good(a[0])] + a[1:])
    check("run: " + name, st == code and so == out, f"status {st} (want {code}), stdout {so!r} (want {out!r}), stderr {se!r}")
st, so, se, _ = run([good("args"), "a", "b c", ""])
want = f"argc=4\nargv[0]={good('args')}\nargv[1]=a\nargv[2]=b c\nargv[3]=\n"
check("run: arguments reach the guest", st == 4 and so == want, f"status {st}, stdout {so!r}")

# ---- programs that must be stopped or limited
st, so, se, _ = run([good("forbidden")])
check("restrict: a forbidden system call kills the guest (strict policy)", st == 4 and so == "about to call getpid\n" and "SIGSYS" in se,
      f"status {st}, stdout {so!r}, stderr {se!r}")
st, so, se, _ = run(["--policy=none", good("forbidden")])
check("restrict: the same program runs with --policy=none", st == 0 and "getpid worked" in so, f"status {st}, stdout {so!r}")
st, so, se, _ = run([good("badwrite")])
check("restrict: write to descriptor 5 kills the guest (strict policy)", st == 4 and so == "writing to fd 5\n" and "SIGSYS" in se, f"status {st}, stdout {so!r}, stderr {se!r}")
st, so, se, _ = run(["--policy=none", good("badwrite")])
check("restrict: the same write fails (not kills) with --policy=none", st == 0 and "write to fd 5 failed" in so, f"status {st}, stdout {so!r}")
st, so, se, secs = run(["--cpu=1", good("spin")], timeout=15)
check("restrict: the CPU-time limit stops an endless loop", st == 4 and "SIGXCPU" in se and secs < 10, f"status {st}, stderr {se!r}, {secs:.1f} s")
st, so, se, _ = run(["--mem=64", good("hog")])
check("restrict: the address-space limit refuses memory", st == 9 and so == "brk refused\n", f"status {st}, stdout {so!r}")
st, so, se, _ = run(["--mem=1024", good("hog")])
check("restrict: ... and a larger limit lets the program have it", st == 0 and so == "brk never refused\n", f"status {st}, stdout {so!r}")

st, so, se, _ = run([good("crash")])
check("restrict: a crashing guest is reported as SIGSEGV (its own signal, not the loader's)", st == 4 and so == "about to crash\n" and "SIGSEGV" in se, f"status {st}, stdout {so!r}, stderr {se!r}")

# ---- files that must be refused, each with its reason
bad_cases = json.load(open(os.path.join(CORPUS, "bad.json")))
for name, code in sorted(bad_cases.items()):
    for mode in ("explain", "run"):
        st, so, se, _ = run((["--explain"] if mode == "explain" else []) + [bad(name)])
        first = se.split("\n")[0]
        ok = st == 3 and re.match(r"rload: refused: " + code + r": \S", first) is not None and (mode == "explain" or so == "")
        check(f"refuse: {name} ({mode}) -> {code}", ok, f"status {st}, stderr {first!r}, stdout {so[:40]!r}")

# ---- the explain mode
st, so, se, _ = run(["--explain", good("hello")])
check("explain: a loadable file", st == 0 and so.rstrip("\n").split("\n")[-1] == "rload: loadable", f"status {st}, stdout {so!r}")
st, so, se, _ = run(["--explain", good("pie_rel_pie")])
check("explain: it does not run the program", st == 0 and "relocated" not in so, f"status {st}, stdout {so!r}")

# ---- the command line
st, so, se, _ = run([])
check("usage: no arguments", st == 2 and se.startswith("usage:"), f"status {st}, stderr {se!r}")
st, so, se, _ = run(["--no-such-option", good("hello")])
check("usage: an unknown option", st == 2, f"status {st}")
st, so, se, _ = run(["--policy=loose", good("hello")])
check("usage: an unknown policy", st == 2, f"status {st}")
st, so, se, _ = run([os.path.join(CORPUS, "no-such-file")])
check("usage: a file that does not exist", st == 5 and "cannot open" in se, f"status {st}, stderr {se!r}")

failed = [r for r in results if not r[1]]
print(f"{len(results) - len(failed)} of {len(results)} checks pass")
print("FAILED" if failed else "ACCEPTED")
sys.exit(1 if failed else 0)
