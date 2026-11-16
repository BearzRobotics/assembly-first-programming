#!/usr/bin/env python3
"""check_cli.py - audit: the command line and the program's behavior when its output or a file argument goes wrong.
Usage: python3 -I tests/check_cli.py ./character      (run from the stage directory)"""
import os, subprocess, sys, tempfile
prog = os.path.abspath(sys.argv[1])
work = tempfile.mkdtemp()
fails = 0
def check(ok, what, extra=""):
    global fails
    print(("pass  " if ok else "FAIL  ") + what + ("" if ok else "\n    " + extra)); fails += not ok
def run(args=(), data=b"q\n"):
    return subprocess.run([prog, *args], input=data, capture_output=True, timeout=10)

USAGE = b"Usage: character [FILE]\n       character --help | --version\n"
for opt in ("--help", "-h"):
    p = run([opt], b"")
    check(p.returncode == 0 and p.stdout.startswith(USAGE) and p.stderr == b"" and b"> " not in p.stdout, f"{opt}: usage on standard output, no menu, status 0", repr(p))
for opt in ("--version", "-V"):
    p = run([opt], b"")
    check(p.returncode == 0 and p.stdout == b"ose-character 1.0 (Assembly-First Programming)\n" and p.stderr == b"", f"{opt}: the version, status 0", repr(p))
p = run(["--bogus"], b"")
check(p.returncode == 2 and p.stdout == b"" and p.stderr == b"character: unknown option --bogus\n" + USAGE, "unknown option: message and usage on standard error, status 2", repr(p))
p = run(["-x"], b"")
check(p.returncode == 2 and b"unknown option -x\n" in p.stderr, "a short unknown option: status 2", repr(p))
p = run(["a", "b"], b"")
check(p.returncode == 2 and p.stderr == b"character: too many arguments\n" + USAGE and p.stdout == b"", "two file names: status 2", repr(p))
p = run(["--help", "--bogus"], b"")
check(p.returncode == 0 and p.stdout.startswith(USAGE), "--help is acted on when it comes first", repr(p))

# a party to load: build one with the program itself (the save format is its own)
save = os.path.join(work, "party.txt")
p = run([], f"7\nZed\ns\n{save}\nq\n".encode())
check(os.path.exists(save) and b"Saved" in p.stdout, "set-up: the program saved a five-character party", p.stdout.decode()[-200:])
p = run([save], b"8\nq\n")
check(p.returncode == 0 and p.stdout.startswith(b"Loaded 5 characters from " + save.encode() + b".\n") and b"5. Zed (level 1)" in p.stdout,
      "FILE argument: the party is loaded before the first prompt", p.stdout.decode()[:300])
p = run(["--", save], b"q\n")
check(p.returncode == 0 and p.stdout.startswith(b"Loaded 5"), "-- FILE: also loads", repr(p.stdout[:80]))
dash = os.path.join(work, "-weird"); os.rename(save, dash)
p = subprocess.run([prog, "--", "-weird"], input=b"q\n", capture_output=True, cwd=work, timeout=10)
check(p.returncode == 0 and b"Loaded 5 characters from -weird." in p.stdout, "a file name that begins with '-' works after '--'", repr(p.stdout[:100]))
p = subprocess.run([prog, "-weird"], input=b"q\n", capture_output=True, cwd=work, timeout=10)
check(p.returncode == 2, "...and is an unknown option without it", repr(p))
bad = os.path.join(work, "bad.txt"); open(bad, "w").write("format=2\n")
p = run([bad], b"q\n")
check(p.returncode == 1 and b"Nothing was changed" in p.stdout and p.stderr == f"character: cannot start with {bad}\n".encode(), "a rejected file: reason on stdout, status 1, message on stderr", repr(p))
p = run([os.path.join(work, "missing.txt")], b"q\n")
check(p.returncode == 1 and b"No such file or directory" in p.stdout and b"cannot start with" in p.stderr and b"Goodbye" not in p.stdout, "a missing file: status 1, the menu never appears", repr(p))
p = run(["-"], b"q\n")
check(p.returncode == 1 and b"cannot start with -\n" in p.stderr, "a lone '-' is a file name, not an option", repr(p))

# output that cannot be written
for name, shell in (("a full disk (/dev/full)", "> /dev/full"), ("a closed standard output", ">&-")):
    p = subprocess.run(["bash", "-c", f"{prog} {shell}"], input=b"q\n", capture_output=True, timeout=10)
    check(p.returncode == 1 and p.stderr == b"character: cannot write output\n", f"{name}: status 1 and a message, not silent success", repr(p))
p = subprocess.run(["bash", "-c", f"printf '8\\n%.0s' $(seq 400) | {prog} | head -c 1 > /dev/null; echo ${{PIPESTATUS[1]}}"], capture_output=True, timeout=20)
check(p.stdout.strip() == b"141", "a reader that goes away (| head -c 1): killed by SIGPIPE, status 141 (128 + 13)", repr(p))
p = subprocess.run(["bash", "-c", f"{prog} < /dev/null"], capture_output=True, timeout=10)
check(p.returncode == 0 and p.stdout.endswith(b"Goodbye.\n"), "end of input: leaves normally, status 0", repr(p.returncode))
print("all command-line checks passed" if not fails else f"{fails} command-line checks failed")
sys.exit(1 if fails else 0)
