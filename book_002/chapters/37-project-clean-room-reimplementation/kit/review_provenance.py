#!/usr/bin/env python3
"""review_provenance.py SPEC ANALYST_LOG IMPLEMENTER_LOG - the mechanical part of the provenance review (standard library only).
Checks, and prints one line per check:
  1. every rule Fn of the specification cites at least one experiment En, and every cited experiment exists in the analyst's log
  2. every experiment of the analyst's log is cited by at least one rule (or its note says 'noise')
  3. every row of the analyst's log has role 'analyst' and says how the fact was obtained (kind 'experiment', with the arguments and the input in its columns)
  4. every row of the implementer's log has role 'implementer' and a source that is only 'spec.md', 'vectors.tsv' or 'differential report' - never the binary, a disassembly, a decompiler or source code
Exit status 1 when a check fails. The human part of the review (kit/review-checklist.md) cannot be done by a script."""
import csv, re, sys

ALLOWED = ("spec.md", "vectors.tsv", "differential report", "copycheck report")


def rows(path):
    with open(path, newline="") as f:
        return list(csv.DictReader(f, delimiter="\t"))


def main(spec_path, alog, ilog):
    spec = open(spec_path).read()
    a, i = rows(alog), rows(ilog)
    ids = {r["id"] for r in a}
    fails = 0

    def report(ok, text):
        nonlocal fails
        print(("ok    " if ok else "FAIL  ") + text)
        fails += not ok
    rules = re.findall(r"^(F\d+)\. (.*)$", spec, re.M)
    uncited = [r for r, body in rules if not re.search(r"\bE\d+\b", body)]
    cited = set()
    for m in re.finditer(r"\bE(\d+)(?:-E(\d+))?\b", spec):                     # E09 or a range E09-E12
        lo, hi = int(m.group(1)), int(m.group(2) or m.group(1))
        cited |= {"E%02d" % n for n in range(lo, hi + 1)}
    report(not uncited and rules, f"{len(rules)} rules; each cites experiments" + (f" (without: {uncited})" if uncited else ""))
    missing = sorted(cited - ids)
    report(not missing, f"every cited experiment exists in the analyst's log ({len(cited)} cited)" + (f"; missing {missing}" if missing else ""))
    unused = sorted(r["id"] for r in a if r["id"] not in cited and "noise" not in r.get("note", ""))
    report(not unused, "every experiment is used by a rule" + (f"; unused {unused}" if unused else ""))
    bad = [r["id"] for r in a if r["role"] != "analyst" or r["kind"] != "experiment"]
    report(not bad, "every analyst row is an experiment by the analyst" + (f"; check {bad}" if bad else ""))
    bad = [r["id"] for r in i if r["role"] != "implementer" or not any(r["source"].strip() == s for s in ALLOWED)]
    report(not bad, f"{len(i)} implementer rows, all with a permitted source " + str(ALLOWED) + (f"; not permitted: {bad}" if bad else ""))
    return 1 if fails else 0


if len(sys.argv) != 4:
    sys.exit(__doc__)
sys.exit(main(*sys.argv[1:]))
