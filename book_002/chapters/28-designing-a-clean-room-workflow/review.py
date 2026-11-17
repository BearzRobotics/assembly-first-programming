#!/usr/bin/env python3
"""review.py PROJECT IMPL_DIR - the review of a clean-room project at a milestone, as one report.

Checks, in order (each prints PASS or FAIL, then a verdict; the report is also written to PROJECT/review/report.txt):
  1. boundary:    BOUNDARY.md is complete (boundary.py of Chapter 27)
  2. provenance:  every file named in the log still has the recorded hash (provlog verify)
  3. audit:       the roles obeyed the rules (provlog audit)
  4. spec files:  every file in spec/ was promoted by an analyst and reviewed by a reviewer, at its CURRENT hash
  5. impl:        implcheck finds nothing in IMPL_DIR
The verdict is PASS only if all five pass. A PASS means "no evidence of contamination was found by these checks";
it does not mean the project is lawful (Chapter 31) or that nobody looked at something they did not record."""
import io
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
CH27 = os.path.join(HERE, "..", "27-clean-room-principles")


def run(*cmd):
    p = subprocess.run([sys.executable, "-I", *cmd], capture_output=True, text=True)
    return p.returncode, (p.stdout + p.stderr).strip()


def main(argv):
    if len(argv) != 2:
        print(__doc__)
        return 2
    project, impl = argv
    sys.path.insert(0, HERE)
    import airlock
    out = io.StringIO()
    ok_all = True

    def item(name, ok, detail=""):
        nonlocal ok_all
        ok_all &= ok
        out.write(f"{'PASS' if ok else 'FAIL'}  {name}\n")
        for l in detail.split("\n"):
            if l and not ok:
                out.write(f"        {l}\n")

    rc, t = run(os.path.join(CH27, "boundary.py"), os.path.join(project, "BOUNDARY.md"))
    item("boundary statement complete", rc == 0, t)
    log = os.path.join(project, "provenance.jsonl")
    rc, t = run(os.path.join(CH27, "provlog.py"), log, "verify")
    item("provenance: every recorded file unchanged", rc == 0, "\n".join(l for l in t.split("\n") if not l.startswith("OK")))
    rc, t = run(os.path.join(CH27, "provlog.py"), log, "audit")
    item("audit: roles obeyed the rules", rc == 0, t)
    state = airlock.promoted_and_reviewed(project)
    bad = [f"spec/{n}: promoted={p}, reviewed={r}" for n, (p, r) in state.items() if not (p and r)]
    item(f"spec files: {len(state)} in spec/, each promoted and reviewed at its current hash", not bad and len(state) > 0, "\n".join(bad) or "spec/ is empty")
    rc, t = run(os.path.join(HERE, "implcheck.py"), project, impl)
    item("impl: no analysed material found", rc == 0, t)
    out.write("VERDICT: " + ("PASS" if ok_all else "FAIL") + "\n")
    text = out.getvalue()
    os.makedirs(os.path.join(project, "review"), exist_ok=True)
    open(os.path.join(project, "review", "report.txt"), "w").write(text)
    print(text, end="")
    return 0 if ok_all else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
